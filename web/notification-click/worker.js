self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  let updatesUrl = new URL('/notifications', self.location.origin).href;
  // An alert with no row in Updates carries its own target path. It is opened
  // only when it is a plain same-site path that resolves to this origin.
  try {
    const data = JSON.parse(event.notification.data);
    const path = data && data.clickPath;
    if (typeof path === 'string' && /^\/(?!\/)[^\\\x00-\x20\x7f]*$/.test(path)) {
      const target = new URL(path, self.location.origin);
      if (target.origin === self.location.origin) {
        updatesUrl = target.href;
      }
    }
  } catch (_) {
    // No usable data: Updates.
  }

  event.waitUntil((async () => {
    const clients = await self.clients.matchAll({
      type: 'window',
      includeUncontrolled: true,
    });
    const existing = clients.find((client) => {
      return new URL(client.url).origin === self.location.origin;
    });

    if (existing) {
      try {
        const navigated = await existing.navigate(updatesUrl);
        await (navigated ?? existing).focus();
        return;
      } catch (_) {
        // A closed or navigating tab may no longer accept navigation.
      }
    }

    await self.clients.openWindow(updatesUrl);
  })());
});
