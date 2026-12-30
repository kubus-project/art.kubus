// @ts-nocheck
// This file is a Flutter web template and contains `{{...}}` placeholders that
// are replaced during `flutter build web`. IDE TypeScript checking will flag
// those placeholders as syntax errors unless disabled.
{
  // Flutter passes the fetch promise directly to compileStreaming. Headers can
  // succeed before the body fails, so follow that promise inside the loader only.
  const canvasKitRequests = new WeakSet();
  const failCanvasKit = request => {
    if (!canvasKitRequests.delete(request)) return;
    stopWatchingEngineStart();
    startup?.fail();
  };
  const fetch = (input, init) => {
    const request = globalThis.fetch(input, init);
    const url = new URL(input.url || input, location.href);
    if (url.origin === location.origin && /^\/canvaskit\/(?:[^/]+\/)?canvaskit\.wasm$/.test(url.pathname)) {
      canvasKitRequests.add(request);
      request.then(response => { if (!response.ok) failCanvasKit(request); }, () => failCanvasKit(request));
    }
    return request;
  };
  const WebAssembly = Object.create(globalThis.WebAssembly || null);
  if (WebAssembly.compileStreaming) {
    WebAssembly.compileStreaming = (source, ...options) => {
      const compilation = globalThis.WebAssembly.compileStreaming(source, ...options);
      if (canvasKitRequests.has(source)) compilation.catch(() => failCanvasKit(source));
      return compilation;
    };
  }
  {{flutter_js}}
}

{{flutter_build_config}}

// Force self-hosted CanvasKit (prevents falling back to the gstatic CDN).
_flutter.buildConfig.useLocalCanvasKit = true;

const takeover = globalThis.kubusPublicTakeover;
const startup = takeover || globalThis.kubusStart;
takeover?.bootstrapStarted();
const publicHost = document.getElementById("flutter-host");
const publicEntity = document.getElementById("kubus-public-entity-bootstrap");
const isPublicPage = Boolean(publicHost || publicEntity);
const canAutoStart = !isPublicPage || Boolean(takeover);
const flutterServiceWorkerVersion = {{flutter_service_worker_version}};
globalThis.__kubusBuildVersion ||= String(
  flutterServiceWorkerVersion || _flutter.buildConfig.engineRevision || "dev",
);

const engineConfig = {
  renderer: "canvaskit",
  entrypointBaseUrl: "/",
  assetBase: "/",
  canvasKitBaseUrl: "/canvaskit/",
};
const takeoverHost = takeover?.hostElement();
if (takeoverHost) {
  engineConfig.hostElement = takeoverHost;
}

// Engine start-up failures do not always reach the catch handlers below. When only canvaskit.wasm fails, the loader
// rejects detached promises (TypeError "Failed to fetch" raised from this file, or a WebAssembly "compile ... HTTP
// status code is not ok" error), so the takeover controller would show the loading state forever. Until the engine is
// ready, such a rejection is a failed start. Only rejections that name the engine's own loader or assets count;
// A request that only hangs raises no error, so the takeover controller or app shell offers Retry after its limit.
let stopWatchingEngineStart = () => {};
let legacyEngineStartTimer = null;
const clearLegacyEngineStartTimer = () => {
  if (legacyEngineStartTimer !== null) {
    globalThis.clearTimeout(legacyEngineStartTimer);
    legacyEngineStartTimer = null;
  }
};
globalThis.addEventListener("flutter-first-frame", () => {
  try {
    globalThis.sessionStorage.setItem("kubus-app-started", "1");
  } catch (_) {
    // Session storage can be disabled. The first frame must still be a successful app start.
  }
}, { once: true });
// Firefox and Safari raise a bare fetch error with an EMPTY stack ("NetworkError when attempting to fetch resource.",
// "Load failed"). Nothing else on a server-rendered entity page makes network calls before the engine is ready, so such a
// rejection with an empty or engine-owned stack is the engine's; one carrying another script's stack is not.
const GENERIC_FETCH_FAILURE = /^(Failed to fetch|NetworkError when attempting to fetch resource\.?|Load failed|Fetch failed)$/i;
const isEngineStartupRejection = (reason) => {
  const text = String((reason && reason.message) || reason || "");
  const stack = String((reason && reason.stack) || "");
  if (/service ?worker/i.test(text)) return false;
  const ownStack = stack.includes("flutter_bootstrap.js") || stack.includes("canvaskit") || stack.includes("main.dart.js");
  if (GENERIC_FETCH_FAILURE.test(text.trim()) && (stack === "" || ownStack)) return true;
  return /canvaskit|skwasm|WebAssembly|application\/wasm|dynamically imported module/i.test(text) || ownStack;
};
const watchEngineStart = () => {
  if (!startup) return;
  const onRejection = (event) => {
    // Bare fetch errors are attributable only on the otherwise quiet public document.
    if (!takeover && !event.reason?.stack && GENERIC_FETCH_FAILURE.test(String(event.reason?.message || event.reason))) return;
    if (!isEngineStartupRejection(event.reason)) return;
    stopWatchingEngineStart();
    startup.fail();
  };
  stopWatchingEngineStart = () => {
    globalThis.removeEventListener("unhandledrejection", onRejection);
    clearLegacyEngineStartTimer();
  };
  globalThis.addEventListener("unhandledrejection", onRejection);
  // A controller from the previous release owns no startup deadline once the new bootstrap is cached.
  // Keep its remaining budget only for that mixed-version pair; the current controller owns its timer.
  if (typeof takeover?.engineStartRemainingMs === "function") {
    let remaining;
    try { remaining = takeover.engineStartRemainingMs(); } catch (_) { remaining = null; }
    if (typeof remaining === "number" && Number.isFinite(remaining)) {
      legacyEngineStartTimer = globalThis.setTimeout(() => {
        legacyEngineStartTimer = null;
        stopWatchingEngineStart();
        startup.fail();
      }, Math.max(0, remaining));
    }
  }
  if (!takeover) globalThis.addEventListener("flutter-first-frame", stopWatchingEngineStart, { once: true });
};

const startEngine = () => {
  watchEngineStart();
  try {
    Promise.resolve(_flutter.loader.load({
      serviceWorkerSettings: {
        serviceWorkerVersion: flutterServiceWorkerVersion,
      },
      config: engineConfig,
      onEntrypointLoaded: async (engineInitializer) => {
        try {
          const appRunner = await engineInitializer.initializeEngine(engineConfig);
          stopWatchingEngineStart();
          takeover?.engineReady();
          await appRunner.runApp();
        } catch (_) {
          stopWatchingEngineStart();
          startup?.fail();
        }
      },
    })).catch(() => {
      stopWatchingEngineStart();
      startup?.fail();
    });
  } catch (_) {
    stopWatchingEngineStart();
    startup?.fail();
  }
};

// Public records stay as server-rendered pages. After load and idle, warm the browser's own HTTP cache quietly;
// the existing takeover wish is the only path that starts the engine. App routes still start immediately.
let prefetchStopped = false;
let prefetchScheduled = false;
let prefetchAbortController = null;
const stopPrefetch = () => {
  prefetchStopped = true;
  prefetchAbortController?.abort();
};
const shouldPrefetch = () => {
  try {
    const connection = globalThis.navigator?.connection;
    return !connection?.saveData && !["slow-2g", "2g", "3g"].includes(connection?.effectiveType);
  } catch (_) {
    return true;
  }
};
const waitUntilVisible = () => {
  if (!document.hidden) return Promise.resolve();
  return new Promise((resolve) => {
    const onVisibilityChange = () => {
      if (document.hidden) return;
      document.removeEventListener("visibilitychange", onVisibilityChange);
      resolve();
    };
    document.addEventListener("visibilitychange", onVisibilityChange);
  });
};
const canvasKitPrefetchFolder = () => {
  const config = engineConfig;
  const supportsChromiumCanvasKit =
    typeof globalThis.Intl?.v8BreakIterator !== "undefined" &&
    typeof globalThis.Intl?.Segmenter !== "undefined" &&
    typeof globalThis.ImageDecoder !== "undefined" &&
    (globalThis.navigator?.vendor === "Google Inc." || globalThis.navigator?.userAgent?.includes("Edg/"));
  if (config.canvasKitVariant === "experimentalWebParagraph") return "experimental_webparagraph/";
  return supportsChromiumCanvasKit && config.canvasKitVariant !== "full" ? "chromium/" : "";
};
const prefetchPublicEntityAssets = async () => {
  const canvasKitFolder = canvasKitPrefetchFolder();
  const base = engineConfig.canvasKitBaseUrl;
  const resources = [
    "/main.dart.js",
    new URL(`${canvasKitFolder}canvaskit.js`, new URL(base, location.href)).href,
    new URL(`${canvasKitFolder}canvaskit.wasm`, new URL(base, location.href)).href,
    "/assets/FontManifest.json",
    "/assets/AssetManifest.bin.json",
  ];
  for (let index = 0; index < resources.length; index += 1) {
    const resource = resources[index];
    if (prefetchStopped) return;
    await waitUntilVisible();
    if (prefetchStopped) return;
    const controller = typeof AbortController === "function" ? new AbortController() : null;
    prefetchAbortController = controller;
    const abortWhenHidden = () => {
      if (document.hidden) controller?.abort();
    };
    document.addEventListener("visibilitychange", abortWhenHidden);
    try {
      const response = await globalThis.fetch(resource, {
        credentials: "same-origin",
        priority: "low",
        ...(controller ? { signal: controller.signal } : {}),
      });
      if (!response.ok) throw new Error("public asset prefetch failed");
    } catch (_) {
      if (prefetchStopped) return;
      if (document.hidden) {
        index -= 1;
        continue;
      }
      return;
    } finally {
      document.removeEventListener("visibilitychange", abortWhenHidden);
      if (prefetchAbortController === controller) prefetchAbortController = null;
    }
  }
};
const AUTO_START_LOAD_CEILING_MS = 6000;
const startWhenDocumentIsPainted = () => {
  let started = false;
  const go = () => {
    if (started) return;
    started = true;
    stopPrefetch();
    startEngine();
  };
  takeover?.registerStartNow?.(go);
  const afterLoad = (callback) => {
    if (prefetchScheduled || started) return;
    prefetchScheduled = true;
    const schedule = () => {
      if (prefetchStopped || started) return;
      if (document.hidden) {
        waitUntilVisible().then(schedule);
        return;
      }
      if (typeof globalThis.requestIdleCallback === "function") {
        globalThis.requestIdleCallback(() => globalThis.setTimeout(callback, 150), { timeout: 2000 });
      } else {
        globalThis.setTimeout(callback, 1000);
      }
    };
    schedule();
  };
  const afterLoadForPublicPage = () => {
    if (canAutoStart && (takeover?.shouldAutoStart || document.documentElement.classList?.contains("kubus-takeover-auto-start"))) {
      afterLoad(go);
      return;
    }
    if (!shouldPrefetch()) return;
    afterLoad(() => {
      prefetchPublicEntityAssets().catch(() => {
        // Prefetch is optional: a tap starts the app all the same.
      });
    });
  };
  if (document.readyState === "complete") {
    afterLoadForPublicPage();
  } else {
    globalThis.addEventListener("load", afterLoadForPublicPage, { once: true });
    // Someone already in the app gets the app back even when one picture never finishes loading.
    if (canAutoStart && (takeover?.shouldAutoStart || document.documentElement.classList?.contains("kubus-takeover-auto-start"))) {
      globalThis.setTimeout(() => afterLoad(go), AUTO_START_LOAD_CEILING_MS);
    }
  }
};

if (isPublicPage) {
  startWhenDocumentIsPainted();
} else if (!globalThis.kubusClearingWorker) {
  startEngine();
}
