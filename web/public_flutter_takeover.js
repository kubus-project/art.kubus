(function () {
  "use strict";

  const host = document.getElementById("flutter-host");
  const publicDocument = document.getElementById("public-document");
  if (!host || !publicDocument) {
    return;
  }

  const root = document.documentElement;
  // Set by web/takeover_capability.js before first paint. Only an app session that already ran, or
  // an installed app, gets an automatic loading band; an ordinary search visit stays on its page.
  const capable = root.classList.contains("kubus-takeover-capable");
  const autoStart = root.classList.contains("kubus-takeover-auto-start");
  // A backend that predates the loading-section design renders the host without data-locale.
  // The canonical path carries the same fact, by the same rule the app uses to send `locale`
  // (/sl/... is Slovenian, /en/... English), so the exact-entity check still works and the copy is localized.
  const hostPath = host.dataset.entityPath || "";
  const pathLocale = hostPath.startsWith("/sl/") ? "sl" : hostPath.startsWith("/en/") ? "en" : "";
  const expected = Object.freeze({
    type: host.dataset.entityType || "",
    id: host.dataset.entityId || "",
    path: hostPath,
    locale: host.dataset.locale || pathLocale,
  });

  // Copy is chosen by comparing the locale, never looked up by a dataset value,
  // so an unexpected locale cannot select an inherited property.
  // The wordmark is bold italic wherever it is visible text (contract 1.10), so the app link is built from two parts.
  const copy =
    expected.locale === "sl"
      ? Object.freeze({
          pending: "Pripravljamo celotno interaktivno izkušnjo.",
          failure: "Nekaj je šlo narobe",
          retry: "Poskusi znova",
          opening: "Odpiram art.kubus…",
          appLead: "Odpri v art.",
          appName: "kubusu",
        })
      : Object.freeze({
          pending: "Preparing the full interactive experience.",
          failure: "Something went wrong",
          retry: "Retry",
          opening: "Opening art.kubus…",
          appLead: "Open in art.",
          appName: "kubus",
        });
  const fallbackAppHref = expected.locale === "sl" ? "/map?lang=sl" : "/map?lang=en";
  // Ruling 55: the entity's own app address, /app with the canonical path in front (the path already carries the locale's
  // segment). A host without a localized canonical path keeps the locale map as its address.
  const entityAppHref = /^\/(?:en|sl)\//.test(expected.path) ? "/app" + expected.path.replace(/\/+$/, "") : fallbackAppHref;
  // Ruling 54: a second plain click inside this window does nothing; after it the click follows the link.
  const WISH_WINDOW_MS = 8000;
  // Far beyond the slowest measured start (about 56 s at 4x CPU on slow 4G).
  const OFFER_RETRY_MS = 150000;

  let transitionCleanup = null;
  let slowTimer = null;
  let offerTimer = null;
  let retryTimer = null;
  let entityIsReady = false;
  let failureShown = false;
  let bootstrapElement = null;
  // The visitor's wish to enter the app while it loads (rulings 54 and 60): the control, the nodes it had before the
  // label changed, the open window of the second click, and the start hook of the engine.
  let wish = null;
  let wishWindowOpen = false;
  let wishTimer = null;
  let startNow = null;
  let startNowOwed = false;
  let startRequested = autoStart;
  let retryOffered = false;
  let startupUnavailable = false;
  let openingPanelShown = false;

  const mark = (name) => {
    if (globalThis.performance && typeof globalThis.performance.mark === "function") {
      globalThis.performance.mark(name);
    }
  };

  // The app link from the markup is used only when it is a same-origin path that starts
  // with a single "/", and it is not the entity's own address. Otherwise the locale's map.
  const safeAppHref = (raw) => {
    if (typeof raw !== "string" || raw.length === 0 || raw.length > 2048) return null;
    if (raw.charAt(0) !== "/" || raw.charAt(1) === "/" || raw.charAt(1) === "\\") return null;
    if (/[\u0000-\u001F\u007F\\]/.test(raw)) return null;
    let target;
    try {
      target = new URL(raw, globalThis.location.href);
    } catch (_) {
      return null;
    }
    if (target.origin !== globalThis.location.origin) return null;
    const ownPath = expected.path.replace(/\/+$/, "");
    if (ownPath && target.pathname.replace(/\/+$/, "") === ownPath) return null;
    return raw;
  };

  // Creates the section when the page has none (PHP gateway path, older markup), or completes an
  // existing one. Query before create, so the section is never duplicated.
  const createStatusElement = () => {
    const el = document.createElement("div");
    el.setAttribute("id", "flutter-takeover-status");
    el.setAttribute("data-kubus-takeover-status", "");
    el.setAttribute("data-state", "pending");
    el.setAttribute("data-locale", expected.locale);
    // The attributes in the backend's order (ruling 64), and the entity address (ruling 55).
    el.setAttribute("data-loading-text", copy.pending);
    el.setAttribute("data-failure-text", copy.failure);
    el.setAttribute("data-refresh-label", copy.retry);
    el.setAttribute("data-opening-text", copy.opening);
    el.setAttribute("data-app-href", safeAppHref(entityAppHref) || fallbackAppHref);
    el.setAttribute("hidden", "");
    return el;
  };

  // Placement matches the backend and the PHP gateway: after the first header of the public
  // document, otherwise as its first child.
  const insertStatus = (el) => {
    const header = publicDocument.querySelector("header");
    if (header && header.parentNode) {
      header.parentNode.insertBefore(el, header.nextSibling);
    } else {
      publicDocument.insertBefore(el, publicDocument.firstChild);
    }
  };

  // Message first, then one actions group holding Retry and Open in art.kubus. The group is shown only when the
  // section fails (setStatus). A Retry button from an older backend is moved into the group and keeps its label.
  const buildAppLabel = (app) => {
    app.textContent = copy.appLead;
    const strong = document.createElement("strong");
    const em = document.createElement("em");
    em.textContent = copy.appName;
    strong.appendChild(em);
    app.appendChild(strong);
  };

  // The child of el with this class. Read from the children, which the test DOM supports without class selectors.
  const childWithClass = (el, name) => {
    for (const child of el.children) {
      if (child.getAttribute("class") === name) return child;
    }
    return null;
  };

  const completeStatusParts = (el) => {
    // The message sits in the head, the trace follows the head, and the actions come last: the backend's layout
    // (renderTakeoverStatus). The globe is the server's own constant and is not copied into the script.
    let head = childWithClass(el, "takeover-head");
    if (!head) {
      head = document.createElement("span");
      head.setAttribute("class", "takeover-head");
      el.insertBefore(head, el.firstChild);
    }
    let message = el.querySelector("[data-kubus-takeover-message]");
    if (!message) {
      message = document.createElement("span");
      message.setAttribute("data-kubus-takeover-message", "");
      message.setAttribute("role", "status");
      message.setAttribute("aria-live", "polite");
      message.setAttribute("aria-atomic", "true");
    }
    if (message.parentNode !== head) head.appendChild(message);
    if (!childWithClass(el, "takeover-trace")) {
      const trace = document.createElement("span");
      trace.setAttribute("class", "takeover-trace");
      trace.setAttribute("aria-hidden", "true");
      el.insertBefore(trace, head.nextSibling);
    }

    let actions = el.querySelector("[data-kubus-takeover-actions]");
    if (!actions) {
      actions = document.createElement("span");
      actions.setAttribute("class", "takeover-actions");
      actions.setAttribute("data-kubus-takeover-actions", "");
      el.appendChild(actions);
    }

    let retry = el.querySelector("[data-kubus-takeover-refresh]");
    if (!retry) {
      retry = document.createElement("button");
      retry.setAttribute("data-kubus-takeover-refresh", "");
    }
    if (!retry.getAttribute("type")) retry.setAttribute("type", "button");
    if (retry.parentNode !== actions) actions.appendChild(retry);
    retry.textContent = el.dataset.refreshLabel || copy.retry;
    retry.removeAttribute("hidden");

    let app = el.querySelector("[data-kubus-takeover-app]");
    if (!app) {
      app = document.createElement("a");
      app.setAttribute("data-kubus-takeover-app", "");
      buildAppLabel(app);
    }
    if (app.parentNode !== actions) actions.appendChild(app);
    app.setAttribute("href", safeAppHref(el.dataset.appHref) || fallbackAppHref);
    // Ruling 55: the panel link carries rel="nofollow" wherever the script completes it.
    if (app.getAttribute("rel") === null) app.setAttribute("rel", "nofollow");
    app.removeAttribute("hidden");
  };

  const ensureStatus = () => {
    let el = document.querySelector("[data-kubus-takeover-status]");
    if (!el) {
      el = createStatusElement();
      insertStatus(el);
    }
    completeStatusParts(el);
    statusEl = el;
    return el;
  };

  // A new server page may omit the section. Keep old server markup untouched until there is something to say.
  let statusEl = document.querySelector("[data-kubus-takeover-status]");
  const statusValue = (name, fallback) => statusEl?.dataset[name] || fallback;
  const loadingText = statusValue("loadingText", copy.pending);
  const failureText = statusValue("failureText", copy.failure);
  // Markup from before 0.8.8.2 has no opening text: the built-in copy of the document language is used (ruling 60).
  const openingText = statusEl?.dataset.openingText || copy.opening;
  let boundRetryButton = null;

  const part = (selector) => (statusEl ? statusEl.querySelector(selector) : null);

  const bindRetry = () => {
    const button = part("[data-kubus-takeover-refresh]");
    if (!button || button === boundRetryButton) return;
    boundRetryButton = button;
    button.addEventListener("click", onRetry);
  };

  // Retry and the app link appear only in the failed state: the pending panel carries no link (contract 7.2).
  const setActionsShown = (shown) => {
    const actions = statusEl ? statusEl.querySelector("[data-kubus-takeover-actions]") : null;
    if (actions) actions.style.display = shown ? "" : "none";
  };

  // Ruling 59: the wordmark "kubus" (or the Slovene "kubusu" form) is bold italic wherever it is visible text, as the
  // script's fallback copy does. The label and the message are built from text and element nodes, never from markup.
  const appendWordmarkText = (parent, text) => {
    const nodes = [];
    const match = /kubusu?/.exec(text);
    if (match === null) {
      nodes.push(document.createTextNode(text));
      parent.replaceChildren(...nodes);
      return;
    }
    if (match.index > 0) nodes.push(document.createTextNode(text.slice(0, match.index)));
    const strong = document.createElement("strong");
    const em = document.createElement("em");
    em.textContent = match[0];
    strong.appendChild(em);
    nodes.push(strong);
    const rest = match.index + match[0].length;
    if (rest < text.length) nodes.push(document.createTextNode(text.slice(rest)));
    parent.replaceChildren(...nodes);
  };
  const linkContainsOnlyText = (link) => {
    const graphicTags = new Set(["img", "svg", "canvas", "video", "audio", "picture", "iframe", "object", "embed", "map"]);
    const isTextNode = (node) => {
      if (node.nodeType === 3 || node.localName === "#text") return true;
      const name = node.localName || "";
      const className = node.getAttribute?.("class") || "";
      if (
        graphicTags.has(name) ||
        node.getAttribute?.("role") === "img" ||
        node.getAttribute?.("aria-hidden") === "true" ||
        /(?:^|[-_ ])(?:icon|map|marker|pin)(?:$|[-_ ])/i.test(className)
      ) return false;
      const children = [...(node.childNodes || [])];
      if (children.length === 0) return String(node.textContent || "").trim().length > 0;
      return children.every(isTextNode);
    };
    const children = [...(link.childNodes || [])];
    return children.length > 0 && children.every(isTextNode);
  };
  const setPlainText = (node, value) => {
    while (node.firstChild) node.removeChild(node.firstChild);
    node.textContent = value;
  };
  // The text the live message shows. It is written only when it changes, so a screen reader announces each sentence once:
  // the slow state at 8 s does not repeat the opening text a wish already put there. The opening text of a recorded wish
  // carries the wordmark in bold italic, as the label does.
  let messageText = part("[data-kubus-takeover-message]")?.textContent || null;
  const writeMessage = (text, message) => {
    if (messageText === message) return;
    messageText = message;
    if (wish !== null && message === openingText) {
      appendWordmarkText(text, message);
    } else {
      setPlainText(text, message);
    }
  };

  // A section that becomes visible without the capability handshake starts with an empty message, and the text
  // is written in the next task. Assistive technology announces a live region reliably that way, not from the
  // hidden-to-shown switch. A capable page already painted the section, so its text is written at once.
  const setStatus = (state, message, visible) => {
    if (!visible) return;
    ensureStatus();
    if (!statusEl) return;
    statusEl.dataset.state = state;
    statusEl.hidden = false;
    statusEl.style.display = "";
    setActionsShown(state === "failed");
    const text = part("[data-kubus-takeover-message]");
    if (text) writeMessage(text, message);
    bindRetry();
  };

  // On handoff the section keeps its box, text included, and only loses visibility, so the content does not shift
  // during the fade. It is removed from the document when the transition completes.
  const hideStatus = (state) => {
    if (!statusEl) return;
    statusEl.dataset.state = state;
    statusEl.style.visibility = "hidden";
    statusEl.setAttribute("aria-hidden", "true");
  };

  // A hidden tab has nothing to animate for: the section's CSS animations pause (one event, no timers).
  const syncPaused = () => {
    if (!statusEl) return;
    if (document.hidden) statusEl.setAttribute("data-paused", "");
    else statusEl.removeAttribute("data-paused");
  };
  document.addEventListener("visibilitychange", syncPaused);
  // A page opened in a background tab starts paused.
  syncPaused();

  const STATUS_REMOVE_DELAY_MS = 80;
  const removeStatusElement = () => {
    if (!statusEl) return;
    statusEl.remove();
    statusEl = null;
  };

  const clearSlowTimer = () => {
    if (slowTimer !== null) {
      globalThis.clearTimeout(slowTimer);
      slowTimer = null;
    }
  };

  const clearTimers = () => {
    clearSlowTimer();
    if (offerTimer !== null) {
      globalThis.clearTimeout(offerTimer);
      offerTimer = null;
    }
  };

  const armSlowTimer = () => {
    clearSlowTimer();
    if (!openingPanelShown) return;
    slowTimer = globalThis.setTimeout(() => {
      slowTimer = null;
      if (!failureShown && !entityIsReady && startRequested) {
        setStatus("slow", wish !== null ? openingText : loadingText, true);
      }
    }, 8000);
  };

  const bootstrapPath = (url) => {
    try {
      return new URL(url, globalThis.location.href).pathname;
    } catch (_) {
      return null;
    }
  };

  const releaseBootstrapListeners = () => {
    globalThis.removeEventListener("error", onBootstrapResourceError, true);
    bootstrapElement?.removeEventListener("error", onBootstrapResourceError);
    bootstrapElement = null;
  };

  const setInactive = () => {
    root.classList.remove("kubus-takeover-active", "kubus-takeover-complete");
    // Keep Flutter laid out and painting without letting it show through the SSR page.
    host.style.opacity = "0";
    host.setAttribute("aria-hidden", "true");
    host.inert = true;
    publicDocument.removeAttribute("aria-hidden");
    publicDocument.inert = false;
  };

  // The wish ends with its window: the timer is cleared and the second-click window closes.
  const endWish = () => {
    if (wishTimer !== null) {
      globalThis.clearTimeout(wishTimer);
      wishTimer = null;
    }
    wishWindowOpen = false;
    wish = null;
  };

  // A failure drops the wish (ruling 54): the control gets its own nodes back, and the state goes.
  const dropWish = () => {
    const current = wish;
    endWish();
    if (current === null) return;
    current.control.removeAttribute("data-state");
    current.control.removeAttribute("aria-busy");
    if (current.textOnly) {
      while (current.control.firstChild) current.control.removeChild(current.control.firstChild);
      current.savedNodes.forEach((node) => current.control.appendChild(node));
    }
  };

  const failTakeover = () => {
    if (failureShown || entityIsReady) return;
    clearTimers();
    releaseBootstrapListeners();
    if (transitionCleanup !== null) {
      globalThis.clearTimeout(transitionCleanup);
      transitionCleanup = null;
    }
    if (!startRequested && !autoStart) {
      startupUnavailable = true;
      mark("flutter_takeover_failed");
      return;
    }
    failureShown = true;
    dropWish();
    setInactive();
    setStatus("failed", failureText, true);
    mark("flutter_takeover_failed");
  };

  // A start that only hangs raises no error, so the section offers Retry while keeping the page readable and late takeover available.
  const armOfferTimer = () => {
    offerTimer = globalThis.setTimeout(() => {
      offerTimer = null;
      clearSlowTimer();
      if (wishTimer !== null) {
        globalThis.clearTimeout(wishTimer);
        wishTimer = null;
      }
      wishWindowOpen = false;
      retryOffered = true;
      setStatus("failed", wish !== null ? openingText : loadingText, true);
    }, OFFER_RETRY_MS);
  };

  // Both the window capture listener and an element listener funnel into failTakeover, which is idempotent.
  function onBootstrapResourceError(event) {
    const target = event.target;
    if (!(target instanceof HTMLScriptElement)) return;
    const path = bootstrapPath(target.src);
    if (!path || !/(?:flutter_bootstrap|main\.dart|canvaskit|skwasm).*\.js$/.test(path)) return;
    failTakeover();
  }

  const bootstrapResourceEntry = () => {
    const entries = globalThis.performance?.getEntriesByType?.("resource") || [];
    let latest = null;
    for (const entry of entries) {
      const path = bootstrapPath(entry.name);
      if (path && /flutter_bootstrap\.js$/.test(path)) latest = entry;
    }
    return latest;
  };

  // Firefox fires a deferred script's error event at fetch failure, which can be before this script runs
  // (the SSR page loads takeover and bootstrap with defer), so that event is never seen by a listener.
  // The failed request remains in Resource Timing: responseStatus 0 for a network failure, the HTTP
  // status for an error response. A successful or still-pending request never matches.
  const bootstrapRequestAlreadyFailed = () => {
    const latest = bootstrapResourceEntry();
    return latest !== null && (latest.responseStatus === 0 || latest.responseStatus >= 400);
  };

  const verifyBootstrapRequest = () => {
    if (bootstrapRequestAlreadyFailed()) failTakeover();
  };

  // At DOMContentLoaded, a page with no bootstrap script and no completed bootstrap request cannot start Flutter.
  const verifyScriptPresent = () => {
    if (!document.querySelector('script[src*="flutter_bootstrap.js"]') && bootstrapResourceEntry() === null) {
      failTakeover();
    }
  };

  const finishTransition = () => {
    if (!root.classList.contains("kubus-takeover-active")) {
      return;
    }
    if (transitionCleanup !== null) {
      globalThis.clearTimeout(transitionCleanup);
      transitionCleanup = null;
    }
    root.classList.add("kubus-takeover-complete");
    // The document is hidden from this frame on. Removing the section in the same frame still counts as a layout
    // shift of the content in Chromium (visible with reduced motion, where there is no fade), so it goes a few frames later.
    globalThis.setTimeout(removeStatusElement, STATUS_REMOVE_DELAY_MS);
    mark("flutter_takeover_completed");
    globalThis.dispatchEvent(new CustomEvent("kubus:flutter-takeover-completed"));
  };

  const parseDetail = (detail) => {
    if (typeof detail === "string") {
      try {
        return JSON.parse(detail);
      } catch (_) {
        return null;
      }
    }
    return detail && typeof detail === "object" ? detail : null;
  };

  // The address bar may carry one trailing slash. Any additional slash is a different, malformed path.
  const atEntityPath = () => typeof expected.path === "string" && !expected.path.endsWith("/") && (
    globalThis.location.pathname === expected.path || globalThis.location.pathname === `${expected.path}/`
  );

  // Compares against the host's own data, never against the status element, which is removed on handoff.
  const isExpectedEntity = (detail) => {
    const value = parseDetail(detail);
    return Boolean(
      expected.locale &&
        value &&
        value.type === expected.type &&
        value.id === expected.id &&
        value.path === expected.path &&
        value.locale === expected.locale &&
        atEntityPath(),
    );
  };

  const activate = () => {
    if (root.classList.contains("kubus-takeover-active")) {
      return;
    }
    host.style.opacity = "";
    host.removeAttribute("aria-hidden");
    host.inert = false;
    publicDocument.setAttribute("aria-hidden", "true");
    publicDocument.inert = true;
    root.classList.add("kubus-takeover-active");

    const reducedMotion = globalThis.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (reducedMotion) {
      finishTransition();
      return;
    }

    const onTransitionEnd = (event) => {
      if (event.target !== host || event.propertyName !== "opacity") {
        return;
      }
      host.removeEventListener("transitionend", onTransitionEnd);
      finishTransition();
    };
    host.addEventListener("transitionend", onTransitionEnd);
    transitionCleanup = globalThis.setTimeout(() => {
      host.removeEventListener("transitionend", onTransitionEnd);
      finishTransition();
    }, 260);
  };

  // The app can take over once it paints the exact entity, a definitive not-found
  // screen, or the sign-in page that interrupted startup.
  // Ruling 62: after a wish, focus goes to the app host when the host takes it. The script adds no tabindex and
  // changes no host attribute; where nothing in the host takes focus, focus stays where the hand-over leaves it.
  const moveFocusToHost = () => {
    try {
      const target = host.querySelector("[tabindex]") || host;
      target.focus({ preventScroll: true });
    } catch (_) {
      // Focus is left where it is.
    }
  };

  const settleTakeover = (state, markName) => {
    entityIsReady = true;
    clearTimers();
    releaseBootstrapListeners();
    const hadWish = wish !== null;
    endWish();
    hideStatus(state);
    mark(markName);
    activate();
    if (hadWish) moveFocusToHost();
  };

  globalThis.addEventListener("kubus:public-entity-ready", (event) => {
    if (startRequested && !failureShown && !entityIsReady && isExpectedEntity(event.detail)) {
      settleTakeover("ready", "public_entity_ready");
    }
  });
  // The entity does not exist (API 404). The app shows its own not-found screen at
  // this URL, so the overlay goes away without the failed state or a Retry.
  globalThis.addEventListener("kubus:public-entity-resolved", (event) => {
    if (startRequested && !failureShown && !entityIsReady && isExpectedEntity(event.detail)) {
      settleTakeover("resolved", "public_entity_resolved");
    }
  });
  globalThis.addEventListener("kubus:public-sign-in-ready", () => {
    // Flutter's browser URL update and the sign-in screen's first frame may
    // arrive in either order. The event is emitted only by the active sign-in route.
    if (startRequested && !entityIsReady && (atEntityPath() || globalThis.location.pathname === "/sign-in")) {
      settleTakeover("sign-in", "public_sign_in_ready");
    }
  });
  globalThis.addEventListener("kubus:public-entity-route-parsed", (event) => {
    if (startRequested && isExpectedEntity(event.detail)) {
      mark("public_entity_route_parsed");
    }
  });
  // Flutter reports an entity it could not load for lack of an answer (rate limit,
  // outage). It is the same failure as a bootstrap error: failTakeover is idempotent,
  // and does nothing once the exact entity is ready.
  globalThis.addEventListener("kubus:public-entity-failed", (event) => {
    if (startRequested && isExpectedEntity(event.detail)) {
      failTakeover();
    }
  });

  // Retry re-enables after a timeout, and on pageshow. A reload that is cancelled, or a page restored
  // from the back-forward cache, must not leave the button disabled.
  const RETRY_RESET_MS = 4000;
  const enableRetry = () => {
    if (retryTimer !== null) {
      globalThis.clearTimeout(retryTimer);
      retryTimer = null;
    }
    const button = part("[data-kubus-takeover-refresh]");
    if (button) button.disabled = false;
  };
  // One reload per activation: the button disables itself until the reset or a pageshow.
  const onRetry = () => {
    const button = part("[data-kubus-takeover-refresh]");
    if (!button || button.disabled) return;
    button.disabled = true;
    retryTimer = globalThis.setTimeout(() => {
      retryTimer = null;
      enableRetry();
    }, RETRY_RESET_MS);
    globalThis.location.reload();
  };
  globalThis.addEventListener("pageshow", enableRetry);

  // Ruling 60: the engine start registers here. A wish calls it once; a wish that comes first is owed to the hook
  // and called when it registers. The start itself is idempotent on the bootstrap side.
  const requestStart = () => {
    if (typeof startNow === "function") startNow();
    else startNowOwed = true;
  };
  const registerStartNow = (fn) => {
    if (typeof fn !== "function") return;
    startNow = fn;
    if (startNowOwed) {
      startNowOwed = false;
      fn();
    }
  };

  const recordWish = (control) => {
    const textOnly = linkContainsOnlyText(control);
    const savedNodes = textOnly ? [...control.childNodes] : [];
    if (textOnly) {
      appendWordmarkText(control, openingText);
    }
    wish = { control, savedNodes, textOnly };
    control.setAttribute("data-state", "opening");
    if (!textOnly) control.setAttribute("aria-busy", "true");
    startRequested = true;
    openingPanelShown = capable;
    const message = part("[data-kubus-takeover-message]");
    if (message && capable) writeMessage(message, openingText);
    setInactive();
    setStatus("opening", openingText, openingPanelShown);
    armSlowTimer();
    if (offerTimer === null) armOfferTimer();
    wishWindowOpen = true;
    wishTimer = globalThis.setTimeout(() => {
      wishTimer = null;
      wishWindowOpen = false;
    }, WISH_WINDOW_MS);
    document.dispatchEvent(new CustomEvent("kubus:public-entry-requested"));
    requestStart();
  };

  // Ruling 52 and 63: one delegated click listener on the document. The control is an app link: the header link
  // (data-kubus-open, or a.kubus-open on a page with the status section) or the panel's app link.
  const controlFor = (target) => {
    const link = target && typeof target.closest === "function" ? target.closest("a") : null;
    if (!link) return null;
    if (link.hasAttribute("data-kubus-takeover-app") || link.hasAttribute("data-kubus-open")) return link;
    if (link.classList.contains("kubus-open")) return link;
    if (
      link.hasAttribute("data-kubus-app-link") &&
      String(link.dataset.kubusKind || "").toLowerCase() === String(expected.type).toLowerCase() &&
      link.dataset.kubusId === expected.id
    ) return link;
    return null;
  };

  // Every check returns before preventDefault. The whole handler sits in a try whose catch does nothing, so an error
  // anywhere leaves the browser's own navigation in place.
  const onDocumentClick = (event) => {
    try {
      if (!event || event.defaultPrevented) return;
      if (typeof event.button === "number" && event.button !== 0) return;
      if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      const control = controlFor(event.target);
      if (control === null) return;
      const targetName = control.getAttribute("target");
      if (targetName !== null && targetName !== "" && targetName !== "_self") return;
      if (failureShown || startupUnavailable) return;
      if (entityIsReady) {
        // The hand-over is running: a click during its fade is swallowed. Once the document is complete the page is hidden.
        if (root.classList.contains("kubus-takeover-active") && !root.classList.contains("kubus-takeover-complete")) {
          event.preventDefault();
        }
        return;
      }
      if (wish !== null || retryOffered) {
        // The second click: ignored for 8 seconds after the wish, then it follows the link. Once Retry is offered,
        // the first click follows the link too.
        if (wishWindowOpen) event.preventDefault();
        return;
      }
      recordWish(control);
      event.preventDefault();
    } catch (_) {
      // The browser keeps its own navigation.
    }
  };
  document.addEventListener("click", onDocumentClick);

  // Only an already-running app session gets the old automatic loading panel. Fresh public visitors see
  // the server page until their click records the one existing wish.
  if (autoStart) {
    openingPanelShown = true;
    setInactive();
    setStatus("loading", loadingText, true);
    mark("public_ssr_visible");
    armSlowTimer();
    armOfferTimer();
  }
  globalThis.addEventListener("error", onBootstrapResourceError, true);
  bootstrapElement = document.querySelector('script[src*="flutter_bootstrap.js"]');
  bootstrapElement?.addEventListener("error", onBootstrapResourceError);
  verifyBootstrapRequest();
  if (document.readyState !== "complete") {
    // Deferred scripts run before DOMContentLoaded, when the bootstrap request has settled.
    document.addEventListener("DOMContentLoaded", verifyBootstrapRequest);
    document.addEventListener("DOMContentLoaded", verifyScriptPresent);
  }

  globalThis.kubusPublicTakeover = Object.freeze({
    hostElement: () => host,
    shouldAutoStart: autoStart,
    bootstrapStarted: () => {
      mark("flutter_bootstrap_started");
    },
    engineReady: () => mark("flutter_engine_ready"),
    fail: failTakeover,
    registerStartNow,
  });
})();
