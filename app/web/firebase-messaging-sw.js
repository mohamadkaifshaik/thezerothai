// Minimal FCM Web Push service worker (no external scripts, no hardcoded keys).
// Registered automatically by firebase_messaging_web at /firebase-messaging-sw.js.

self.addEventListener('push', (event) => {
  if (!event.data) return;
  let payload = {};
  try {
    payload = event.data.json();
  } catch (_) {
    return;
  }
  const data = payload.data || {};
  const type = data.type || '';
  // Silent nudges (message_sync, message_read) carry no visible banner, but
  // wake open tabs via postMessage so they run immediate ordered MLS catch-up.
  if (type === 'message_sync' || type === 'message_read') {
    event.waitUntil(
      self.clients
        .matchAll({ type: 'window', includeUncontrolled: true })
        .then((clients) => {
          for (const client of clients) {
            client.postMessage({
              source: 'dzeroth-push',
              type,
              conversationId: data.conversationId || '',
            });
          }
        }),
    );
    return;
  }
  if (!payload.notification) {
    return;
  }
  const title = payload.notification.title || 'Notification';
  const body = payload.notification.body || '';
  const tag =
    type === 'message' && data.conversationId
      ? `conv:${data.conversationId}`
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
  let path = '/';
  if (
    data.type === 'message' &&
    typeof data.conversationId === 'string' &&
    /^[0-9a-f]{32}$/.test(data.conversationId)
  ) {
    path = `/messages/${data.conversationId}`;
  }
  const targetUrl = new URL(path, self.location.origin).href;
  event.waitUntil(
    self.clients
      .matchAll({ type: 'window', includeUncontrolled: true })
      .then(async (clients) => {
        for (const client of clients) {
          if (client.url.startsWith(self.location.origin) && 'focus' in client) {
            if (path !== '/' && client.url !== targetUrl && 'navigate' in client) {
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
