// Shows notifications while the app is closed. It lives in its own folder, and so
// its own scope, because Flutter's service worker unregisters whatever owns "/".
'use strict';

const api = new URL(self.location.href).searchParams.get('api');
// Safari takes the permission away from a page that receives a push without showing it.
const mustShow = /safari/i.test(navigator.userAgent) && !/chrome|chromium|android/i.test(navigator.userAgent);

// Whether alerts have room for a picture. macOS and Firefox only show the icon, so the
// picture takes the place of the author's face there.
const showsImages = 'image' in Notification.prototype && !/macintosh/i.test(navigator.userAgent);

self.addEventListener('install', () => self.skipWaiting());

self.addEventListener('push', (event) => {
  event.waitUntil(show(event.data.json()));
});

async function show({ id, title, body, icon, image, url }) {
  const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  // The member is already looking at the app.
  if (!mustShow && windows.some((w) => w.focused)) return;
  await self.registration.showNotification(title, {
    body,
    icon: (!showsImages && image) || icon || '/icons/Icon-192.png',
    ...(showsImages && image && { image }),
    tag: `${id}`,
    data: { id, url },
  });
}

self.addEventListener('notificationclick', (event) => {
  const { id, url } = event.notification.data;
  event.notification.close();
  event.waitUntil(Promise.all([self.clients.openWindow(url), markRead(id)]));
});

async function markRead(id) {
  const subscription = await self.registration.pushManager.getSubscription();
  if (!subscription) return;
  await fetch(`${api}/push/read`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ endpoint: subscription.endpoint, id }),
  }).catch(() => undefined);
}
