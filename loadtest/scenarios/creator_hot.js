// creator_hot: F2 creator insights hot-creator smoke (audit P1-4). One creator's day of dailyStats
// (users/{uid}/dailyStats/{day}_{0..3}) takes one write per like, repost, reply, quote and follow the creator receives,
// staged in the same commit as that like or follow. This drives LIKE_RATE likes a second spread over POSTS of the
// creator's posts plus FOLLOW_RATE follows a second, all from distinct fans, and checks that nothing is lost: the
// creator's GetCreatorInsights for today must count every 2xx like and follow. Never point it at dzeroth-dev or
// dzeroth-prod.
//
//   setup()   Mints NUM_FANS + 1 users (user 0 is the creator) and has the creator post POSTS posts.
//   hot       LIKE_RATE (default 8) LikePost a second for DURATION s (default 60). Iteration i is fan i % NUM_FANS liking
//             post floor(i / NUM_FANS) % POSTS, so no fan likes a post twice while i < NUM_FANS x POSTS and each fan
//             stays far under RATE_LIMIT_LIKES_PER_MIN. Counters: creator_like_ok, creator_like_unavailable
//             (contention: ABORTED / UNAVAILABLE), creator_like_other.
//   follows   FOLLOW_RATE (default 2) Follow a second of the creator for DURATION s, one per fan. Counters:
//             creator_follow_ok, creator_follow_unavailable, creator_follow_other.
//   verify    VERIFY_DELAY s after both end: the creator's GetCreatorInsights(window_days 1), printed as CREATOR VERIFY.
//             engagements must equal creator_like_ok and followers_gained creator_follow_ok in the end-of-test summary
//             (k6 cannot compare two metrics in a threshold, so the reader compares them; creator_verify_mismatch fails
//             the run only when the read fails).
//
// At the defaults the creator's day takes about 10 writes a second over 4 shard docs, more than the 4 a second the
// shards are sized for. What this measures on the emulator is behaviour (no lost stat, no failed like, bounded
// retries in the API log's txn_attempts), NOT a forecast: the emulator does not reproduce real Firestore's roughly one
// write a second per document. Read the decision this feeds in docs/runbooks/creator-insights-rollout.md.
//
// API requirements (a local API against the emulators): ENV=local FEATURE_POSTS=on FEATURE_ENGAGEMENT=on FEATURE_GRAPH=on
// FEATURE_CREATOR_INSIGHTS=on (globally on, so stats are staged and the creator can read them), HOT_COUNTER_THRESHOLD
// unset (0, so every like stages its own stat), and these raised because every virtual user shares 127.0.0.1:
// RATE_LIMIT_PER_IP_PER_MIN, RATE_LIMIT_PRE_AUTH_IP_PER_MIN, RATE_LIMIT_POST_CREATE_PER_MIN (setup only).
//
//   k6 run loadtest/scenarios/creator_hot.js      # or: make loadtest SCENARIO=creator_hot
//   LIKE_RATE=20 FOLLOW_RATE=5 NUM_FANS=400 k6 run loadtest/scenarios/creator_hot.js   # a hotter creator
//   node loadtest/analyzers/analyze_logs.js api.log LikePost      # server latency
import exec from 'k6/execution';
import { Counter } from 'k6/metrics';
import { mintUsers, rpcCall } from '../lib/graph_common.js';

const POSTS_SVC = 'dzeroth.posts.v1.PostService';
const ENG = 'dzeroth.engagement.v1.EngagementService';
const GRAPH = 'dzeroth.graph.v1.GraphService';
const IDENTITY = 'dzeroth.identity.v1.IdentityService';

const NUM_FANS = parseInt(__ENV.NUM_FANS || '120', 10);
const POSTS = parseInt(__ENV.POSTS || '6', 10);
const LIKE_RATE = parseInt(__ENV.LIKE_RATE || '8', 10);
const FOLLOW_RATE = parseInt(__ENV.FOLLOW_RATE || '2', 10);
const DURATION = parseInt(__ENV.DURATION || '60', 10);
const VERIFY_DELAY = parseInt(__ENV.VERIFY_DELAY || '10', 10);

if (LIKE_RATE * DURATION > NUM_FANS * POSTS) {
  throw new Error(`creator_hot: ${LIKE_RATE * DURATION} likes need more than NUM_FANS x POSTS = ${NUM_FANS * POSTS} distinct pairs`);
}
if (FOLLOW_RATE * DURATION > NUM_FANS) {
  throw new Error(`creator_hot: ${FOLLOW_RATE * DURATION} follows need more than NUM_FANS = ${NUM_FANS} fans`);
}

const likeOk = new Counter('creator_like_ok');
const likeUnavailable = new Counter('creator_like_unavailable');
const likeOther = new Counter('creator_like_other');
const followOk = new Counter('creator_follow_ok');
const followUnavailable = new Counter('creator_follow_unavailable');
const followOther = new Counter('creator_follow_other');
const verifyMismatch = new Counter('creator_verify_mismatch');

export const options = {
  setupTimeout: '1800s',
  scenarios: {
    hot: {
      executor: 'constant-arrival-rate', exec: 'like', rate: LIKE_RATE, timeUnit: '1s', duration: `${DURATION}s`,
      preAllocatedVUs: 20, maxVUs: 80,
    },
    follows: {
      executor: 'constant-arrival-rate', exec: 'follow', rate: FOLLOW_RATE, timeUnit: '1s', duration: `${DURATION}s`,
      preAllocatedVUs: 5, maxVUs: 20,
    },
    verify: {
      executor: 'shared-iterations', exec: 'verify', vus: 1, iterations: 1, startTime: `${DURATION + VERIFY_DELAY}s`,
      maxDuration: '1m',
    },
  },
  thresholds: {
    creator_like_other: ['count==0'],
    creator_follow_other: ['count==0'],
    creator_verify_mismatch: ['count==0'],
  },
};

function must(res, what) {
  if (res.status !== 200) throw new Error(`setup: ${what}: status ${res.status}: ${String(res.body).slice(0, 300)}`);
  return res;
}

const contention = (res) => res.status === 503 || res.status === 409 || /UNAVAILABLE|ABORTED|aborted|unavailable/.test(String(res.body));

export function setup() {
  const run = Math.floor(Date.now() / 1000).toString(36);
  const users = mintUsers(NUM_FANS + 1, 'crhot');
  const creator = users[0];
  const posts = [];
  for (let p = 0; p < POSTS; p++) {
    const res = rpcCall(POSTS_SVC, 'CreatePost', { idempotencyKey: `crhot-${run}-post-${p}-0123456789`, text: `creator_hot ${run} #${p}` }, creator.idToken, 'CreatePost');
    posts.push(must(res, `CreatePost ${p}`).json('post.post.postId'));
  }
  console.log(`CREATOR SETUP run=${run} creator=${creator.uid} fans=${NUM_FANS} posts=${posts.length}`);
  // Tokens only for the fans: setup data is copied into every VU.
  return { run, creator, fans: users.slice(1).map((u) => u.idToken), posts };
}

export function like(d) {
  const i = exec.scenario.iterationInTest;
  if (i >= d.fans.length * d.posts.length) return; // the executor can start one more than rate x duration
  const fan = d.fans[i % d.fans.length];
  const post = d.posts[Math.floor(i / d.fans.length) % d.posts.length];
  const res = rpcCall(ENG, 'LikePost', { idempotencyKey: `crhot-${d.run}-like-${i}-0123456789`.slice(0, 64), postId: post }, fan, 'LikePost');
  if (res.status === 200) likeOk.add(1);
  else if (contention(res)) likeUnavailable.add(1);
  else {
    likeOther.add(1);
    console.error(`LikePost i=${i} status=${res.status} body=${String(res.body).slice(0, 200)}`);
  }
}

export function follow(d) {
  const i = exec.scenario.iterationInTest;
  if (i >= d.fans.length) return; // as in like: no fan is left for the extra iteration
  const res = rpcCall(GRAPH, 'Follow', { idempotencyKey: `crhot-${d.run}-follow-${i}-0123456789`.slice(0, 64), userId: d.creator.uid }, d.fans[i], 'Follow');
  if (res.status === 200) followOk.add(1);
  else if (contention(res)) followUnavailable.add(1);
  else {
    followOther.add(1);
    console.error(`Follow i=${i} status=${res.status} body=${String(res.body).slice(0, 200)}`);
  }
}

export function verify(d) {
  const res = rpcCall(IDENTITY, 'GetCreatorInsights', { windowDays: 1 }, d.creator.idToken, 'GetCreatorInsights');
  if (res.status !== 200) {
    verifyMismatch.add(1);
    console.error(`CREATOR VERIFY failed: status ${res.status} ${String(res.body).slice(0, 200)}`);
    return;
  }
  const cur = res.json('current') || {};
  const engagements = parseInt(cur.engagements || '0', 10);
  const gained = parseInt(cur.followersGained || '0', 10);
  if (engagements < 0 || gained < 0) verifyMismatch.add(1);
  console.log(`CREATOR VERIFY engagements=${engagements} followers_gained=${gained} (compare with creator_like_ok and creator_follow_ok in the summary)`);
}
