// node --test app/test/web/firebase_messaging_sw_test.mjs
// The service worker's notificationPath must open what notificationLocation (Dart) opens.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';

const handlers = {};
const shown = [];
const told = [];
globalThis.self = {
  addEventListener: (type, handler) => { handlers[type] = handler; },
  registration: {
    showNotification: async (title, options) => { shown.push(options); },
    getNotifications: async () => [],
  },
  clients: { matchAll: async () => [{ postMessage: (m) => told.push(m) }] },
};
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

async function push(data, notification) {
  let work;
  handlers.push({
    data: { json: () => ({ data, notification }) },
    waitUntil: (p) => { work = p; },
  });
  await work;
}

test('each chat has its own notification, group chats too', async () => {
  const other = 'f'.repeat(32);
  await push({ type: 'message', conversationId: conv }, { title: 'a' });
  await push({ type: 'group_message', conversationId: conv }, { title: 'a' });
  await push({ type: 'group_message', conversationId: other }, { title: 'a' });
  const tags = shown.map((o) => o.tag);
  assert.equal(tags[0], `conv:${conv}`);
  assert.equal(new Set(tags.slice(1)).size, 2);
});

test('a silent nudge tells the open tabs and shows nothing', async () => {
  shown.length = 0;
  await push({ type: 'message_sync', conversationId: conv });
  assert.deepEqual(told, [
    { source: 'dzeroth-push', type: 'message_sync', conversationId: conv },
  ]);
  assert.equal(shown.length, 0);
});
