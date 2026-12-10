const MEMBERS = new Set(['kubus', 'art', 'node', 'app']);
const MEMBER_HOSTS = new Map([
  ['kubus.site', 'kubus'],
  ['www.kubus.site', 'kubus'],
  ['art.kubus.site', 'art'],
  ['node.kubus.site', 'node'],
  ['app.kubus.site', 'app'],
]);
const FALLBACK_COLOURS = new Map([
  ['kubus', '#12897b'], ['art', '#ed1c24'], ['node', '#0a579a'], ['app', '#92278f'],
]);
const DESTINATIONS = 'a[href], [data-k-family-member]';
const PALETTE_PROPERTIES = Array.from(MEMBERS).flatMap((id) => [
  `--k-family-cursor-arrow-${id}`, `--k-family-cursor-cube-${id}`,
]);

/** Native cursor art remains available with reduced motion; only capability and forced colours gate it. */
export function cursorAllowed({ fine = false, hover = false, forcedColors = false } = {}) {
  return fine && hover && !forcedColors;
}

function matches(win, query) {
  return win.matchMedia?.(query).matches ?? false;
}

function validMember(value) {
  return MEMBERS.has(value) ? value : null;
}

/** Current member detection works before application startup data attributes are assigned. */
export function currentFamilyMember(doc = globalThis.document) {
  const declared = validMember(doc?.documentElement?.dataset?.kMember);
  if (declared) return declared;
  try {
    return MEMBER_HOSTS.get(new URL(doc?.location?.href || globalThis.location?.href).hostname.toLowerCase()) || 'art';
  } catch {
    return 'art';
  }
}

/** Resolve a link or any nested SVG/text target to its family destination. */
export function familyDestination(target, doc = globalThis.document, currentMember = currentFamilyMember(doc)) {
  const member = validMember(currentMember) || 'art';
  const control = target?.closest?.('a[href], [data-k-family-member]');
  if (!control) return member;
  const explicit = validMember(control.getAttribute('data-k-family-member'));
  if (explicit) return explicit;
  const href = control.getAttribute('href');
  if (!href) return member;
  try {
    const url = new URL(href, doc?.baseURI || 'https://art.kubus.site/');
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return member;
    return MEMBER_HOSTS.get(url.hostname.toLowerCase()) || member;
  } catch {
    return member;
  }
}

function darken(hex) {
  if (!/^#[\da-f]{6}$/i.test(hex)) return hex;
  return `#${[1, 3, 5].map((index) => Math.round(parseInt(hex.slice(index, index + 2), 16) * 0.72).toString(16).padStart(2, '0')).join('')}`;
}

function cursorUrl(kind, colour) {
  const svg = kind === 'arrow'
    ? `<svg xmlns="http://www.w3.org/2000/svg" width="15" height="20" viewBox="0 0 15 20"><path d="M1 1l13 7.5v10L1 11Z" fill="${colour}" stroke="#1b242c" stroke-linejoin="round"/></svg>`
    : `<svg xmlns="http://www.w3.org/2000/svg" width="19" height="21" viewBox="0 0 19 21" stroke="#1b242c" stroke-linejoin="round"><path d="M1 6l8.5-5L18 6l-8.5 5Z" fill="${colour}"/><path d="M1 6l8.5 5v9L1 15Z" fill="${darken(colour)}"/><path d="M18 6l-8.5 5v9l8.5-5Z" fill="${colour}"/></svg>`;
  const hotspot = kind === 'arrow' ? '1 1' : '1 6';
  const fallback = kind === 'arrow' ? 'auto' : 'pointer';
  return `url("data:image/svg+xml,${encodeURIComponent(svg)}") ${hotspot}, ${fallback}`;
}

/** Installs a native, host-aware cursor system without a pointer overlay or global listeners. */
export function installFamilyCursor({ doc = globalThis.document, win = globalThis.window, member } = {}) {
  if (!doc || !win || !cursorAllowed({
    fine: matches(win, '(pointer: fine)'),
    hover: matches(win, '(hover: hover)'),
    forcedColors: matches(win, '(forced-colors: active)'),
  })) return { enabled: false, destroy() {} };

  const root = doc.documentElement;
  const currentMember = validMember(member) || currentFamilyMember(doc);
  const previousPalette = PALETTE_PROPERTIES.map((property) => root.style.getPropertyValue(property));
  const previousDefaultArrow = root.style.getPropertyValue('--k-family-cursor-arrow');
  const previousDefaultCube = root.style.getPropertyValue('--k-family-cursor-cube');
  const colourFor = (id) => {
    const colour = win.getComputedStyle(root).getPropertyValue(`--k-member-${id}`).trim();
    return /^#[\da-f]{6}$/i.test(colour) ? colour : FALLBACK_COLOURS.get(id);
  };
  const refreshPalette = () => {
    const palette = {};
    for (const id of MEMBERS) {
      const colour = colourFor(id);
      const arrow = cursorUrl('arrow', colour);
      const cube = cursorUrl('cube', colour);
      root.style.setProperty(`--k-family-cursor-arrow-${id}`, arrow);
      root.style.setProperty(`--k-family-cursor-cube-${id}`, cube);
      palette[id] = { arrow, cube };
    }
    root.style.setProperty('--k-family-cursor-arrow', palette[currentMember].arrow);
    root.style.setProperty('--k-family-cursor-cube', palette[currentMember].cube);
  };
  const decorate = (element) => {
    const id = familyDestination(element, doc, currentMember);
    if (id === currentMember) element.removeAttribute('data-k-family-destination');
    else element.setAttribute('data-k-family-destination', id);
  };
  const scan = (node = doc) => {
    if (node.nodeType === 1 && node.matches?.(DESTINATIONS)) decorate(node);
    node.querySelectorAll?.(DESTINATIONS).forEach(decorate);
  };
  refreshPalette();
  scan();

  const darkScheme = win.matchMedia('(prefers-color-scheme: dark)');
  const onSystemThemeChange = () => refreshPalette();
  let removeSystemThemeListener = () => {};
  if (typeof darkScheme.addEventListener === 'function') {
    darkScheme.addEventListener('change', onSystemThemeChange);
    removeSystemThemeListener = () => darkScheme.removeEventListener?.('change', onSystemThemeChange);
  } else if (typeof darkScheme.addListener === 'function') {
    darkScheme.addListener(onSystemThemeChange);
    removeSystemThemeListener = () => darkScheme.removeListener?.(onSystemThemeChange);
  }

  const observer = typeof win.MutationObserver === 'function' ? new win.MutationObserver((mutations) => {
    for (const mutation of mutations) {
      if (mutation.target === root && ['class', 'data-theme'].includes(mutation.attributeName)) refreshPalette();
      else if (mutation.type === 'childList') mutation.addedNodes.forEach(scan);
      else if (mutation.attributeName === 'href' || mutation.attributeName === 'data-k-family-member') {
        const element = mutation.target.matches?.(DESTINATIONS)
          ? mutation.target
          : mutation.target.closest?.(DESTINATIONS);
        if (element) decorate(element);
      }
    }
  }) : null;
  observer?.observe(root, { subtree: true, childList: true, attributes: true, attributeFilter: ['class', 'data-theme', 'href', 'data-k-family-member'] });

  return {
    enabled: true,
    destroy() {
      observer?.disconnect();
      removeSystemThemeListener();
      doc.querySelectorAll('[data-k-family-destination]').forEach((element) => element.removeAttribute('data-k-family-destination'));
      PALETTE_PROPERTIES.forEach((property, index) => {
        if (previousPalette[index]) root.style.setProperty(property, previousPalette[index]);
        else root.style.removeProperty(property);
      });
      if (previousDefaultArrow) root.style.setProperty('--k-family-cursor-arrow', previousDefaultArrow);
      else root.style.removeProperty('--k-family-cursor-arrow');
      if (previousDefaultCube) root.style.setProperty('--k-family-cursor-cube', previousDefaultCube);
      else root.style.removeProperty('--k-family-cursor-cube');
    },
  };
}


if (typeof document !== 'undefined' && typeof window !== 'undefined') installFamilyCursor();
