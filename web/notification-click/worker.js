self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const updatesUrl = new URL('/notifications', self.location.origin).href;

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
