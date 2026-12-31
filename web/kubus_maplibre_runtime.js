(function () {
  "use strict";

  if (globalThis.kubusMapLibreRuntimeReady) {
    return;
  }

  const buildVersion = encodeURIComponent(
    String(globalThis.__kubusBuildVersion || "dev"),
  );
  const ensureStyles = () => {
    if (document.getElementById("kubus-maplibre-runtime-styles")) return;
    const stylesheet = document.createElement("link");
    stylesheet.id = "kubus-maplibre-runtime-styles";
    stylesheet.rel = "stylesheet";
    stylesheet.href = `/local/maplibre-gl/maplibre-gl.css?v=${buildVersion}`;
    document.head.appendChild(stylesheet);
  };

  const loadScript = (id, src) =>
    new Promise((resolve, reject) => {
      const existing = document.getElementById(id);
      if (existing) {
        if (existing.dataset.loaded === "true") {
          resolve();
          return;
        }
        existing.addEventListener("load", resolve, { once: true });
        existing.addEventListener("error", reject, { once: true });
        return;
      }

      const script = document.createElement("script");
      script.id = id;
      script.src = src;
      script.async = false;
      script.addEventListener(
        "load",
        () => {
          script.dataset.loaded = "true";
          resolve();
        },
        { once: true },
      );
      // A script that failed never reports again: take it out, so that the next
      // attempt asks for it anew.
      script.addEventListener(
        "error",
        (error) => {
          script.remove();
          reject(error);
        },
        { once: true },
      );
      document.head.appendChild(script);
    });

  // Starts loading, and starts again when the app asks after a failure.
  globalThis.kubusMapLibreRuntimeLoad = () => {
    ensureStyles();
    const ready = loadScript(
      "kubus-maplibre-runtime-script",
      `/local/maplibre-gl/maplibre-gl-csp.js?v=${buildVersion}`,
    ).then(async () => {
      if (!globalThis.maplibregl) {
        throw new Error("MapLibre runtime did not expose maplibregl");
      }
      globalThis.maplibregl.setWorkerUrl(
        `/local/maplibre-gl/maplibre-gl-csp-worker.js?v=${buildVersion}`,
      );
      // The night shade and glare are decoration. A module that fails to load
      // (a transient or partially cached deployment) must not reject the runtime
      // promise: MapLibre itself is loaded and the map has to open without it.
      try {
        const atmosphere = await import(`/kubus_globe_atmosphere.mjs?v=${buildVersion}`);
        atmosphere.installGlobeAtmosphere(globalThis.maplibregl);
      } catch (error) {
        globalThis.kubusGlobeAtmosphereError = String(error && error.message || error);
      }
      return loadScript(
        "kubus-webgl-context-handler",
        `/webgl_context_handler.js?v=${buildVersion}`,
      );
    });
    ready.catch(() => {});
    globalThis.kubusMapLibreRuntimeReady = ready;
    return ready;
  };
  globalThis.kubusMapLibreRuntimeLoad();
})();
