// node --test app/test/web/firebase_messaging_sw_test.mjs
// The service worker's notificationPath must open what notificationLocation (Dart) opens.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';

globalThis.self = { addEventListener() {} };
const require = createRequire(import.meta.url);
const { notificationPath } = require('../../web/firebase-messaging-sw.js');

const conv = '0123456789abcdef0123456789abcdef';
const snow = '1234567890123456789';

test('every type opens the same place as the app', () => {
  const cases = [
    [{ type: 'message', conversationId: conv }, `/messages/${conv}`],
    [{ type: 'message', conversationId: 'ABC' }, null],
    [{ type: 'group_message', conversationId: conv }, `/messages/groups/${conv}`],
    [{ type: 'beacon_updated', beaconId: snow }, `/plans/${snow}`],
    [{ type: 'beacon_request', beaconId: '12' }, null],
    [{ type: 'community_join_request', communityId: snow }, `/communities/${snow}/requests`],
    [{ type: 'community_banned', communityId: snow }, `/communities/${snow}`],
    [{ type: 'community_owner', communityId: 'x' }, null],
    [{ type: 'follow_request', actorId: 'u1' }, '/follow-requests'],
    [{ type: 'follow', actorId: 'u1', postId: '9' }, '/u/u1'],
    [{ type: 'follow_accepted', actorId: 'u1' }, '/u/u1'],
    [{ type: 'like', postId: '77', actorId: 'u1' }, '/post/77'],
    [{ type: 'reply', postId: 'a/b' }, '/post/a%2Fb'],
    [{ type: 'follow', actorId: 'uzzzzzzzzzzzzzzzzzzzzzzzzzz' }, null],
    [{ type: 'badge_sync' }, null],
    [{}, null],
  ];
  for (const [data, want] of cases) {
    assert.equal(notificationPath(data), want, JSON.stringify(data));
  }
});
