import { buildStableApiStub } from '../web_runtime_contract.mjs';

export async function installStableNetworkStubs(page) {
  await page.routeWebSocket(
    /^wss:\/\/api\.kubus\.site\/socket\.io\//,
    (webSocket) => {
      webSocket.onMessage((message) => {
        const text = message.toString();
        if (text === '2') {
          webSocket.send('3');
        } else if (text.startsWith('40')) {
          webSocket.send('40{"sid":"qa-socket"}');
        }
      });
      webSocket.send(
        '0{"sid":"qa-engine","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":1000000}',
      );
    },
  );

  await page.route(/^https:\/\/api\.kubus\.site\//, async (route) => {
    const request = route.request();
    await route.fulfill(buildStableApiStub(request.url(), request.method()));
  });

  await page.route('https://accounts.google.com/gsi/client**', async (route) => {
    await route.fulfill({
      status: 200,
      contentType: 'application/javascript; charset=utf-8',
      body: `
        (() => {
          const noop = () => {};
          const promptMoment = {
            isDisplayed: () => false,
            isNotDisplayed: () => true,
            isSkippedMoment: () => true,
            isDismissedMoment: () => false,
            getNotDisplayedReason: () => 'qa-stub',
            getSkippedReason: () => 'qa-stub',
            getDismissedReason: () => 'qa-stub'
          };
          window.google = window.google || {};
          window.google.accounts = window.google.accounts || {};
          window.google.accounts.id = Object.assign({
            initialize: noop,
            prompt: (callback) => {
              if (typeof callback === 'function') callback(promptMoment);
            },
            renderButton: noop,
            cancel: noop,
            disableAutoSelect: noop,
            revoke: (_hint, callback) => {
              if (typeof callback === 'function') callback({ successful: true });
            }
          }, window.google.accounts.id || {});
          window.google.accounts.oauth2 = Object.assign({
            initTokenClient: () => ({ requestAccessToken: noop }),
            initCodeClient: () => ({ requestCode: noop }),
            hasGrantedAllScopes: () => false,
            hasGrantedAnyScope: () => false,
            revoke: noop
          }, window.google.accounts.oauth2 || {});
        })();
      `,
    });
  });
}
