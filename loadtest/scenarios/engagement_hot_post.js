// engagement_hot_post: one post under a burst of likes, unlikes, reposts and undone reposts (Engagement audit E-18). Every
// like and repost of a viral post lands on one post document (or, past HOT_COUNTER_THRESHOLD, on its counter shards), so
// this drives LIKE_RATE likes and REPOST_RATE reposts a second at one post from distinct fans and checks that the counts
// the post shows at the end match what the calls committed. Never point it at dzeroth-dev or dzeroth-prod.
//
//   setup()   Mints NUM_FANS + 1 users (user 0 is the author) and has the author post one post.
//   likes     LIKE_RATE (default 10) a second for DURATION s (default 60). Iteration i is fan i liking the post; every
//             UNLIKE_EVERY-th fan (default 5) unlikes it straight after, in the same iteration, so likes and unlikes race
//             on the counter. Counters: hot_like_ok, hot_unlike_ok, hot_like_contention (ABORTED / UNAVAILABLE / 409 /
//             503), hot_like_other.
//   reposts   REPOST_RATE (default 4) a second for DURATION s. Iteration j is fan NUM_FANS - 1 - j reposting; every
//             UNDO_EVERY-th one (default 3) undoes it straight after. Counters: hot_repost_ok, hot_undo_ok,
//             hot_repost_contention, hot_repost_other.
//   verify    From VERIFY_DELAY s after both end (default 10), GetPost by the author every 5 s until two reads agree or
//             VERIFY_WAIT s (default 60) pass, then prints HOT VERIFY with likeCount and repostCount. They must equal
//             hot_like_ok - hot_unlike_ok and hot_repost_ok - hot_undo_ok in the end-of-test summary (k6 cannot compare
//             two metrics in a threshold, so the reader compares them, as in creator_hot). hot_count_mismatch fails the
//             run only when the read fails or a count is negative.
//
// Cold path (default): HOT_COUNTER_THRESHOLD unset, every write increments the post document, and HOT VERIFY must match
// the summary. Hot path: run the API with HOT_COUNTER_THRESHOLD set low (for example 20) and HOT=1 here; the counts then
// move through posts/{id}/viewShards and only match after the counter rollup tick (/internal/cron/view-rollup) folds
// them, so call GetPost again after that tick and compare then. With HOT=1 a failed verify read does not fail the run. The emulator does not reproduce
// real Firestore's write rate per document, so this checks that no like or repost is lost or double counted, not
// capacity.
//
// API requirements (a local API against the emulators): ENV=local FEATURE_POSTS=on FEATURE_ENGAGEMENT=on, and these raised
// because every virtual user shares 127.0.0.1: RATE_LIMIT_PER_IP_PER_MIN, RATE_LIMIT_PRE_AUTH_IP_PER_MIN,
// RATE_LIMIT_POST_CREATE_PER_MIN (setup only). The default ENGAGEMENT_MUTATIONS_PER_DAY
// (1000) does not bind: each fan makes at most two engagement calls per run.
//
//   k6 run loadtest/scenarios/engagement_hot_post.js      # or: make loadtest SCENARIO=engagement_hot_post
//   LIKE_RATE=25 REPOST_RATE=8 NUM_FANS=2000 k6 run loadtest/scenarios/engagement_hot_post.js   # a hotter post
//   node loadtest/analyzers/analyze_logs.js api.log LikePost      # server latency
import exec from 'k6/execution';
import { Counter } from 'k6/metrics';
import { sleep } from 'k6';
import { mintUsers, rpcCall } from '../lib/graph_common.js';

const POSTS_SVC = 'dzeroth.posts.v1.PostService';
const ENG = 'dzeroth.engagement.v1.EngagementService';

const NUM_FANS = parseInt(__ENV.NUM_FANS || '1000', 10);
const LIKE_RATE = parseInt(__ENV.LIKE_RATE || '10', 10);
const REPOST_RATE = parseInt(__ENV.REPOST_RATE || '4', 10);
const UNLIKE_EVERY = parseInt(__ENV.UNLIKE_EVERY || '5', 10);
const UNDO_EVERY = parseInt(__ENV.UNDO_EVERY || '3', 10);
const DURATION = parseInt(__ENV.DURATION || '60', 10);
const VERIFY_DELAY = parseInt(__ENV.VERIFY_DELAY || '10', 10);
const VERIFY_WAIT = parseInt(__ENV.VERIFY_WAIT || '60', 10);
const HOT = __ENV.HOT === '1';

// Likes use fans from the front, reposts from the back, so no fan does both and each fan acts at most once per kind.
if ((LIKE_RATE + REPOST_RATE) * DURATION > NUM_FANS) {
  throw new Error(`engagement_hot_post: ${(LIKE_RATE + REPOST_RATE) * DURATION} calls need more than NUM_FANS = ${NUM_FANS} fans`);
}

const likeOk = new Counter('hot_like_ok');
const unlikeOk = new Counter('hot_unlike_ok');
const likeContention = new Counter('hot_like_contention');
const likeOther = new Counter('hot_like_other');
const repostOk = new Counter('hot_repost_ok');
const undoOk = new Counter('hot_undo_ok');
const repostContention = new Counter('hot_repost_contention');
const repostOther = new Counter('hot_repost_other');
const countMismatch = new Counter('hot_count_mismatch');

export const options = {
  setupTimeout: '1800s',
  scenarios: {
    likes: {
      executor: 'constant-arrival-rate', exec: 'like', rate: LIKE_RATE, timeUnit: '1s', duration: `${DURATION}s`,
      preAllocatedVUs: 20, maxVUs: 100,
    },
    reposts: {
      executor: 'constant-arrival-rate', exec: 'repost', rate: REPOST_RATE, timeUnit: '1s', duration: `${DURATION}s`,
      preAllocatedVUs: 10, maxVUs: 50,
    },
    verify: {
      executor: 'shared-iterations', exec: 'verify', vus: 1, iterations: 1, startTime: `${DURATION + VERIFY_DELAY}s`,
      maxDuration: `${VERIFY_WAIT + 30}s`,
    },
  },
  thresholds: {
    hot_like_other: ['count==0'],
    hot_repost_other: ['count==0'],
    hot_count_mismatch: ['count==0'],
  },
};

function must(res, what) {
  if (res.status !== 200) throw new Error(`setup: ${what}: status ${res.status}: ${String(res.body).slice(0, 300)}`);
  return res;
}

const contention = (res) => res.status === 503 || res.status === 409 || /UNAVAILABLE|ABORTED|aborted|unavailable/.test(String(res.body));

const key = (run, what, i) => `ehot-${run}-${what}-${i}-0123456789`.slice(0, 64);

export function setup() {
  const run = Math.floor(Date.now() / 1000).toString(36);
  const users = mintUsers(NUM_FANS + 1, 'ehot');
  const author = users[0];
  const res = rpcCall(POSTS_SVC, 'CreatePost', { idempotencyKey: key(run, 'post', 0), text: `engagement_hot_post ${run}` }, author.idToken, 'CreatePost');
  const postId = must(res, 'CreatePost').json('post.post.postId');
  console.log(`HOT SETUP run=${run} author=${author.uid} fans=${NUM_FANS} post=${postId}`);
  // Tokens only for the fans: setup data is copied into every VU.
  return { run, author, fans: users.slice(1).map((u) => u.idToken), postId };
}

// record sorts one response into ok, contention or other, and returns whether it committed.
function record(res, ok, cont, other, what) {
  if (res.status === 200) { ok.add(1); return true; }
  if (contention(res)) { cont.add(1); return false; }
  other.add(1);
  console.error(`${what} status=${res.status} body=${String(res.body).slice(0, 200)}`);
  return false;
}

export function like(d) {
  const i = exec.scenario.iterationInTest;
  if (i >= LIKE_RATE * DURATION) return; // the executor can start one more than rate x duration
  const fan = d.fans[i];
  const liked = record(rpcCall(ENG, 'LikePost', { idempotencyKey: key(d.run, 'like', i), postId: d.postId }, fan, 'LikePost'),
    likeOk, likeContention, likeOther, `LikePost i=${i}`);
  if (liked && i % UNLIKE_EVERY === 0) {
    record(rpcCall(ENG, 'UnlikePost', { idempotencyKey: key(d.run, 'unlike', i), postId: d.postId }, fan, 'UnlikePost'),
      unlikeOk, likeContention, likeOther, `UnlikePost i=${i}`);
  }
}

export function repost(d) {
  const j = exec.scenario.iterationInTest;
  if (j >= REPOST_RATE * DURATION) return;
  const fan = d.fans[d.fans.length - 1 - j];
  const reposted = record(rpcCall(ENG, 'RepostPost', { idempotencyKey: key(d.run, 'repost', j), postId: d.postId }, fan, 'RepostPost'),
    repostOk, repostContention, repostOther, `RepostPost j=${j}`);
  if (reposted && j % UNDO_EVERY === 0) {
    record(rpcCall(ENG, 'UndoRepost', { idempotencyKey: key(d.run, 'undo', j), postId: d.postId }, fan, 'UndoRepost'),
      undoOk, repostContention, repostOther, `UndoRepost j=${j}`);
  }
}

// verify cannot read the run's counters, so it reads the post and compares the counts with the committed totals the
// end-of-test summary prints. It retries for VERIFY_WAIT s; the reader compares HOT VERIFY with the summary.
export function verify(d) {
  const deadline = Date.now() + VERIFY_WAIT * 1000;
  let last = null;
  for (;;) {
    const res = rpcCall(POSTS_SVC, 'GetPost', { postId: d.postId }, d.author.idToken, 'GetPost');
    if (res.status !== 200) {
      console.error(`HOT VERIFY GetPost failed: status ${res.status} ${String(res.body).slice(0, 200)}`);
      if (!HOT) countMismatch.add(1);
      return;
    }
    const post = res.json('post.post') || {};
    const cur = { likes: parseInt(post.likeCount || '0', 10), reposts: parseInt(post.repostCount || '0', 10) };
    const stable = last && last.likes === cur.likes && last.reposts === cur.reposts;
    last = cur;
    if (cur.likes < 0 || cur.reposts < 0) {
      console.error(`HOT VERIFY negative count like_count=${cur.likes} repost_count=${cur.reposts}`);
      countMismatch.add(1);
      return;
    }
    if (stable || Date.now() >= deadline) break;
    sleep(5);
  }
  console.log(`HOT VERIFY like_count=${last.likes} repost_count=${last.reposts} hot=${HOT} (must equal hot_like_ok - hot_unlike_ok and hot_repost_ok - hot_undo_ok in the summary${HOT ? ', after the counter rollup tick' : ''})`);
}
