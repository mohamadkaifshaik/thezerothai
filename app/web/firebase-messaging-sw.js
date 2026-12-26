// Minimal FCM Web Push service worker (no external scripts, no hardcoded keys).
// Registered automatically by firebase_messaging_web at /firebase-messaging-sw.js.

// The app location a notification opens: the same rules as notificationLocation
// (lib/features/notifications/domain/notification_location.dart). Ids are checked
// before any path is built; anything malformed opens the notifications list.
// Kept in step by test/web/firebase_messaging_sw_test.mjs.
const CONVERSATION_ID = /^[0-9a-f]{32}$/;
const SNOWFLAKE_ID = /^[0-9]{19}$/;
const UNAVAILABLE_USER_ID = 'uzzzzzzzzzzzzzzzzzzzzzzzzzz';
const COMMUNITY_TYPES = new Set([
  'community_banned',
  'community_unbanned',
  'community_moderator_added',
  'community_moderator_removed',
  'community_removed',
  'community_owner',
  'community_join_request',
  'community_join_approved',
  'community_post_approved',
  'community_post_declined',
]);
const BEACON_TYPES = new Set([
  'beacon_request',
  'beacon_accepted',
  'beacon_cancelled',
  'beacon_updated',
]);
const MESSAGE_TYPES = new Set(['message', 'message_sync', 'message_read']);
const GROUP_TYPES = new Set(['group_message', 'group_sync']);
// Silent nudges: no banner. badge_sync means the inbox was seen on another device.
const SILENT_TYPES = new Set(['message_sync', 'message_read', 'group_sync', 'badge_sync']);

function str(value) {
  return typeof value === 'string' ? value : '';
}

function notificationPath(data) {
  const type = str(data.type);
  const enc = encodeURIComponent;
  if (COMMUNITY_TYPES.has(type)) {
    const id = str(data.communityId);
    if (!SNOWFLAKE_ID.test(id)) return null;
    return type === 'community_join_request'
      ? `/communities/${enc(id)}/requests`
      : `/communities/${enc(id)}`;
  }
  if (BEACON_TYPES.has(type)) {
    const id = str(data.beaconId);
    return SNOWFLAKE_ID.test(id) ? `/plans/${enc(id)}` : null;
  }
  if (GROUP_TYPES.has(type)) {
    const id = str(data.conversationId);
    return CONVERSATION_ID.test(id) ? `/messages/groups/${id}` : null;
  }
  if (MESSAGE_TYPES.has(type)) {
    const id = str(data.conversationId);
    return CONVERSATION_ID.test(id) ? `/messages/${id}` : null;
  }
  if (type === 'badge_sync') return null;
  if (type === 'follow_request') return '/follow-requests';
  const postId = str(data.postId);
  if (type !== 'follow' && type !== 'follow_accepted' && postId !== '') {
    return `/post/${enc(postId)}`;
  }
  const actorId = str(data.actorId);
  if (actorId !== '' && actorId !== UNAVAILABLE_USER_ID) {
    return `/u/${enc(actorId)}`;
  }
  return null;
}

// Posted activity notifications (everything but direct and group messages), closed by a badge_sync.
async function closeActivityNotifications() {
  const shown = await self.registration.getNotifications();
  for (const n of shown) {
    const type = str((n.data || {}).type);
    if (!MESSAGE_TYPES.has(type) && !GROUP_TYPES.has(type)) n.close();
  }
}

function tellClients(message) {
  return self.clients
    .matchAll({ type: 'window', includeUncontrolled: true })
    .then((clients) => {
      for (const client of clients) {
        client.postMessage({ source: 'dzeroth-push', ...message });
      }
    });
}

self.addEventListener('push', (event) => {
  if (!event.data) return;
  let payload = {};
  try {
    payload = event.data.json();
  } catch (_) {
    return;
  }
  const data = payload.data || {};
  const type = str(data.type);
  // Silent nudges carry no visible banner, but wake open tabs via postMessage
  // so they run immediate ordered MLS catch-up (or clear the badge).
  if (SILENT_TYPES.has(type)) {
    const work = [tellClients({ type, conversationId: str(data.conversationId) })];
    if (type === 'badge_sync') {
      work.push(closeActivityNotifications());
      if (self.navigator && 'clearAppBadge' in self.navigator) {
        work.push(self.navigator.clearAppBadge().catch(() => {}));
      }
    }
    event.waitUntil(Promise.all(work));
    return;
  }
  if (!payload.notification) {
    return;
  }
  const title = payload.notification.title || 'Notification';
  const body = payload.notification.body || '';
  const tag =
    (type === 'message' || type === 'group_message') &&
    CONVERSATION_ID.test(str(data.conversationId))
      ? `${type === 'message' ? 'conv' : 'group'}:${data.conversationId}`
      : type || 'dzeroth';
  event.waitUntil(
    self.registration.showNotification(title, {
      body,
      tag,
      icon: '/icons/Icon-192.png',
      data,
    }),
  );
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = (event.notification && event.notification.data) || {};
  const path = notificationPath(data) || '/notifications';
  const targetUrl = new URL(path, self.location.origin).href;
  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then(async (clients) => {
        for (const client of clients) {
          if (client.url.startsWith(self.location.origin) && 'focus' in client) {
            if (client.url !== targetUrl && 'navigate' in client) {
              try {
                await client.navigate(targetUrl);
              } catch (_) {
                // Fall back to focusing the existing tab if navigate is rejected.
              }
            }
            return client.focus();
          }
        }
        return self.clients.openWindow(targetUrl);
      }),
  );
});

// For test/web/firebase_messaging_sw_test.mjs (a service worker has no module exports).
if (typeof module !== 'undefined') module.exports = { notificationPath };
