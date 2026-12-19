// full_story: Full Story emulator load smoke (audit Phase D). One file, one timeline of phases, all against ONE local API
// process and the Firebase emulators. Never point it at dzeroth-dev or dzeroth-prod: it creates about 1,200 users and
// writes story documents straight into Firestore.
//
//   setup()   Mints NUM_VOTERS + 1 users (user 0 is the author), creates one plain post, and seeds through the Firestore
//             emulator's REST API (FIRESTORE_EMULATOR_HOST, default localhost:8080; FIREBASE_PROJECT_ID) a DEVELOPING
//             story on it with one PUBLISHED note (what readers open) and one PENDING note (the hot vote target). Minted
//             accounts are new, so they could not add a note through the API (the 7-day gate) and their votes are
//             recorded with weight 0 (the 30-day rule): this measures the transactions, not promotion. It then idles
//             COLD_SETTLE s (default 70, longer than the API's 60 s post cache) so GetStory sees the post's storyId.
//   readers   t=30 s: READ_RATE (default 30) GetStory a second for READ_DURATION s (default 60) by random voters. Every
//             answer must be 200 with the published note (story_read_unexpected counts anything else).
//   hot_note  t=30 s: VOTE_RATE (default 20) VoteStoryNode a second on the ONE pending note for VOTE_DURATION s (default
//             60), each from a different voter with its own device token. Counters: story_vote_ok,
//             story_vote_unavailable (contention), story_vote_other.
//   reports   t=60 s: REPORT_RATE (default 2) ReportStoryNode a second on the published note for 20 s.
//   verify    t=VERIFY_START (default 130 s after setup): GetStory as SAMPLE voters who got a 2xx; each must see the
//             pending note with its own HELPFUL vote (nothing lost).
//
// Server time and behaviour come from the API request log (`txn_attempts`, `outcome`, `contention`, `code`), as for
// poll_vote.js. Latency is emulator latency, indicative only; the emulator does not reproduce real Firestore's write
// limits per document.
//
// API requirements (a local API against the emulators): ENV=local FEATURE_POSTS=on FEATURE_FULL_STORY=on, and these
// raised (they are per instance and per user, and every virtual user shares 127.0.0.1): RATE_LIMIT_PER_IP_PER_MIN,
// RATE_LIMIT_PRE_AUTH_IP_PER_MIN, RATE_LIMIT_PER_USER_PER_MIN, STORY_VOTES_PER_DAY, STORY_REPORTS_PER_DAY.
//
//   k6 run loadtest/scenarios/full_story.js      # or: make loadtest SCENARIO=full_story
import http from 'k6/http';
import { sleep } from 'k6';
import { Counter } from 'k6/metrics';
import { mintUsers, rpcCall } from '../lib/graph_common.js';

const POSTS = 'dzeroth.posts.v1.PostService';
const STORIES = 'dzeroth.stories.v1.StoryService';
const FS_HOST = __ENV.FIRESTORE_EMULATOR_HOST || 'localhost:8080';
const PROJECT = __ENV.FIREBASE_PROJECT_ID || 'demo-dzeroth-local';

const NUM_VOTERS = parseInt(__ENV.NUM_VOTERS || '1200', 10);
const COLD_SETTLE = parseInt(__ENV.COLD_SETTLE || '70', 10);
const READ_RATE = parseInt(__ENV.READ_RATE || '30', 10);
const READ_DURATION = parseInt(__ENV.READ_DURATION || '60', 10);
const VOTE_RATE = parseInt(__ENV.VOTE_RATE || '20', 10);
const VOTE_DURATION = parseInt(__ENV.VOTE_DURATION || '60', 10);
const REPORT_RATE = parseInt(__ENV.REPORT_RATE || '2', 10);
const VERIFY_START = parseInt(__ENV.VERIFY_START || '130', 10);
const SAMPLE = parseInt(__ENV.SAMPLE || '50', 10);

const readUnexpected = new Counter('story_read_unexpected');
const voteOk = new Counter('story_vote_ok');
const voteUnavailable = new Counter('story_vote_unavailable');
const voteOther = new Counter('story_vote_other');
const reportOther = new Counter('story_report_other');
const lost = new Counter('story_vote_lost');

export const options = {
  setupTimeout: '1800s',
  scenarios: {
    readers: {
      executor: 'constant-arrival-rate', exec: 'readStory', rate: READ_RATE, timeUnit: '1s', duration: `${READ_DURATION}s`,
      preAllocatedVUs: 20, maxVUs: 80, startTime: '30s',
    },
    hot_note: {
      executor: 'constant-arrival-rate', exec: 'voteHot', rate: VOTE_RATE, timeUnit: '1s', duration: `${VOTE_DURATION}s`,
      preAllocatedVUs: 20, maxVUs: 80, startTime: '30s',
    },
    reports: {
      executor: 'constant-arrival-rate', exec: 'reportPublished', rate: REPORT_RATE, timeUnit: '1s', duration: '20s',
      preAllocatedVUs: 4, maxVUs: 10, startTime: '60s',
    },
    verify: { executor: 'shared-iterations', exec: 'verify', vus: 1, iterations: 1, startTime: `${VERIFY_START}s`, maxDuration: '3m' },
  },
  thresholds: { story_read_unexpected: ['count==0'], story_vote_lost: ['count==0'] },
};

function must(res, what) {
  if (res.status !== 200) throw new Error(`setup: ${what}: status ${res.status}: ${String(res.body).slice(0, 300)}`);
  return res;
}

const stamp = () => new Date().toISOString();
const phase = (name) => console.log(`FS PHASE ${name} ${stamp()}`);

// seedDoc writes one document through the Firestore emulator's REST API ("Bearer owner" bypasses the rules).
function seedDoc(path, fields) {
  must(
    http.patch(
      `http://${FS_HOST}/v1/projects/${PROJECT}/databases/(default)/documents/${path}`,
      JSON.stringify({ fields }),
      { headers: { 'Content-Type': 'application/json', Authorization: 'Bearer owner' } },
    ),
    `seed ${path}`,
  );
}

const str = (v) => ({ stringValue: v });
const int = (v) => ({ integerValue: String(v) });
const bool = (v) => ({ booleanValue: v });
const ts = (d) => ({ timestampValue: d.toISOString() });

function nodeFields(storyId, postId, authorId, phaseName, status, summary, now) {
  return {
    storyId: str(storyId), authorId: str(authorId), phase: str(phaseName), summary: str(summary),
    sourceUrl: str('https://news.example.com/full-story-load'), status: str(status),
    helpfulCount: int(0), unhelpfulCount: int(0), noContextNeededCount: int(0), reportCount: int(0),
    frozen: bool(false), postId: str(postId), postAuthorId: str(authorId), createdAt: ts(now), updatedAt: ts(now),
  };
}

export function setup() {
  const run = Math.floor(Date.now() / 1000).toString(36);
  const users = mintUsers(NUM_VOTERS + 1, 'fstory');
  const author = users[0];
  const voters = users.slice(1).map((u) => u.idToken); // tokens only: setup data is copied into every VU
  const postId = must(
    rpcCall(POSTS, 'CreatePost', { idempotencyKey: `fs-${run}-post-0123456789`, text: `Full Story load ${run}` }, author.idToken),
    'CreatePost',
  ).json('post.post.postId');

  const now = new Date();
  const storyId = `fsload${run}`;
  const publishedId = `fsload${run}pub`;
  const pendingId = `fsload${run}pend`;
  seedDoc(`stories/${storyId}`, {
    title: str('Load test story'), titleApproved: bool(true), storyType: str('event'), status: str('developing'),
    isMisleading: bool(false), publishedNodeCount: int(1), publishedAfterCount: int(0), nodeCount: int(2),
    frozenCount: int(0), creatorId: str(author.uid), createdAt: ts(now), updatedAt: ts(now),
  });
  seedDoc(`storyNodes/${publishedId}`, nodeFields(storyId, postId, author.uid, 'before', 'published', 'Filmed last year.', now));
  seedDoc(`storyNodes/${pendingId}`, nodeFields(storyId, postId, author.uid, 'after', 'pending', 'It reopened on Friday.', now));
  must(
    http.patch(
      `http://${FS_HOST}/v1/projects/${PROJECT}/databases/(default)/documents/posts/${postId}?updateMask.fieldPaths=storyId`,
      JSON.stringify({ fields: { storyId: str(storyId) } }),
      { headers: { 'Content-Type': 'application/json', Authorization: 'Bearer owner' } },
    ),
    'link post',
  );
  console.log(`FS SETUP run=${run} voters=${voters.length} post=${postId} story=${storyId}`);
  phase('settle');
  sleep(COLD_SETTLE);
  phase('load');
  return { run, voters, postId, storyId, publishedId, pendingId };
}

let next = 0;
function voterIndex(data) {
  // Each VU walks its own stride of the voter list, so no account votes twice.
  next++;
  return (__VU * 7919 + next * 104729) % data.voters.length;
}

export function readStory(data) {
  const token = data.voters[Math.floor(Math.random() * data.voters.length)];
  const res = rpcCall(STORIES, 'GetStory', { storyId: data.storyId, postId: data.postId }, token, 'GetStory');
  const ok = res.status === 200 && (res.json('published') || []).some((n) => n.nodeId === data.publishedId);
  if (!ok) readUnexpected.add(1);
}

const votedBy = {};
export function voteHot(data) {
  const i = voterIndex(data);
  if (votedBy[i]) return;
  votedBy[i] = true;
  const res = rpcCall(
    STORIES, 'VoteStoryNode',
    {
      nodeId: data.pendingId, vote: 'STORY_VOTE_HELPFUL', postId: data.postId,
      idempotencyKey: `fs-${data.run}-v-${i}-0123456789`.slice(0, 64), deviceToken: `fs-load-device-${i}`,
    },
    data.voters[i], 'VoteStoryNode',
  );
  if (res.status === 200) voteOk.add(1);
  else if (res.status === 503) voteUnavailable.add(1);
  else voteOther.add(1, { status: String(res.status) });
}

export function reportPublished(data) {
  const i = Math.floor(Math.random() * data.voters.length);
  const res = rpcCall(
    STORIES, 'ReportStoryNode',
    {
      nodeId: data.publishedId, postId: data.postId,
      idempotencyKey: `fs-${data.run}-r-${i}-${Date.now()}`.slice(0, 64), deviceToken: `fs-load-device-r${i}`,
    },
    data.voters[i], 'ReportStoryNode',
  );
  // A second report by the same account is refused by design (a 4xx); a server error is unexpected.
  if (res.status >= 500) reportOther.add(1, { status: String(res.status) });
}

export function verify(data) {
  phase('verify');
  // Votes are idempotent per account: re-checking a sample of accounts finds each one's HELPFUL vote on the pending note
  // (visible to its voter even though new accounts are not raters).
  let checked = 0;
  for (let i = 0; i < data.voters.length && checked < SAMPLE; i += Math.max(1, Math.floor(data.voters.length / SAMPLE))) {
    const res = rpcCall(STORIES, 'GetStory', { storyId: data.storyId, postId: data.postId }, data.voters[i], 'GetStory');
    if (res.status !== 200) continue;
    const pending = (res.json('pending') || []).find((n) => n.nodeId === data.pendingId);
    if (!pending) continue; // this account never voted
    checked++;
    if (pending.viewerVote !== 'STORY_VOTE_HELPFUL') lost.add(1);
  }
  console.log(`FS VERIFY checked=${checked}`);
}
