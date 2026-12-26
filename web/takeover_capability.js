// Pre-paint capability handshake for the public entity takeover (ES5, parser-blocking, same origin).
// Loaded from <head>, it reserves the fixed band's page space before first paint. Fresh visits keep
// the band itself hidden; a prior app session or installed app gets the loading state immediately.
(function () {
  var root = document.documentElement;

  // Flutter's engine reads navigator.language before app initialization. Keep
  // this parser-blocking handshake ahead of the engine on both the normal app
  // shell and the server-rendered takeover shell.
  try {
    var nav = window.navigator;
    if (nav) {
      function normalizeLanguage(value) {
        if (value == null) return null;
        var normalized = String(value).trim();
        if (!normalized) return null;
        var lower = normalized.toLowerCase();
        if (lower === "undefined" || lower === "null") return null;
        try {
          if (typeof Intl === "undefined" || typeof Intl.Locale !== "function") {
            return null;
          }
          new Intl.Locale(normalized);
        } catch (_) {
          return null;
        }
        return normalized;
      }

      var rawLanguages = [];
      try {
        if (Array.isArray(nav.languages)) rawLanguages = nav.languages.slice();
      } catch (_) {}
      if (!rawLanguages.length) rawLanguages = [nav.language];

      var sanitized = rawLanguages
        .map(normalizeLanguage)
        .filter(function (value) { return !!value; });
      if (!sanitized.length) sanitized = ["en-US", "en"];

      var primary = sanitized[0];
      try {
        Object.defineProperty(nav, "language", {
          configurable: true,
          get: function () { return primary; },
        });
      } catch (_) {}
      try {
        Object.defineProperty(nav, "languages", {
          configurable: true,
          get: function () { return sanitized.slice(); },
        });
      } catch (_) {}

      var htmlLanguage = normalizeLanguage(root.lang);
      if (!htmlLanguage) {
        root.lang = (primary.split("-")[0] || "en").toLowerCase();
      }
    }
  } catch (_) {}

  // Safety: locale sanitization is complete before page-specific startup state is applied.
  var autoStart = false;
  try {
    autoStart = window.sessionStorage.getItem("kubus-app-started") === "1";
  } catch (_) {}
  try {
    if (window.matchMedia && window.matchMedia("(display-mode: standalone)").matches) autoStart = true;
  } catch (_) {}

  root.classList.add("kubus-takeover-capable");
  // This runs in the head: the status line further down does not exist yet. The page's own style shows the
  // pending line to every capable browser; at rest there is nothing to announce, so it stays hidden until a tap
  // reveals it. The page keeps the line's space, so revealing it moves nothing.
  if (autoStart) {
    root.classList.add("kubus-takeover-auto-start");
  } else {
    var rest = document.createElement("style");
    rest.textContent = "#flutter-takeover-status[hidden][data-state=pending]{display:none!important}";
    document.head.appendChild(rest);
  }

  // Only an already-running app session gets an automatic-start fallback. A search visit has no
  // safety timer that could reveal copy while its server page is being read.
  if (autoStart) {
    setTimeout(function () {
      if (globalThis.kubusPublicTakeover !== undefined) return;
      var current = document.getElementById("flutter-takeover-status");
      if (!current || (current.getAttribute("data-state") !== "pending" && current.getAttribute("data-state") !== "loading")) return;
      current.setAttribute("data-state", "failed");
      current.removeAttribute("hidden");
      current.style.display = "";
      var actions = current.querySelector("[data-kubus-takeover-actions]");
      if (actions) actions.style.display = "";
      var message = current.querySelector("[data-kubus-takeover-message]");
      var failure = current.getAttribute("data-failure-text");
      if (message && failure) message.textContent = failure;
    }, 12000);
  }

  // Retry must work even when the main takeover script never ran (blocked, failed or not yet executed).
  // Once that script is present it owns the button, so this handler steps aside. One reload per activation.
  document.addEventListener("click", function (event) {
    if (globalThis.kubusPublicTakeover !== undefined) return;
    var node = event.target;
    while (node && !(node.getAttribute && node.getAttribute("data-kubus-takeover-refresh") != null)) {
      node = node.parentNode;
    }
    if (!node || node.disabled) return;
    node.disabled = true;
    // A cancelled reload, or a page restored from the back-forward cache, must not leave Retry dead.
    var enable = function () { node.disabled = false; };
    globalThis.addEventListener("pageshow", enable, { once: true });
    setTimeout(enable, 4000);
    globalThis.location.reload();
  });
})();
