const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const ORIGIN = 'https://app.kubus.site';
const TAKEOVER_JS = path.join(__dirname, '..', 'web', 'public_flutter_takeover.js');
const SEO_PROXY = path.join(__dirname, '..', 'web', 'seo-proxy.php');
const CAPABILITY_JS = path.join(__dirname, '..', 'web', 'takeover_capability.js');

// `loading` is the pending message (contract 7.2). `app` is the visible text of the app link: the wordmark's
// "kubus" is its own element, so the link text is read with labelText().
const COPY = {
  en: {
    loading: 'Preparing the full interactive experience.',
    failure: 'Something went wrong',
    retry: 'Retry',
    app: 'Open in art.kubus',
  },
  sl: {
    loading: 'Pripravljamo celotno interaktivno izkušnjo.',
    failure: 'Nekaj je šlo narobe',
    retry: 'Poskusi znova',
    app: 'Odpri v art.kubusu',
  },
};

// Ruling 59: the opening text, EN and SL. The wordmark is the word "kubus" in bold italic, as in the other copy.
const OPENING = {
  en: 'Opening art.kubus…',
  sl: 'Odpiram art.kubus…',
};
// Ruling 55: the entity's app address, `/app/{locale}/{segment}/{id}`, with the locale's own segment.
const APP_ADDRESS = {
  en: '/app/en/artworks/art-1',
  sl: '/app/sl/umetnine/art-1',
};

const textNode = (value) => {
  const node = new FakeElement('#text');
  node.textContent = value;
  return node;
};

// The header control of a takeover page, as the header renders it: "Open in art." then the bold italic wordmark.
// mode 'new' is ruling 60's markup (data-kubus-open, the entity address); 'old' is the markup from before (a.kubus-open
// alone, the /map?lang link).
function headerControl(locale, mode) {
  // The attributes in the backend's order (renderSiteHeader: class, href, data-kubus-open, rel), so a parity check
  // sees the same markup. 'old' is the markup from before: a.kubus-open alone, with the /map link.
  const link = new FakeElement('a');
  link.setAttribute('class', 'kubus-open');
  link.classList.add('kubus-open');
  link.setAttribute('href', mode === 'old' ? `/map?lang=${locale}` : APP_ADDRESS[locale]);
  if (mode !== 'old') {
    link.setAttribute('data-kubus-open', '');
    link.setAttribute('rel', 'nofollow');
  }
  const copy = COPY[locale].app;
  const wordmark = locale === 'sl' ? 'kubusu' : 'kubus';
  link.appendChild(textNode(copy.slice(0, copy.length - wordmark.length)));
  const strong = element('strong');
  strong.appendChild(element('em', {}, wordmark));
  link.appendChild(strong);
  return link;
}

// The visible text of an element, including the wordmark element inside the app link.
const labelText = (node) => node.nodeType === 3 ? node.textContent : node.children.map(labelText).join('');

// A small DOM: tree, attributes, dataset, events, and the selector forms the takeover script uses
// (an optional tag followed by [attr] / [attr="v"] / [attr*="v"] clauses). Anything else throws,
// so an unsupported selector fails loudly instead of matching nothing.
const dataName = (prop) => `data-${prop.replace(/[A-Z]/g, (c) => `-${c.toLowerCase()}`)}`;

function* descendants(node) {
  for (const child of node.children) {
    yield child;
    yield* descendants(child);
  }
}

function matchesSelector(node, selector) {
  const tag = /^[a-z][a-z0-9]*/i.exec(selector);
  let rest = selector.slice(tag ? tag[0].length : 0);
  if (tag && node.localName !== tag[0].toLowerCase()) return false;
  const clause = /^\[([\w-]+)(?:(\*?=)"([^"]*)")?\]/;
  while (rest.length > 0) {
    const match = clause.exec(rest);
    if (!match) throw new Error(`unsupported selector in test DOM: ${selector}`);
    rest = rest.slice(match[0].length);
    const [, name, op, value] = match;
    if (!node.attributes.has(name)) return false;
    const actual = node.attributes.get(name);
    if (op === '=' && actual !== value) return false;
    if (op === '*=' && !actual.includes(value)) return false;
  }
  return true;
}

function detach(node) {
  if (!node.parentNode) return;
  const siblings = node.parentNode.children;
  const index = siblings.indexOf(node);
  if (index !== -1) siblings.splice(index, 1);
  node.parentNode = null;
}

class FakeElement {
  constructor(tagName) {
    this.localName = tagName.toLowerCase();
    this.nodeType = this.localName === '#text' ? 3 : 1;
    this.attributes = new Map();
    this.children = [];
    this.parentNode = null;
    this._textContent = '';
    this.style = {};
    this.listeners = new Map();
    this.classes = new Set();
    this.classList = {
      add: (...names) => names.forEach((name) => this.classes.add(name)),
      remove: (...names) => names.forEach((name) => this.classes.delete(name)),
      contains: (name) => this.classes.has(name),
    };
    const element = this;
    this.dataset = new Proxy({}, {
      get: (_, prop) => element.getAttribute(dataName(prop)) ?? undefined,
      set: (_, prop, value) => {
        element.setAttribute(dataName(prop), String(value));
        return true;
      },
    });
  }

  // A browser drops the focus of an element that becomes inert, so the focused control inside the SSR document is blurred
  // when the hand-over makes that document inert (ruling 62 depends on it).
  get inert() { return this._inert === true; }
  set inert(value) {
    this._inert = Boolean(value);
    if (!this._inert) return;
    let root = this;
    while (root.parentNode) root = root.parentNode;
    const doc = root.ownerDocument;
    if (!doc || !doc.activeElement) return;
    for (let node = doc.activeElement; node; node = node.parentNode) {
      if (node === this) {
        doc.activeElement = null;
        return;
      }
    }
  }

  get hidden() { return this.attributes.has('hidden'); }
  set hidden(value) { if (value) this.attributes.set('hidden', ''); else this.attributes.delete('hidden'); }
  get disabled() { return this.attributes.has('disabled'); }
  set disabled(value) { if (value) this.attributes.set('disabled', ''); else this.attributes.delete('disabled'); }
  get src() { return this.getAttribute('src') || ''; }
  get firstChild() { return this.children[0] || null; }
  get textContent() {
    return this.nodeType === 3 ? this._textContent : this.children.map((child) => child.textContent).join('');
  }
  set textContent(value) {
    const text = String(value ?? '');
    if (this.nodeType === 3) {
      this._textContent = text;
      return;
    }
    while (this.children.length) this.removeChild(this.children[0]);
    if (text) this.appendChild(new FakeElement('#text').withText(text));
  }
  get nextSibling() {
    if (!this.parentNode) return null;
    const siblings = this.parentNode.children;
    return siblings[siblings.indexOf(this) + 1] || null;
  }

  getAttribute(name) { return this.attributes.has(name) ? this.attributes.get(name) : null; }
  setAttribute(name, value) { this.attributes.set(name, String(value)); }
  removeAttribute(name) { this.attributes.delete(name); }

  insertBefore(node, reference) {
    detach(node);
    node.parentNode = this;
    const index = reference ? this.children.indexOf(reference) : -1;
    if (index === -1) this.children.push(node);
    else this.children.splice(index, 0, node);
    return node;
  }

  appendChild(node) { return this.insertBefore(node, null); }
  replaceChildren(...nodes) {
    while (this.children.length) this.removeChild(this.children[0]);
    nodes.forEach((node) => this.appendChild(node));
  }
  withText(value) { this._textContent = String(value); return this; }
  remove() { detach(this); }

  querySelector(selector) {
    for (const node of descendants(this)) {
      if (matchesSelector(node, selector)) return node;
    }
    return null;
  }

  addEventListener(name, callback) {
    this.listeners.set(name, [...(this.listeners.get(name) || []), callback]);
  }

  removeEventListener(name, callback) {
    this.listeners.set(name, (this.listeners.get(name) || []).filter((item) => item !== callback));
  }

  fire(type, init = {}) {
    const event = { type, target: this, ...init };
    (this.listeners.get(type) || []).forEach((callback) => callback(event));
  }

  click() { this.fire('click'); }

  // A real click: it bubbles to the document, as a browser's does, and carries the modifier and button fields
  // the handler reads. preventDefault records the call, so a test can see whether the browser keeps its navigation.
  dispatch(type, init = {}) {
    const event = {
      type,
      target: this,
      button: 0,
      ctrlKey: false,
      metaKey: false,
      shiftKey: false,
      altKey: false,
      defaultPrevented: false,
      preventDefault() { this.defaultPrevented = true; },
      ...init,
    };
    for (let node = this; node; node = node.parentNode) {
      (node.listeners.get(type) || []).slice().forEach((callback) => callback(event));
      if (!node.parentNode && node.ownerDocument) {
        (node.ownerDocument.listeners.get(type) || []).slice().forEach((callback) => callback(event));
      }
    }
    return event;
  }

  hasAttribute(name) { return this.attributes.has(name); }
  get childNodes() { return this.children; }

  removeChild(node) {
    detach(node);
    return node;
  }

  closest(selector) {
    for (let node = this; node; node = node.parentNode) {
      if (matchesSelector(node, selector)) return node;
    }
    return null;
  }

  // Only an element with tabindex takes focus, as a plain div does not; the script never adds tabindex itself.
  focus() {
    let root = this;
    while (root.parentNode) root = root.parentNode;
    if (root.ownerDocument && this.attributes.has('tabindex')) root.ownerDocument.activeElement = this;
  }
}

class FakeScriptElement extends FakeElement {
  constructor(src) {
    super('script');
    this.setAttribute('src', src);
  }
}

class FakeDocument {
  constructor() {
    this.documentElement = new FakeElement('html');
    this.documentElement.ownerDocument = this;
    this.readyState = 'interactive';
    this.listeners = new Map();
    this.activeElement = null;
  }

  getElementById(id) {
    for (const node of descendants(this.documentElement)) {
      if (node.getAttribute('id') === id) return node;
    }
    return null;
  }

  querySelector(selector) { return this.documentElement.querySelector(selector); }
  createElement(tagName) { return new FakeElement(tagName); }

  addEventListener(name, callback) {
    this.listeners.set(name, [...(this.listeners.get(name) || []), callback]);
  }

  fire(name) {
    (this.listeners.get(name) || []).forEach((callback) => callback({ type: name, target: this }));
  }

  dispatchEvent(event) {
    (this.listeners.get(event.type) || []).slice().forEach((callback) => callback(event));
  }

  createTextNode(value) {
    const node = new FakeElement('#text');
    node.textContent = value;
    return node;
  }
}

function element(tagName, attributes = {}, text = '') {
  const node = new FakeElement(tagName);
  for (const [name, value] of Object.entries(attributes)) node.setAttribute(name, value);
  node.textContent = text;
  return node;
}

// The status section as the backend renders it (contract markup).
function backendStatus(locale, { appHref = `/map?lang=${locale}`, openingText = '' } = {}) {
  const copy = COPY[locale];
  const section = element('div', {
    id: 'flutter-takeover-status',
    'data-kubus-takeover-status': '',
    'data-state': 'pending',
    'data-locale': locale,
    'data-loading-text': copy.loading,
    'data-failure-text': copy.failure,
    'data-refresh-label': copy.retry,
    'data-app-href': appHref,
    hidden: '',
  });
  section.appendChild(element('span', {
    'data-kubus-takeover-message': '', role: 'status', 'aria-live': 'polite', 'aria-atomic': 'true',
  }, copy.loading));
  const actions = element('span', { class: 'takeover-actions', 'data-kubus-takeover-actions': '', style: 'display:none' });
  // The fake DOM does not parse the style attribute; a browser does, so the group's display is set as well.
  actions.style.display = 'none';
  actions.appendChild(element('button', { type: 'button', 'data-kubus-takeover-refresh': '' }, copy.retry));
  actions.appendChild(element('a', {
    'data-kubus-takeover-app': '', href: appHref, ...(openingText ? { rel: 'nofollow' } : {}),
  }, copy.app));
  section.appendChild(actions);
  // Ruling 60: the opening text is plain text on the status element; the markup from before has none.
  if (openingText) section.setAttribute('data-opening-text', openingText);
  return section;
}

// Markup from before this change: a Refresh button directly in the section, no actions group.
function oldBackendStatus(locale) {
  const label = locale === 'sl' ? 'Osveži' : 'Refresh';
  const section = element('div', {
    id: 'flutter-takeover-status',
    'data-kubus-takeover-status': '',
    'data-state': 'pending',
    'data-locale': locale,
    'data-loading-text': COPY[locale].loading,
    'data-failure-text': COPY[locale].failure,
    'data-refresh-label': label,
    hidden: '',
  });
  section.appendChild(element('span', { 'data-kubus-takeover-message': '' }));
  section.appendChild(element('button', { type: 'button', 'data-kubus-takeover-refresh': '', hidden: '' }, label));
  return section;
}

function pathFor(locale) {
  return `/${locale}/${locale === 'sl' ? 'umetnine' : 'artworks'}/art-1`;
}

function exactEntity(locale) {
  return { type: 'artwork', id: 'art-1', path: pathFor(locale), locale };
}

function countAll(node, selector) {
  let count = 0;
  for (const child of descendants(node)) {
    if (matchesSelector(child, selector)) count += 1;
  }
  return count;
}

// options: status ('current' | 'old' | 'none'), header (default true), appHref, bootstrapElement,
// resourceEntries, readyState, path.
function buildPage(locale = 'en', options = {}) {
  const doc = new FakeDocument();
  if (options.hidden) doc.hidden = true;
  const html = doc.documentElement;
  const entityPath = options.path || pathFor(locale);

  const body = element('body');
  const publicDocument = element('div', { id: 'public-document' });
  const header = options.header !== false ? element('header') : null;
  if (header) publicDocument.appendChild(header);
  // The header control of a takeover page (ruling 52): 'new' is the backend markup of ruling 60, 'old' the markup from before.
  const controlMode = options.control === undefined ? 'new' : options.control;
  const control = controlMode && header ? headerControl(locale, controlMode) : null;
  if (control) header.appendChild(control);
  const recordLink = options.recordLink ? element('a', {
    href: APP_ADDRESS[locale],
    'data-kubus-app-link': '',
    'data-kubus-kind': options.recordKind || 'Artwork',
    'data-kubus-id': options.recordId || 'art-1',
  }) : null;
  if (recordLink) recordLink.appendChild(textNode('Open this record'));
  if (recordLink) publicDocument.appendChild(recordLink);
  const statusMode = options.status || 'current';
  if (statusMode === 'current') publicDocument.appendChild(backendStatus(locale, { appHref: options.appHref }));
  if (statusMode === 'entity') {
    publicDocument.appendChild(backendStatus(locale, { appHref: APP_ADDRESS[locale], openingText: OPENING[locale] }));
  }
  if (statusMode === 'old') publicDocument.appendChild(oldBackendStatus(locale));
  publicDocument.appendChild(element('main', {}, 'SSR content'));
  body.appendChild(publicDocument);
  // Records every write to the live message, so a test can prove that no empty text is ever written.
  const textWrites = [];
  if (options.trackMessageWrites) {
    const message = publicDocument.querySelector('[data-kubus-takeover-message]');
    const textContent = Object.getOwnPropertyDescriptor(FakeElement.prototype, 'textContent');
    Object.defineProperty(message, 'textContent', {
      get: () => textContent.get.call(message),
      set: (next) => { textWrites.push(next); textContent.set.call(message, next); },
    });
    const replaceChildren = message.replaceChildren.bind(message);
    message.replaceChildren = (...nodes) => {
      replaceChildren(...nodes);
      textWrites.push(message.textContent);
    };
  }

  const host = element('div', {
    id: 'flutter-host',
    'aria-hidden': 'true',
    'data-entity-type': 'artwork',
    'data-entity-id': 'art-1',
    'data-entity-path': entityPath,
    ...(options.noHostLocale ? {} : { 'data-locale': locale }),
  });
  body.appendChild(host);
  // A focusable element the app owns inside the host (Flutter's own), for the focus test of ruling 62.
  if (options.hostFocusTarget) host.appendChild(element('flt-glass-pane', { tabindex: '0' }));

  let bootstrapScript = null;
  if (options.bootstrapElement) {
    bootstrapScript = new FakeScriptElement(`${ORIGIN}/flutter_bootstrap.js`);
    body.appendChild(bootstrapScript);
  }
  html.appendChild(body);
  doc.readyState = options.readyState || 'interactive';

  const listeners = new Map();
  const timers = new Map();
  const marks = [];
  const resourceEntries = options.resourceEntries || [];
  let currentTime = 0;
  let nextTimerId = 0;
  let reloadCount = 0;
  let navigations = 0;

  // Every way the script could leave the page counts as a navigation: an assignment to href, assign, replace, open.
  let currentHref = `${ORIGIN}${entityPath}`;
  const global = {
    document: doc,
    location: {
      pathname: entityPath,
      get href() { return currentHref; },
      set href(value) { navigations += 1; currentHref = String(value); },
      origin: ORIGIN,
      reload: () => { reloadCount += 1; },
      assign: () => { navigations += 1; },
      replace: () => { navigations += 1; },
    },
    open: () => { navigations += 1; },
    performance: {
      now: () => currentTime,
      mark: (name) => marks.push(name),
      getEntriesByType: (type) => (type === 'resource' ? resourceEntries : []),
    },
    matchMedia: () => ({ matches: options.reducedMotion !== false }),
    setTimeout: (callback, delay) => {
      const id = ++nextTimerId;
      timers.set(id, { callback, at: currentTime + delay });
      return id;
    },
    clearTimeout: (id) => timers.delete(id),
    addEventListener: (name, callback) => listeners.set(name, [...(listeners.get(name) || []), callback]),
    removeEventListener(name, callback) {
      const remaining = (listeners.get(name) || []).filter((item) => item !== callback);
      if (remaining.length) listeners.set(name, remaining);
      else listeners.delete(name);
    },
    dispatchEvent(event) { (listeners.get(event.type) || []).forEach((callback) => callback(event)); },
    CustomEvent: class CustomEvent {
      constructor(type, init = {}) { this.type = type; this.detail = init.detail; }
    },
    HTMLScriptElement: FakeScriptElement,
    URL,
  };
  global.globalThis = global;
  if (options.capable !== false) html.classes.add('kubus-takeover-capable');
  if (options.autoStart) html.classes.add('kubus-takeover-auto-start');
  vm.runInNewContext(fs.readFileSync(TAKEOVER_JS, 'utf8'), global, { filename: TAKEOVER_JS });

  const advance = (duration) => {
    const until = currentTime + duration;
    for (;;) {
      const next = [...timers.entries()]
        .filter(([, timer]) => timer.at <= until)
        .sort((a, b) => a[1].at - b[1].at)[0];
      if (!next) break;
      const [id, timer] = next;
      timers.delete(id);
      currentTime = timer.at;
      timer.callback();
    }
    currentTime = until;
  };

  const page = {
    global,
    doc,
    host,
    publicDocument,
    bootstrapScript,
    control,
    recordLink,
    timers,
    marks,
    textWrites,
    classes: html.classes,
    advance,
    dispatchEntity: (detail) => global.dispatchEvent(new global.CustomEvent('kubus:public-entity-ready', { detail })),
    fireDocumentEvent: (name) => doc.fire(name),
    tap: (target = control) => target.dispatch('click'),
    get reloadCount() { return reloadCount; },
    // Navigations the script itself asked for (location.assign); a browser navigation is an event that stays unprevented.
    get navigations() { return navigations; },
    get status() { return doc.querySelector('[data-kubus-takeover-status]'); },
    get statusCount() { return countAll(doc.documentElement, '[data-kubus-takeover-status]'); },
    get message() { return page.status?.querySelector('[data-kubus-takeover-message]') ?? null; },
    get actions() { return page.status?.querySelector('[data-kubus-takeover-actions]') ?? null; },
    get refreshButton() { return page.status?.querySelector('[data-kubus-takeover-refresh]') ?? null; },
    get appLink() { return page.status?.querySelector('[data-kubus-takeover-app]') ?? null; },
  };
  if (!options.skipInitialTick) advance(0);
  return page;
}

const bootstrapEntry = (responseStatus) => ({
  name: `${ORIGIN}/flutter_bootstrap.js`,
  responseStatus,
});

test('a public entity page is silent at rest and leaves its document and app host untouched', () => {
  const page = buildPage('en');
  assert.equal(page.status.hidden, true);
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.message.textContent, COPY.en.loading);
  page.advance(0);
  page.advance(150000);
  assert.equal(page.status.hidden, true, 'no timer later reveals a panel');
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.host.style.opacity, undefined, 'the app host is not changed before a tap');
  assert.equal(page.host.inert, false, 'the app host is not disabled before a tap');
  assert.equal(page.publicDocument.inert, false, 'the server page remains interactive');
  assert.equal(page.publicDocument.getAttribute('aria-hidden'), null, 'the server page is not hidden');
  assert.equal(page.timers.size, 0, 'there is no slow-state or engine timer at rest');
  assert.equal(page.classes.has('kubus-takeover-active'), false);
  assert.equal(page.marks.includes('public_ssr_visible'), false);
});

test('a tap starts the one wish, reveals the opening panel without shifting its reserved band, and starts the slow clock at the tap', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', trackMessageWrites: true });
  page.advance(30000);
  const starts = [];
  page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));
  const event = page.tap();
  assert.equal(event.defaultPrevented, true);
  assert.equal(labelText(page.control), OPENING.en);
  assert.equal(page.control.getAttribute('data-state'), 'opening');
  assert.equal(page.control.getAttribute('aria-busy'), null, 'a text-only control needs no busy marker');
  assert.equal(page.status.hidden, false);
  assert.equal(page.status.dataset.state, 'opening');
  assert.equal(labelText(page.message), OPENING.en);
  assert.deepEqual(page.textWrites, [OPENING.en], 'the live region announces the opening once');
  assert.equal(starts.length, 1);
  page.advance(7999);
  assert.equal(page.status.dataset.state, 'opening');
  page.advance(1);
  assert.equal(page.status.dataset.state, 'slow');
  assert.equal(labelText(page.message), OPENING.en, 'the slow state does not repeat the live announcement');
});

test('the 150-second limit is measured from the tap even while its start hook is still owed', () => {
  const page = buildPage('en');
  page.advance(60000);
  page.tap();
  page.advance(30000);
  const starts = [];
  page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));
  assert.deepEqual(starts, ['start']);
  page.advance(119999);
  assert.equal(page.status.dataset.state, 'slow');
  assert.equal(page.actions.style.display, 'none');
  page.advance(1);
  assert.equal(page.status.dataset.state, 'failed');
  assert.equal(page.actions.style.display, '');
});

test('an image or icon app link keeps its content and marks itself busy until failure', () => {
  const page = buildPage('en', { control: false, status: 'entity' });
  const graphic = element('a', { href: APP_ADDRESS.en, 'data-kubus-open': '' });
  const image = element('img', { alt: 'Open this artwork' });
  graphic.appendChild(image);
  page.publicDocument.querySelector('header').appendChild(graphic);
  page.global.kubusPublicTakeover.registerStartNow(() => {});
  const original = [...graphic.childNodes];
  assert.equal(page.tap(graphic).defaultPrevented, true);
  assert.deepEqual(graphic.childNodes, original, 'the image remains in the link');
  assert.equal(graphic.getAttribute('data-state'), 'opening');
  assert.equal(graphic.getAttribute('aria-busy'), 'true');
  page.global.kubusPublicTakeover.fail();
  assert.deepEqual(graphic.childNodes, original, 'failure leaves the image content intact');
  assert.equal(graphic.getAttribute('data-state'), null);
  assert.equal(graphic.getAttribute('aria-busy'), null);
});

test('only an app link naming this page entity is intercepted, with kind compared case-insensitively', () => {
  const own = buildPage('en', { control: false, status: 'entity', recordLink: true, recordKind: 'ARTWORK' });
  own.global.kubusPublicTakeover.registerStartNow(() => {});
  assert.equal(own.tap(own.recordLink).defaultPrevented, true);
  assert.equal(own.recordLink.getAttribute('data-state'), 'opening');

  for (const [kind, id] of [['person', 'art-1'], ['artwork', 'another']]) {
    const other = buildPage('en', { control: false, status: 'entity', recordLink: true, recordKind: kind, recordId: id });
    other.global.kubusPublicTakeover.registerStartNow(() => {});
    assert.equal(other.tap(other.recordLink).defaultPrevented, false, `${kind}/${id} belongs to another page`);
    assert.equal(other.recordLink.getAttribute('data-state'), null);
  }
});

test('without the pre-paint capability the tap updates only its control until ready or failure', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', capable: false });
  page.global.kubusPublicTakeover.registerStartNow(() => {});
  assert.equal(page.tap().defaultPrevented, true);
  assert.equal(labelText(page.control), OPENING.en);
  assert.equal(page.status.hidden, true, 'there is no reserved band to show without the capability');
  page.global.kubusPublicTakeover.fail();
  assert.equal(page.status.hidden, false, 'a failure still has an actionable panel');
  assert.equal(page.status.dataset.state, 'failed');
});

test('engine and route readiness alone never replace the semantic document', () => {
  const page = buildPage('en');
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.global.kubusPublicTakeover.engineReady();
  page.global.dispatchEvent(new page.global.CustomEvent('kubus:public-entity-route-parsed', {
    detail: { type: 'artwork', id: 'art-1', path: '/en/artworks/art-1', locale: 'en' },
  }));
  assert.equal(page.classes.has('kubus-takeover-active'), false);
  assert.equal(page.publicDocument.getAttribute('aria-hidden'), null);
  assert.equal(page.marks.includes('public_entity_route_parsed'), true);
  assert.equal(page.status.dataset.state, 'opening');
});

test('only the exact entity, localized path, locale and current pathname can take over', () => {
  const page = buildPage('en');
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  for (const detail of [
    { type: 'artwork', id: 'other', path: '/en/artworks/art-1', locale: 'en' },
    { type: 'artwork', id: 'art-1', path: '/en/artworks/other', locale: 'en' },
    { type: 'artwork', id: 'art-1', path: '/en/artworks/art-1', locale: 'sl' },
  ]) page.dispatchEntity(detail);
  assert.equal(page.classes.has('kubus-takeover-active'), false);
  assert.equal(page.status.dataset.state, 'opening', 'wrong id, path or locale never settles');
  assert.equal(page.status.hidden, false);

  page.global.location.pathname = '/sl/umetnine/art-1';
  page.dispatchEntity({ type: 'artwork', id: 'art-1', path: '/en/artworks/art-1', locale: 'en' });
  assert.equal(page.classes.has('kubus-takeover-active'), false, 'a wrong current pathname never settles');
  assert.notEqual(page.status, null);

  page.global.location.pathname = '/en/artworks/art-1';
  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-active'), true);
  assert.equal(page.classes.has('kubus-takeover-complete'), true);
  assert.equal(page.publicDocument.getAttribute('aria-hidden'), 'true');
});

test('one trailing slash on the current entity path still allows the exact entity to take over', () => {
  const page = buildPage('en');
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.global.location.pathname = pathFor('en') + '/';
  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-active'), true);
  assert.equal(page.marks.includes('public_entity_ready'), true);
});

test('two trailing slashes cannot satisfy entity or sign-in readiness', () => {
  for (const suffix of ['//', '///']) {
    const entityPage = buildPage('en');
    entityPage.tap();
    entityPage.global.kubusPublicTakeover.bootstrapStarted();
    entityPage.global.location.pathname = pathFor('en') + suffix;
    entityPage.dispatchEntity(exactEntity('en'));
    assert.equal(entityPage.classes.has('kubus-takeover-active'), false, suffix);
    assert.equal(entityPage.marks.includes('public_entity_ready'), false, suffix);

    const signInPage = buildPage('en');
    signInPage.tap();
    signInPage.global.location.pathname = pathFor('en') + suffix;
    signInPage.global.dispatchEvent(new signInPage.global.CustomEvent('kubus:public-sign-in-ready'));
    assert.equal(signInPage.classes.has('kubus-takeover-active'), false, suffix);
    assert.equal(signInPage.marks.includes('public_sign_in_ready'), false, suffix);
  }
});

test('a query and fragment do not change the canonical entity path used for takeover', () => {
  const page = buildPage('en');
  page.tap();
  page.global.location.search = '?source=share';
  page.global.location.hash = '#overview';
  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-active'), true);
});

test('one trailing slash on the current entity path still allows the sign-in screen to take over', () => {
  const page = buildPage('en');
  page.tap();
  page.global.location.pathname = pathFor('en') + '/';
  page.global.dispatchEvent(new page.global.CustomEvent('kubus:public-sign-in-ready'));
  assert.equal(page.marks.includes('public_sign_in_ready'), true);
});

test('ready for the exact entity removes the status element from the document', () => {
  const page = buildPage('sl');
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  const section = page.status;
  page.global.location.pathname = pathFor('sl');
  page.dispatchEntity(exactEntity('sl'));
  assert.equal(page.status, section, 'hidden at handoff, removed a few frames later');
  assert.equal(section.style.visibility, 'hidden');
  page.advance(80);
  assert.equal(page.status, null);
  assert.equal(page.statusCount, 0);
  assert.equal(section.parentNode, null, 'the detached section is no longer in the page');
  assert.equal(section.dataset.state, 'ready');
  assert.equal(page.classes.has('kubus-takeover-active'), true);
  assert.equal(page.marks.includes('public_entity_ready'), true);
});

test('the eight-second slow state shows the copy with Retry and the app link hidden, and never fails', () => {
  const page = buildPage('sl');
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.advance(7999);
  assert.equal(page.status.dataset.state, 'opening');
  page.advance(1);
  assert.equal(page.status.dataset.state, 'slow');
  assert.equal(labelText(page.message), OPENING.sl);
  assert.equal(page.status.hidden, false);
  assert.equal(page.actions.style.display, 'none', 'slow: the actions group with Retry and the app link is hidden');
  assert.equal(page.classes.has('kubus-takeover-active'), false);
  assert.equal(page.marks.includes('flutter_takeover_failed'), false);
});

const tapped = (options) => {
  const page = buildPage('en', { status: 'entity', ...options });
  page.tap();
  return page;
};
const automatic = () => buildPage('en', { status: 'entity', autoStart: true, bootstrapElement: true });

test('a start that never reaches the exact page offers Retry and the app link after 150 seconds and stops nothing', () => {
  for (const [page, text] of [
    [tapped(), OPENING.en],
    [tapped({ capable: false }), OPENING.en],
    [automatic(), COPY.en.loading],
  ]) {
    page.global.kubusPublicTakeover.engineReady();
    page.advance(149999);
    assert.equal(page.actions?.style.display ?? 'none', 'none', 'no way out is offered before the limit');
    page.advance(1);
    assert.equal(page.status.hidden, false);
    assert.equal(page.actions.style.display, '', 'Retry and the app link are offered');
    assert.equal(labelText(page.message), text, 'an app that is still loading is not called a failure');
    assert.equal(page.marks.includes('flutter_takeover_failed'), false);
    assert.equal(page.publicDocument.inert, false, 'the page stays readable');
    assert.equal(page.reloadCount, 0, 'nothing reloads by itself');
  }
});

test('an app that arrives after the limit on a slow line still takes over', () => {
  for (const page of [tapped(), automatic()]) {
    page.advance(400000);
    page.dispatchEntity(exactEntity('en'));
    assert.equal(page.classes.has('kubus-takeover-active'), true);
    page.advance(80);
    assert.equal(page.status, null, 'the section with Retry leaves with the page');
  }
});

test('a real failure after the limit says so, and a late ready then changes nothing', () => {
  const page = tapped();
  page.advance(150000);
  page.global.kubusPublicTakeover.fail();
  assert.equal(page.message.textContent, COPY.en.failure);
  assert.equal(labelText(page.control), COPY.en.app, 'the control gets its own label back');
  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-active'), false);
});

test('once Retry is offered the app link leaves the page with the first click', () => {
  for (const page of [tapped(), automatic()]) {
    page.advance(150000);
    assert.equal(page.tap(page.appLink).defaultPrevented, false);
  }
});

test('a late tap cannot hide the offered controls, block the app link, or prevent late readiness', () => {
  const page = automatic();
  page.advance(149000);
  assert.equal(page.status.dataset.state, 'slow');
  page.tap();

  page.advance(1000);
  assert.equal(page.actions.style.display, '', 'the 150-second offer shows Retry and the app link');
  assert.equal(page.tap(page.appLink).defaultPrevented, false, 'the offered app link navigates immediately');

  page.advance(7000);
  assert.equal(page.actions.style.display, '', 'the earlier slow timer cannot hide either offered control');
  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-active'), true, 'late exact readiness can still take over');
});

test('a real failure before the limit leaves no limit behind', () => {
  const page = tapped();
  page.global.kubusPublicTakeover.fail();
  page.advance(150000);
  assert.equal(page.message.textContent, COPY.en.failure);
  assert.equal(page.timers.size, 0);
});

test('actual failure keeps the SSR page, its message, Retry and Open in art.kubus, and reloads once', () => {
  const page = buildPage('sl');
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.advance(8000);
  page.global.kubusPublicTakeover.fail();
  assert.equal(page.classes.has('kubus-takeover-active'), false);
  assert.equal(page.publicDocument.getAttribute('aria-hidden'), null);
  assert.equal(page.status.dataset.state, 'failed');
  assert.equal(page.message.textContent, COPY.sl.failure);
  assert.equal(page.status.hidden, false);
  assert.equal(page.refreshButton.textContent, COPY.sl.retry);
  assert.equal(page.appLink.textContent, COPY.sl.app);
  assert.equal(page.appLink.getAttribute('href'), '/map?lang=sl');
  assert.equal(page.reloadCount, 0, 'failure never retries automatically');

  page.refreshButton.click();
  assert.equal(page.reloadCount, 1);
  assert.equal(page.refreshButton.disabled, true, 'Retry disables itself after the click');
  page.refreshButton.click();
  assert.equal(page.reloadCount, 1, 'a repeated activation never reloads twice');

  page.dispatchEntity(exactEntity('sl'));
  assert.equal(page.classes.has('kubus-takeover-active'), false,
    'a late ready signal cannot cover a failed SSR page');
});

test('a resource error after engine readiness enters the failed state', () => {
  const page = buildPage('en');
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.global.kubusPublicTakeover.engineReady();
  page.global.dispatchEvent({
    type: 'error',
    target: new page.global.HTMLScriptElement('https://app.kubus.site/canvaskit/chromium/canvaskit.js'),
  });
  assert.equal(page.status.dataset.state, 'failed');
  assert.equal(page.refreshButton.hidden, false);
});

test('a Flutter bootstrap script error enters failure before engine readiness', () => {
  const page = buildPage('en');
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.global.dispatchEvent({
    type: 'error',
    target: new page.global.HTMLScriptElement('https://app.kubus.site/flutter_bootstrap.js'),
  });
  assert.equal(page.status.dataset.state, 'failed');
  assert.equal(page.refreshButton.getAttribute('hidden'), null);
  assert.equal(page.reloadCount, 0);
});

test('a bootstrap element error alone, with no window capture event, enters failure', () => {
  const page = buildPage('en', { bootstrapElement: true });
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.bootstrapScript.fire('error', { type: 'error' });
  assert.equal(page.status.dataset.state, 'failed');
  assert.equal(page.message.textContent, COPY.en.failure);
  assert.equal(page.classes.has('kubus-takeover-active'), false);
  assert.equal(page.reloadCount, 0, 'failure never retries automatically');
});

test('window capture and bootstrap element signals for one request make a single failure transition', () => {
  for (const order of [['window', 'element'], ['element', 'window']]) {
    const page = buildPage('en', { bootstrapElement: true });
    page.tap();
    page.global.kubusPublicTakeover.bootstrapStarted();
    const fireWindow = () => page.global.dispatchEvent({
      type: 'error',
      target: new page.global.HTMLScriptElement('https://app.kubus.site/flutter_bootstrap.js'),
    });
    const fireElement = () => page.bootstrapScript.fire('error', { type: 'error' });
    for (const signal of order) (signal === 'window' ? fireWindow : fireElement)();
    fireWindow();
    fireElement();
    assert.equal(page.status.dataset.state, 'failed', order.join(' then '));
    assert.equal(page.marks.filter((name) => name === 'flutter_takeover_failed').length, 1,
      `one failure mark for ${order.join(' then ')}`);
    assert.equal(page.reloadCount, 0);
  }
});

test('a bootstrap request that failed before the takeover script ran enters failure (Firefox deferred ordering)', () => {
  const page = buildPage('en', { bootstrapElement: true, resourceEntries: [bootstrapEntry(0)] });
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.status.hidden, true);
  assert.equal(page.refreshButton.textContent, COPY.en.retry);
  assert.equal(page.classes.has('kubus-takeover-active'), false);
  assert.equal(page.reloadCount, 0);
  assert.equal(page.tap().defaultPrevented, false, 'a failed start script leaves navigation to the link');
});

test('an HTTP error response for the bootstrap request enters failure with the Slovene labels', () => {
  const page = buildPage('sl', { bootstrapElement: true, resourceEntries: [bootstrapEntry(404)] });
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.status.hidden, true);
  assert.equal(page.refreshButton.textContent, COPY.sl.retry);
  assert.equal(page.appLink.textContent, COPY.sl.app);
});

test('a successful status-200 bootstrap entry never fails, before or after DOMContentLoaded', () => {
  const page = buildPage('en', { bootstrapElement: true, resourceEntries: [bootstrapEntry(200)], readyState: 'loading' });
  assert.equal(page.status.dataset.state, 'pending');
  page.fireDocumentEvent('DOMContentLoaded');
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.marks.includes('flutter_takeover_failed'), false);
  assert.equal(page.reloadCount, 0);
});

test('an undefined responseStatus (older browsers) never fails the takeover', () => {
  const page = buildPage('en', { bootstrapElement: true, resourceEntries: [bootstrapEntry(undefined)], readyState: 'loading' });
  page.tap();
  assert.equal(page.status.dataset.state, 'opening');
  page.fireDocumentEvent('DOMContentLoaded');
  assert.equal(page.status.dataset.state, 'opening');
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.advance(8000);
  assert.equal(page.status.dataset.state, 'slow');
  assert.equal(page.marks.includes('flutter_takeover_failed'), false);
  assert.equal(page.reloadCount, 0);
});

test('a pending bootstrap request with its script present never fails the takeover', () => {
  const page = buildPage('en', { bootstrapElement: true, resourceEntries: [], readyState: 'loading' });
  page.fireDocumentEvent('DOMContentLoaded');
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.status.hidden, true);
  assert.equal(page.marks.includes('flutter_takeover_failed'), false);
});

test('a request that fails after the takeover script ran is caught by the DOMContentLoaded recheck', () => {
  const entries = [];
  const page = buildPage('en', { bootstrapElement: true, resourceEntries: entries, readyState: 'loading' });
  assert.equal(page.status.dataset.state, 'pending');
  entries.push(bootstrapEntry(0));
  page.fireDocumentEvent('DOMContentLoaded');
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.status.hidden, true);
  assert.equal(page.marks.includes('flutter_takeover_failed'), true);
});

test('a missing bootstrap script at DOMContentLoaded enters failure, and the SSR page stays interactive', () => {
  const page = buildPage('en', { bootstrapElement: false, readyState: 'loading' });
  assert.equal(page.status.dataset.state, 'pending', 'nothing is shown before DOMContentLoaded');
  page.fireDocumentEvent('DOMContentLoaded');
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.status.hidden, true);
  assert.equal(page.refreshButton.textContent, COPY.en.retry);
  assert.equal(page.publicDocument.inert, false, 'the SSR document is not made inert');
  assert.equal(page.host.inert, false, 'the host is not disabled before a tap');
  assert.equal(page.reloadCount, 0);
  assert.equal(page.tap().defaultPrevented, false);
});

test('a completed bootstrap request with no script element never fails at DOMContentLoaded', () => {
  const page = buildPage('en', { bootstrapElement: false, resourceEntries: [bootstrapEntry(200)], readyState: 'loading' });
  page.fireDocumentEvent('DOMContentLoaded');
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.marks.includes('flutter_takeover_failed'), false);
});

test('a Flutter failed-entity signal reuses the one idempotent failure transition', () => {
  const page = buildPage('en', { bootstrapElement: true });
  const exact = { type: 'artwork', id: 'art-1', path: '/en/artworks/art-1', locale: 'en' };
  const signalFailed = (detail) => page.global.dispatchEvent(
    new page.global.CustomEvent('kubus:public-entity-failed', { detail }),
  );
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.advance(8000);
  assert.equal(page.status.dataset.state, 'slow');

  signalFailed({ ...exact, id: 'other' });
  assert.equal(page.status.dataset.state, 'slow', 'another entity cannot fail this takeover');

  signalFailed(JSON.stringify(exact));
  assert.equal(page.status.dataset.state, 'failed');
  assert.equal(page.message.textContent, COPY.en.failure);
  assert.equal(page.refreshButton.textContent, COPY.en.retry);
  assert.equal(page.classes.has('kubus-takeover-active'), false);

  // Repeats from Flutter and from the other failure paths make no second transition.
  signalFailed(exact);
  page.global.kubusPublicTakeover.fail();
  page.bootstrapScript.fire('error', { type: 'error' });
  page.global.dispatchEvent({
    type: 'error',
    target: new page.global.HTMLScriptElement('https://app.kubus.site/flutter_bootstrap.js'),
  });
  assert.equal(page.marks.filter((name) => name === 'flutter_takeover_failed').length, 1);
  assert.equal(page.status.dataset.state, 'failed');
  assert.equal(page.reloadCount, 0, 'failure never retries automatically');

  page.dispatchEntity(exact);
  assert.equal(page.classes.has('kubus-takeover-active'), false,
    'a late ready signal cannot cover a failed SSR page');
});

test('a failed-entity signal after the exact entity is ready changes nothing and throws nothing', () => {
  const page = buildPage('en');
  const exact = exactEntity('en');
  page.tap();
  page.dispatchEntity(exact);
  assert.equal(page.classes.has('kubus-takeover-active'), true);
  page.advance(80);
  assert.equal(page.status, null);

  page.global.dispatchEvent(new page.global.CustomEvent('kubus:public-entity-failed', { detail: exact }));
  page.global.kubusPublicTakeover.fail();
  page.global.kubusPublicTakeover.engineReady();
  page.bootstrapScript?.fire('error', { type: 'error' });
  assert.equal(page.classes.has('kubus-takeover-active'), true);
  assert.equal(page.marks.includes('flutter_takeover_failed'), false);
  assert.equal(page.status, null);
});

test('a resolved not-found signal removes the overlay without the failed state or Retry', () => {
  const page = buildPage('en');
  const exact = exactEntity('en');
  const signalResolved = (detail) => page.global.dispatchEvent(
    new page.global.CustomEvent('kubus:public-entity-resolved', { detail }),
  );
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.advance(8000);
  assert.equal(page.status.dataset.state, 'slow');

  signalResolved({ ...exact, id: 'other' });
  assert.equal(page.status.dataset.state, 'slow', 'another entity cannot resolve this takeover');
  assert.equal(page.classes.has('kubus-takeover-active'), false);

  signalResolved(JSON.stringify(exact));
  page.advance(80);
  assert.equal(page.status, null, 'the section is removed on handoff');
  assert.equal(page.classes.has('kubus-takeover-active'), true, 'the app is handed the page');
  assert.equal(page.classes.has('kubus-takeover-complete'), true);
  assert.equal(page.publicDocument.getAttribute('aria-hidden'), 'true');
  assert.equal(page.marks.includes('public_entity_resolved'), true);
  assert.equal(page.marks.includes('flutter_takeover_failed'), false);

  // Nothing after a resolved answer can turn it into a failure or a ready state.
  page.global.kubusPublicTakeover.fail();
  page.global.dispatchEvent(new page.global.CustomEvent('kubus:public-entity-failed', { detail: exact }));
  page.dispatchEntity(exact);
  signalResolved(exact);
  assert.equal(page.marks.includes('flutter_takeover_failed'), false);
  assert.equal(page.marks.includes('public_entity_ready'), false);
  assert.equal(page.reloadCount, 0, 'the not-found answer never reloads');
});

test('a resolved signal after the exact entity is ready changes nothing', () => {
  const page = buildPage('en');
  page.tap();
  const exact = exactEntity('en');
  page.dispatchEntity(exact);
  page.global.dispatchEvent(new page.global.CustomEvent('kubus:public-entity-resolved', { detail: exact }));
  assert.equal(page.marks.includes('public_entity_resolved'), false);
  assert.equal(page.marks.includes('public_entity_ready'), true);
});

test('a painted sign-in page takes over even when the entity never becomes ready', () => {
  for (const pathname of [pathFor('en'), '/sign-in']) {
    const page = buildPage('en', { reducedMotion: false });
    page.tap();
    page.global.kubusPublicTakeover.engineReady();
    assert.equal(page.host.style.opacity, '0', 'the pending Flutter frame cannot show through SSR');

    page.global.location.pathname = pathname;
    page.global.dispatchEvent(new page.global.CustomEvent('kubus:public-sign-in-ready'));
    page.advance(340);

    assert.equal(page.classes.has('kubus-takeover-complete'), true);
    assert.equal(page.host.style.opacity, '');
    assert.equal(page.host.inert, false);
    assert.equal(page.publicDocument.inert, true);
    assert.equal(page.status, null);
    assert.equal(page.marks.includes('public_sign_in_ready'), true);
    assert.equal(page.marks.includes('public_entity_ready'), false);
  }
});

test('a sign-in signal on an unrelated route leaves the SSR page in place', () => {
  const page = buildPage('sl');
  page.global.location.pathname = '/main';
  page.global.dispatchEvent(new page.global.CustomEvent('kubus:public-sign-in-ready'));
  assert.equal(page.classes.has('kubus-takeover-active'), false);
  assert.equal(page.host.inert, false);
  assert.equal(page.publicDocument.inert, false);
});

test('at rest: the SSR document and app host stay untouched, and an ordinary link is not intercepted', () => {
  for (const locale of ['en', 'sl']) {
    const page = buildPage(locale, { bootstrapElement: true });
    const link = element('a', { href: `/${locale}/${locale === 'sl' ? 'umetnine' : 'artworks'}` }, 'Artworks');
    page.publicDocument.appendChild(link);
    assert.equal(page.status.dataset.state, 'pending', 'the takeover is dormant');
    assert.equal(page.status.hidden, true);
    assert.equal(page.publicDocument.inert, false, 'the SSR document is not inert while pending (contract 7.2)');
    assert.equal(page.host.inert, false, 'the app host is not disabled at rest');
    assert.equal(page.doc.listeners.get('click')?.length, 1, 'one delegated listener handles app wishes');
    // A listener that cancels the click would call preventDefault on this event; none does while pending. dispatch bubbles
    // to the document, where the delegated click handler lives, so an ordinary link is seen by that handler.
    let prevented = false;
    link.dispatch('click', { preventDefault: () => { prevented = true; } });
    assert.equal(prevented, false, 'a link click keeps its default action while pending');
  }
});

// Ruling 55 and 64: the panel link and data-app-href carry the entity's app address with rel="nofollow", on the backend's
// panel and on a panel the script creates (the PHP gateway path, a page with a host but no section).
test('ruling 55: the panel link is the entity address with rel="nofollow", on the backend panel and on a panel the script creates', () => {
  for (const locale of ['en', 'sl']) {
    const backend = buildPage(locale, { status: 'entity', bootstrapElement: true });
    assert.equal(backend.appLink.getAttribute('href'), APP_ADDRESS[locale], 'backend panel: the entity address');
    assert.equal(backend.appLink.getAttribute('rel'), 'nofollow', 'backend panel: nofollow');
    assert.equal(backend.status.getAttribute('data-app-href'), APP_ADDRESS[locale]);
    assert.equal(labelText(backend.appLink), COPY[locale].app);

    const created = buildPage(locale, { status: 'none', bootstrapElement: true });
    assert.equal(created.status, null, 'a page without server markup does not create an empty panel at rest');
    created.tap();
    const address = `/app${pathFor(locale)}`;
    assert.equal(created.appLink.getAttribute('href'), address, 'a panel the script creates: the entity address too');
    assert.equal(created.appLink.getAttribute('rel'), 'nofollow', 'a panel the script creates: nofollow');
    assert.equal(created.status.getAttribute('data-app-href'), address);
    assert.equal(labelText(created.appLink), COPY[locale].app);
  }
});

test('the pending panel shows no actions and no link; the failed state shows them', () => {
  for (const locale of ['en', 'sl']) {
    const page = buildPage(locale, { status: 'none', bootstrapElement: true });
    assert.equal(page.status, null, 'a new server page has no panel before there is something to say');
    page.tap();
    assert.equal(page.actions.style.display, 'none', 'pending: the actions group is hidden');
    assert.equal(labelText(page.message), OPENING[locale]);
    page.global.kubusPublicTakeover.fail();
    assert.equal(page.status.dataset.state, 'failed');
    assert.equal(page.actions.style.display, '', 'failed: the actions group is shown');
    assert.equal(page.message.textContent, COPY[locale].failure);
  }
});

// Ruling 54 and 59: the section is created only when the visitor asks to open the app, and its opening text is the first live message.
test('a new server page creates its section at the tap with the opening message first', () => {
  for (const locale of ['en', 'sl']) {
    const page = buildPage(locale, { status: 'none', control: 'new', skipInitialTick: true });
    assert.equal(page.status, null, 'no section exists at rest');
    page.control.dispatch('click');
    page.advance(0);
    assert.equal(page.status.dataset.state, 'opening', 'the tap is the first visible state');
    assert.equal(page.control.getAttribute('data-state'), 'opening', 'the wish is recorded');
    assert.equal(labelText(page.message), OPENING[locale], 'no loading message overwrites the opening announcement');
  }
});

// Review finding: the panel the script creates has the backend's inner layout (renderTakeoverStatus): the message inside the
// head, the trace after it, then the actions. The globe is the server's own constant and is not copied into the script, so
// this pins the text layout only.
test('a panel the script creates lays out as the backend does: the message in the head, the trace, then the actions', () => {
  for (const locale of ['en', 'sl']) {
    const page = buildPage(locale, { status: 'none', bootstrapElement: true });
    page.tap();
    const kids = page.status.children;
    assert.deepEqual(
      kids.map((child) => `${child.localName}.${child.getAttribute('class') || ''}`),
      ['span.takeover-head', 'span.takeover-trace', 'span.takeover-actions'],
      `${locale}: head, trace, actions in that order`,
    );
    assert.equal(page.message.parentNode, kids[0], `${locale}: the message sits in the head`);
    assert.equal(kids[1].getAttribute('aria-hidden'), 'true', `${locale}: the trace is decorative`);
    assert.equal(page.actions, kids[2], `${locale}: the actions are the last child`);
  }
});

test('the app link keeps a safe same-origin path from the markup', () => {
  const page = buildPage('en', { appHref: '/community?lang=en' });
  assert.equal(page.appLink.getAttribute('href'), '/community?lang=en');
});

test('the app link rejects protocol-relative, absolute, non-path and own-entity addresses', () => {
  const unsafe = [
    '//evil.example/map',
    '/\\evil.example/map',
    'https://evil.example/map',
    'http://evil.example/',
    'javascript:alert(1)',
    'relative/map',
    '/en/artworks/art-1',
    '/en/artworks/art-1/',
    '/en/artworks/art-1?lang=sl#top',
    '/map\nX',
    '',
  ];
  for (const raw of unsafe) {
    const page = buildPage('en', { appHref: raw });
    page.tap();
    assert.equal(page.appLink.getAttribute('href'), '/map?lang=en', `rejected ${JSON.stringify(raw)}`);
  }
});

test('an old-backend section (no actions group, Refresh label) gets the actions and still takes over', () => {
  const page = buildPage('en', { status: 'old', bootstrapElement: true });
  page.tap();
  assert.equal(page.statusCount, 1, 'no duplicate section is created');
  assert.equal(page.status.dataset.state, 'opening');
  assert.equal(page.status.hidden, false);
  assert.notEqual(page.actions, null, 'the actions group is added');
  assert.equal(page.refreshButton.parentNode, page.actions, 'Refresh moves into the actions group');
  assert.equal(page.appLink.parentNode, page.actions);
  assert.equal(page.refreshButton.textContent, 'Refresh', 'the old label is kept');
  assert.equal(page.refreshButton.getAttribute('hidden'), null);
  assert.equal(page.appLink.getAttribute('href'), '/map?lang=en');
  assert.equal(labelText(page.message), OPENING.en, 'the opening state fills the message');

  page.global.kubusPublicTakeover.bootstrapStarted();
  page.dispatchEntity(exactEntity('en'));
  page.advance(80);
  assert.equal(page.status, null);
  assert.equal(page.classes.has('kubus-takeover-active'), true);
});

test('the PHP gateway path (no section in the page) gets one section, placed after the header', () => {
  const page = buildPage('en', { status: 'none', bootstrapElement: true });
  assert.equal(page.status, null, 'nothing is created at rest');
  page.tap();
  assert.equal(page.statusCount, 1);
  const section = page.status;
  assert.equal(section.parentNode, page.publicDocument);
  const header = page.publicDocument.querySelector('header');
  assert.equal(section.parentNode.children[section.parentNode.children.indexOf(header) + 1], section);
  assert.equal(section.dataset.locale, 'en');
  assert.equal(section.dataset.state, 'opening');
  assert.equal(labelText(page.message), OPENING.en);
  assert.equal(page.refreshButton.textContent, COPY.en.retry);
  assert.equal(labelText(page.appLink), COPY.en.app);
});

test('the PHP gateway path with no header inserts the section as the first child of the public document', () => {
  const page = buildPage('sl', { status: 'none', header: false, autoStart: true });
  assert.equal(page.statusCount, 1);
  assert.equal(page.publicDocument.firstChild, page.status);
});

test('an existing section is never duplicated, including on a repeated timer and a failure', () => {
  for (const status of ['current', 'old']) {
    const page = buildPage('en', { status, bootstrapElement: true });
    page.tap();
    assert.equal(page.statusCount, 1);
    page.global.kubusPublicTakeover.bootstrapStarted();
    page.advance(8000);
    page.global.kubusPublicTakeover.fail();
    assert.equal(page.statusCount, 1, status);
  }
});

test('EN and SL strings for the created section', () => {
  const sl = buildPage('sl', { status: 'none' });
  sl.tap();
  assert.equal(labelText(sl.message), OPENING.sl);
  assert.equal(sl.refreshButton.textContent, COPY.sl.retry);
  assert.equal(labelText(sl.appLink), COPY.sl.app);
  sl.global.kubusPublicTakeover.fail();
  assert.equal(sl.message.textContent, COPY.sl.failure);

  const en = buildPage('en', { status: 'none' });
  en.tap();
  assert.equal(labelText(en.message), OPENING.en);
  assert.equal(en.refreshButton.textContent, COPY.en.retry);
  assert.equal(labelText(en.appLink), COPY.en.app);
  en.global.kubusPublicTakeover.fail();
  assert.equal(en.message.textContent, COPY.en.failure);
});

test('the copy is the one the gateway emits (static parity)', () => {
  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  // The app link's wordmark is markup in the gateway and two constants in the script (bold italic, contract 1.10).
  const appMarkup = { en: 'Open in art.<strong><em>kubus</em></strong>', sl: 'Odpri v art.<strong><em>kubusu</em></strong>' };
  const appParts = { en: ['Open in art.', 'kubus'], sl: ['Odpri v art.', 'kubusu'] };
  for (const locale of ['en', 'sl']) {
    for (const key of ['loading', 'failure', 'retry']) {
      assert.ok(js.includes(COPY[locale][key]), `takeover script has ${locale} ${key}`);
      assert.ok(php.includes(COPY[locale][key]), `gateway has ${locale} ${key}`);
    }
    assert.ok(php.includes(appMarkup[locale]), `gateway has the ${locale} app label`);
    assert.ok(js.includes(`"${appParts[locale][0]}"`) && js.includes(`"${appParts[locale][1]}"`), `takeover script has the ${locale} app label`);
  }
  assert.doesNotMatch(php, /THE WORLD IS OPENING|SVET UMETNOSTI SE ODPIRA|coming into focus|Go to app/);
  assert.doesNotMatch(js, /coming into focus|Go to app|couldn't open/);
});

// Every shipped web file is scanned, not a hand-picked pair: the capability script once kept the retired copy in a comment.
test('no shipped web file carries the retired app-link copy', () => {
  const webDir = path.join(__dirname, '..', 'web');
  const shipped = fs.readdirSync(webDir).filter((name) => /\.(?:js|php|html)$/.test(name));
  assert.ok(shipped.includes('takeover_capability.js') && shipped.includes('seo-proxy.php'), 'the scan reaches the takeover files');
  for (const name of shipped) {
    const text = fs.readFileSync(path.join(webDir, name), 'utf8');
    assert.doesNotMatch(text, /Go to app|Pojdi v aplikacijo/, `${name} carries the retired app-link copy`);
  }
});

// The gateway and the takeover script must carry the contract strings exactly (6.2 takeover.*), not just contain them:
// `includes` would pass a string that gained a period. The backend's copy is checked by lane B's tests.
test('the gateway and the takeover script carry the contract copy word for word, without trailing punctuation', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  // Gateway: KUBUS_TAKEOVER_COPY holds the en block, then the sl block.
  const phpBlocks = { en: /'en' => \[([^\]]*)\]/.exec(php)[1], sl: /'sl' => \[([^\]]*)\]/.exec(php)[1] };
  // Script: the sl object literal comes before the en one in the copy selection.
  const jsBlocks = [...js.matchAll(/pending: "([^"]*)",\s*failure: "([^"]*)",\s*retry: "([^"]*)"/g)];
  assert.equal(jsBlocks.length, 2, 'the script has one copy block per locale');
  const jsCopy = { sl: jsBlocks[0], en: jsBlocks[1] };
  for (const locale of ['en', 'sl']) {
    const phpValue = (key) => new RegExp(`'${key}' => '([^']*)'`).exec(phpBlocks[locale])[1];
    const expected = { pending: COPY[locale].loading, failure: COPY[locale].failure, retry: COPY[locale].retry };
    assert.equal(phpValue('pending'), expected.pending, `gateway ${locale} pending`);
    assert.equal(phpValue('failure'), expected.failure, `gateway ${locale} failure`);
    assert.equal(phpValue('retry'), expected.retry, `gateway ${locale} retry`);
    assert.equal(jsCopy[locale][1], expected.pending, `script ${locale} pending`);
    assert.equal(jsCopy[locale][2], expected.failure, `script ${locale} failure`);
    assert.equal(jsCopy[locale][3], expected.retry, `script ${locale} retry`);
    for (const value of [expected.failure, expected.retry]) {
      assert.doesNotMatch(value, /[.!?]$/, `${locale} short copy carries no trailing punctuation: ${value}`);
    }
  }
});

test('the takeover script never leaves a failed section without its actions', () => {
  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  assert.doesNotMatch(js, /refreshButton\.hidden/, 'visibility is the section, not the button');
  assert.doesNotMatch(js, /setTimeout\([^)]*,\s*500\)/, 'no 500 ms delay before the loading state');
  assert.match(js, /location\.reload\(\)/);
  assert.match(js, /kubus:public-entity-ready/);
  assert.match(js, /publicDocument\.inert = true/);
  assert.match(js, /getEntriesByType\?\.\("resource"\)/);
});

test('PHP gateway: the host carries data-locale and the section is injected only once', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  assert.match(gateway, /data-entity-path="' \. \$path \. '" data-locale="' \. takeoverEscape\(\$locale\) \. '"><\/div>/);
  assert.match(gateway, /\$needsStatus = stripos\(\$html, 'data-kubus-takeover-status'\) === false;/);
  assert.match(gateway, /if \(\$needsStatus\) \{/);
  assert.match(gateway, /\$html = substr\(\$html, 0, \$insertAt\) \. takeoverStatusMarkup\(\$locale, \(string\) \(\$target\['app'\] \?\? ''\)\) \. substr\(\$html, \$insertAt\);/);
});

test('PHP gateway: the locale comes from the path and is validated to en or sl', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  assert.match(gateway, /'locale' => \$locale,/);
  assert.match(gateway, /if \(!in_array\(\$locale, \['en', 'sl'\], true\)\) \{\s*return null;/);
  assert.match(gateway, /\$locale = \$matches\[1\];/);
});

test('PHP gateway: an existing host passes through unchanged', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  assert.match(gateway, /if \(stripos\(\$html, 'id="flutter-host"'\) !== false \|\| stripos\(\$html, "id='flutter-host'"\) !== false\) \{\s*return \$html;/);
});

test('PHP gateway: the section is placed after the first header, else first in the public document', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  assert.match(gateway, /\$headerEnd = stripos\(\$html, '<\/header>', \$insertAt\);/);
  assert.match(gateway, /\$insertAt = \$headerEnd \+ strlen\('<\/header>'\);/);
});

test('PHP gateway: public entity pages remove the eager main bundle preload', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  const inject = gateway.slice(gateway.indexOf('function injectTakeoverShell'), gateway.indexOf('/**\n * Deployment revision identity'));
  assert.ok(inject.includes('main\\.dart\\.js'), 'the entity shell targets only the Flutter entrypoint');
  assert.match(inject, /rel=.*preload/);
  assert.match(inject, /preg_replace/);
});

test('PHP gateway: the section markup carries the backend contract attributes and the app route', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  const markup = /function takeoverStatusMarkup[\s\S]*?\r?\n}\r?\n/.exec(gateway);
  assert.ok(markup, 'takeoverStatusMarkup exists');
  for (const fragment of [
    'id="flutter-takeover-status"',
    'data-kubus-takeover-status',
    'data-state="pending"',
    'data-kubus-takeover-message role="status" aria-live="polite" aria-atomic="true"',
    'takeover-actions" data-kubus-takeover-actions',
    'data-kubus-takeover-refresh>',
    'data-kubus-takeover-app href="',
    '" rel="nofollow">',
    '" hidden>',
  ]) {
    assert.ok(markup[0].includes(fragment), `markup has ${fragment}`);
  }
});

test('PHP gateway: the status CSS has no reserved height, no visibility hiding, opacity only in keyframes; focus and touch sizes hold', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  const css = /const KUBUS_TAKEOVER_STATUS_CSS = ([\s\S]*?);\r?\n/.exec(gateway);
  assert.ok(css, 'status CSS constant exists');
  const block = css[1];
  assert.doesNotMatch(block, /height:\s*min\(8rem/);
  assert.doesNotMatch(block, /visibility:\s*hidden/);
  assert.doesNotMatch(block.replace(/@keyframes [\w-]+\{[^@]*?\}\}/g, '').replace(/#flutter-takeover-status(\[data-state=failed\])? \.(tg-|ts)[^{]*\{[^}]*\}/g, ''), /opacity/, 'text never gets an opacity; only graphics (.tg-*, .ts) carry one');
  assert.match(block, /#flutter-takeover-status\[hidden\]\{display:none\}/);
  assert.match(block, /outline:3px solid var\(--s-focus\)/);
  assert.match(block, /min-height:2\.75rem/);
  assert.match(block, /\.takeover-actions\{display:none;flex:0 1 auto;align-items:center/);
  assert.match(block, /@media\(max-width:420px\)/);
  assert.match(block, /\[data-paused\] \[data-takeover-mark\]\{animation-play-state:paused!important\}/);
  assert.match(gateway, /KUBUS_TAKEOVER_STATUS_CSS \. '<\/style>'/);
});

test('a page opened in a hidden tab starts paused', () => {
  const page = buildPage('en', { hidden: true });
  assert.equal(page.status.getAttribute('data-paused'), '');
});

test('a hidden tab pauses the section animations, and showing it again resumes them', () => {
  const page = buildPage('en');
  assert.equal(page.status.getAttribute('data-paused'), null);
  page.doc.hidden = true;
  page.fireDocumentEvent('visibilitychange');
  assert.equal(page.status.getAttribute('data-paused'), '');
  page.doc.hidden = false;
  page.fireDocumentEvent('visibilitychange');
  assert.equal(page.status.getAttribute('data-paused'), null);
});

test('Retry is re-enabled after the reset timeout when no reload happened', () => {
  const page = buildPage('en');
  page.tap();
  page.global.kubusPublicTakeover.fail();
  page.refreshButton.click();
  assert.equal(page.refreshButton.disabled, true);
  page.advance(3999);
  assert.equal(page.refreshButton.disabled, true, 'still disabled inside the 4 s window');
  page.advance(1);
  assert.equal(page.refreshButton.disabled, false, 're-enabled at 4 s');
  page.refreshButton.click();
  assert.equal(page.reloadCount, 2, 'a new activation reloads again');
});

test('Retry is re-enabled by pageshow, for a cancelled reload or a back-forward cache restore', () => {
  const page = buildPage('en');
  page.tap();
  page.global.kubusPublicTakeover.fail();
  page.refreshButton.click();
  assert.equal(page.refreshButton.disabled, true);
  page.global.dispatchEvent({ type: 'pageshow', persisted: true });
  assert.equal(page.refreshButton.disabled, false);
  page.refreshButton.click();
  assert.equal(page.reloadCount, 2);
});

test('handoff keeps the section box (visibility only) during the fade, then removes it, one section throughout', () => {
  const page = buildPage('en', { reducedMotion: false, bootstrapElement: true });
  page.tap();
  page.global.kubusPublicTakeover.bootstrapStarted();
  assert.equal(page.statusCount, 1);
  const section = page.status;
  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-active'), true);
  assert.equal(page.classes.has('kubus-takeover-complete'), false, 'the fade is still running');
  assert.equal(page.status, section, 'the section stays in the document during the fade');
  assert.equal(section.style.visibility, 'hidden');
  assert.equal(section.hidden, false, 'no display change, so no layout shift');
  assert.equal(labelText(page.message), OPENING.en, 'the text stays, so a wrapped message keeps its height during the fade');
  assert.equal(page.statusCount, 1);
  page.advance(259);
  assert.equal(page.status, section);
  page.advance(1);
  assert.equal(page.classes.has('kubus-takeover-complete'), true);
  assert.equal(page.status, section, 'still present in the frame where the document becomes hidden: removing it then counts as a layout shift');
  page.advance(79);
  assert.equal(page.status, section);
  page.advance(1);
  assert.equal(page.status, null);
  assert.equal(section.parentNode, null);
  assert.equal(page.statusCount, 0);
});

test('a panel created on tap has one live message and announces opening immediately', () => {
  const page = buildPage('en', { status: 'none', skipInitialTick: true });
  assert.equal(page.status, null, 'the fresh page has no panel at rest');
  page.tap();
  assert.equal(page.statusCount, 1);
  assert.equal(countAll(page.status, '[data-kubus-takeover-message]'), 1);
  page.advance(0);
  assert.equal(labelText(page.message), OPENING.en);
  assert.equal(countAll(page.status, '[data-kubus-takeover-message]'), 1);
});

test('a start failure before the visitor taps never reveals or writes the panel', () => {
  const page = buildPage('en', {
    skipInitialTick: true, bootstrapElement: true, resourceEntries: [bootstrapEntry(0)],
  });
  page.advance(0);
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.status.hidden, true);
  assert.equal(page.message.textContent, COPY.en.loading, 'the authored server message is not changed');
  assert.equal(page.tap().defaultPrevented, false, 'the address on the link is left to the browser');
});

test('PHP gateway: actions use the backend accent token names and a distinct disabled look', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  const css = /const KUBUS_TAKEOVER_STATUS_CSS = ([\s\S]*?);\r?\n/.exec(gateway)[1];
  assert.doesNotMatch(css, /--color-primary|--color-on-primary/);
  assert.match(css, /var\(--color-accent,/);
  assert.match(css, /var\(--color-on-accent,/);
  // The disabled label takes the section's muted token, which follows the colour scheme (contract 1.6): a bare
  // --color-muted with a retired fallback was a light-only grey in dark mode.
  assert.match(css, /#flutter-takeover-status \[data-kubus-takeover-refresh\]:disabled,#flutter-takeover-status \[data-kubus-takeover-app\]\[aria-disabled="true"\]\{border-style:dashed;background:transparent;color:var\(--s-muted\);cursor:not-allowed\}/);
  assert.doesNotMatch(css.replace(/@keyframes [\w-]+\{[^@]*?\}\}/g, '').replace(/#flutter-takeover-status(\[data-state=failed\])? \.(tg-|ts)[^{]*\{[^}]*\}/g, ''), /opacity/);
});

test('the takeover script re-enables Retry on pageshow and removes the section at the end of the fade', () => {
  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  assert.match(js, /globalThis\.addEventListener\("pageshow", enableRetry\)/);
  assert.match(js, /root\.classList\.add\("kubus-takeover-complete"\);[\s\S]*?globalThis\.setTimeout\(removeStatusElement, STATUS_REMOVE_DELAY_MS\);/);
});

// The pre-paint capability handshake (web/takeover_capability.js), loaded from <head> before first paint.
function runCapability({ locale = 'en', main = false, state = 'pending', wasStarted = false, standalone = false } = {}) {
  const doc = new FakeDocument();
  const body = element('body');
  const publicDocument = element('div', { id: 'public-document' });
  publicDocument.appendChild(element('header'));
  const status = backendStatus(locale);
  status.setAttribute('data-state', state);
  publicDocument.appendChild(status);
  body.appendChild(publicDocument);
  doc.head = element('head');
  doc.documentElement.appendChild(doc.head);

  const timers = [];
  const clickHandlers = [];
  let reloads = 0;
  doc.addEventListener = (name, callback) => { if (name === 'click') clickHandlers.push(callback); };
  const pageshow = [];
  const global = {
    document: doc,
    navigator: {},
    sessionStorage: { getItem: () => wasStarted ? '1' : null },
    matchMedia: () => ({ matches: standalone }),
    addEventListener: (name, callback) => { if (name === 'pageshow') pageshow.push(callback); },
    location: { reload: () => { reloads += 1; } },
    setTimeout: (callback, delay) => {
      timers.push({ callback, delay });
      return timers.length;
    },
    clearTimeout: () => {},
  };
  global.window = global;
  if (main) global.kubusPublicTakeover = Object.freeze({});
  global.globalThis = global;
  vm.runInNewContext(fs.readFileSync(CAPABILITY_JS, 'utf8'), global, { filename: CAPABILITY_JS });
  // The script stands in the head: the body, with the status line, is read after it has run.
  doc.documentElement.appendChild(body);

  return {
    status,
    restRule: doc.head.children.map((node) => node.textContent).join(''),
    timers,
    html: doc.documentElement,
    click: (target) => clickHandlers.forEach((handler) => handler({ target })),
    reloads: () => reloads,
    pageshow: () => pageshow.forEach((callback) => callback()),
    fireSafety: () => timers.forEach((timer) => timer.callback()),
  };
}

test('capability: a fresh public visit hides the server panel before paint and arms no delayed UI timer', () => {
  const page = runCapability();
  assert.equal(page.html.classes.has('kubus-takeover-capable'), true);
  assert.equal(page.html.classes.has('kubus-takeover-auto-start'), false);
  assert.equal(page.timers.length, 0, 'there is no timer that can later show a panel');
  assert.equal(page.status.hidden, true);
  assert.equal(page.restRule, '#flutter-takeover-status[hidden][data-state=pending]{display:none!important}',
    'the server CSS cannot paint the pending line at rest');
  assert.equal(page.status.dataset.state, 'pending');
});

for (const locale of ['en', 'sl']) {
  test(`capability: an already-running app session keeps its ${locale} loading panel and failure recovery`, () => {
    const page = runCapability({ locale, wasStarted: true });
    const actions = page.status.querySelector('[data-kubus-takeover-actions]');
    assert.equal(actions.style.display, 'none', 'pending: Retry and the app link are hidden, so the pending panel has no link');
    assert.equal(page.html.classes.has('kubus-takeover-auto-start'), true);
    assert.equal(page.restRule, '', 'the installed or prior app session keeps the line the server style shows');
    assert.equal(page.timers[0].delay, 12000);
    page.fireSafety();
    assert.equal(page.status.dataset.state, 'failed');
    assert.equal(page.status.hidden, false, 'the failed state is visible, not hidden by the pending-only rule');
    assert.notEqual(actions.style.display, 'none', 'failed: the actions group with Retry and the app link is shown');
    assert.equal(page.status.querySelector('[data-kubus-takeover-message]').textContent, COPY[locale].failure);
    assert.equal(page.status.querySelector('[data-kubus-takeover-refresh]').textContent, COPY[locale].retry);
    const app = page.status.querySelector('[data-kubus-takeover-app]');
    assert.equal(app.textContent, COPY[locale].app);
    assert.equal(app.getAttribute('href'), `/map?lang=${locale}`);
  });
}

test('standalone display mode also restores automatic app startup without a stored session marker', () => {
  const page = runCapability({ standalone: true });
  assert.equal(page.html.classes.has('kubus-takeover-auto-start'), true);
  assert.equal(page.restRule, '');
  assert.equal(page.timers.length, 1, 'only the active app start gets its safety timer');
});

test('capability: a running takeover script or active panel is left alone at the automatic-session safety limit', () => {
  const ran = runCapability({ main: true, wasStarted: true });
  ran.fireSafety();
  assert.equal(ran.status.dataset.state, 'pending', 'the running script owns the line');

  const loading = runCapability({ state: 'loading', wasStarted: true });
  loading.fireSafety();
  assert.equal(loading.status.dataset.state, 'failed');
  assert.equal(loading.status.hidden, false, 'a missing takeover script fails visibly during an automatic app reload');
});

test('capability: Retry reloads once even when the takeover script never ran, and steps aside when it did', () => {
  const page = runCapability({ wasStarted: true });
  const retry = page.status.querySelector('[data-kubus-takeover-refresh]');
  page.click(retry);
  assert.equal(page.reloads(), 1);
  assert.equal(retry.disabled, true);
  page.click(retry);
  assert.equal(page.reloads(), 1, 'a second activation does not reload again');
  // A cancelled reload or a back-forward-cache restore re-enables the button, by pageshow or after 4 s.
  page.pageshow();
  assert.equal(retry.disabled, false);
  page.click(retry);
  assert.equal(page.reloads(), 2);
  assert.equal(retry.disabled, true);
  assert.equal(page.timers.some((timer) => timer.delay === 4000), true);
  page.timers.filter((timer) => timer.delay === 4000).forEach((timer) => timer.callback());
  assert.equal(retry.disabled, false);
  const owned = runCapability({ main: true, wasStarted: true });
  owned.click(owned.status.querySelector('[data-kubus-takeover-refresh]'));
  assert.equal(owned.reloads(), 0, 'the takeover script owns the button once it exists');
  const elsewhere = runCapability({ wasStarted: true });
  elsewhere.click(elsewhere.status.querySelector('[data-kubus-takeover-message]'));
  assert.equal(elsewhere.reloads(), 0);
});

test('installed app mode starts with its loading panel and never writes an empty live message', () => {
  const page = buildPage('en', { capable: true, autoStart: true, trackMessageWrites: true, skipInitialTick: true });
  assert.equal(page.classes.has('kubus-takeover-capable'), true);
  assert.equal(page.classes.has('kubus-takeover-auto-start'), true);
  assert.equal(page.status.hidden, false);
  assert.equal(page.status.dataset.state, 'loading');
  assert.equal(page.message.textContent, COPY.en.loading);
  page.advance(0);
  assert.deepEqual(page.textWrites, [], 'the pre-painted message is not rewritten or announced twice');
});

test('a bootstrap failure before a tap stays silent and lets the app link navigate', () => {
  const page = buildPage('sl', {
    capable: true, trackMessageWrites: true, bootstrapElement: true, resourceEntries: [bootstrapEntry(0)],
  });
  assert.equal(page.status.dataset.state, 'pending');
  assert.equal(page.status.hidden, true);
  assert.equal(page.textWrites.length, 0, 'a pre-tap failure writes no live-region text');
  assert.equal(page.tap().defaultPrevented, false, 'the app link owns navigation after a bootstrap failure');
  assert.equal(page.status.hidden, true);
});

test('an active app failure shows Retry and Open in art.kubus, with no empty step', () => {
  const page = buildPage('sl', { capable: true, trackMessageWrites: true, bootstrapElement: true });
  page.tap();
  page.global.kubusPublicTakeover.fail();
  assert.equal(page.status.dataset.state, 'failed');
  assert.equal(page.status.hidden, false);
  assert.equal(page.message.textContent, COPY.sl.failure);
  assert.equal(page.textWrites.includes(''), false);
  assert.equal(page.refreshButton.textContent, COPY.sl.retry);
  assert.equal(page.appLink.textContent, COPY.sl.app);
});

test('a page without pre-paint capability keeps the status hidden during opening and reveals failure in one update', () => {
  const page = buildPage('en', { capable: false, status: 'current', trackMessageWrites: true, skipInitialTick: true });
  assert.equal(page.classes.has('kubus-takeover-capable'), false);
  assert.equal(page.status.hidden, true);
  page.tap();
  assert.equal(page.status.hidden, true, 'opening does not move page content without reserved panel space');
  page.global.kubusPublicTakeover.fail();
  assert.equal(page.status.hidden, false);
  assert.deepEqual(page.textWrites, [COPY.en.failure]);
});

test('PHP gateway: the capability script is emitted once in the head, and the pre-paint rule follows the hidden rule', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  assert.match(gateway, /\$capabilityScript = stripos\(\$html, 'takeover_capability\.js'\) === false/);
  assert.match(gateway, /'<script src="\/takeover_capability\.js"><\/script>'/);
  assert.match(gateway, /preg_replace\('\/<\\\/head>\/i', \$takeoverStyle \. \$capabilityScript \. \$familyAssets \. '<\/head>'/);
  const css = /const KUBUS_TAKEOVER_STATUS_CSS = ([\s\S]*?);\r?\n/.exec(gateway)[1];
  const hiddenRule = css.indexOf('#flutter-takeover-status[hidden]{display:none}');
  const capableRule = css.indexOf('html.kubus-takeover-capable #flutter-takeover-status[hidden][data-state=pending]{display:flex}');
  assert.ok(hiddenRule >= 0, 'hidden rule exists');
  assert.ok(capableRule > hiddenRule, 'capability rule follows the hidden rule');
  assert.doesNotMatch(css.replace(/@keyframes [\w-]+\{[^@]*?\}\}/g, '').replace(/#flutter-takeover-status(\[data-state=failed\])? \.(tg-|ts)[^{]*\{[^}]*\}/g, ''), /opacity|visibility:\s*hidden/);
});

test('PHP gateway: the capability script is added after the early return, so an existing host passes through unchanged', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  const guard = gateway.indexOf("stripos($html, 'id=\"flutter-host\"')");
  const capability = gateway.indexOf('$capabilityScript = stripos');
  assert.ok(guard > 0 && capability > guard, 'the flutter-host guard returns before any injection');
  assert.match(gateway.slice(guard, capability), /return \$html;/);
});

test('a host without data-locale (a backend older than the loading section) takes its locale from the canonical path', () => {
  for (const locale of ['en', 'sl']) {
    const page = buildPage(locale, { status: 'old', noHostLocale: true });
    page.tap();
    page.global.kubusPublicTakeover.bootstrapStarted();
    assert.equal(labelText(page.message), OPENING[locale], `${locale} copy is localized from the path`);
    page.dispatchEntity({ ...exactEntity(locale), locale: locale === 'sl' ? 'en' : 'sl' });
    assert.equal(page.classes.has('kubus-takeover-active'), false, 'a wrong locale never takes over');
    page.dispatchEntity(exactEntity(locale));
    assert.equal(page.classes.has('kubus-takeover-active'), true, `${locale} exact entity takes over`);
    assert.equal(page.marks.includes('public_entity_ready'), true);
  }
});

test('a host with neither data-locale nor a localized canonical path still never takes over', () => {
  const page = buildPage('en', { status: 'old', noHostLocale: true, path: '/artworks/art-1' });
  page.global.kubusPublicTakeover.bootstrapStarted();
  page.global.location.pathname = '/artworks/art-1';
  page.dispatchEntity({ type: 'artwork', id: 'art-1', path: '/artworks/art-1', locale: 'en' });
  assert.equal(page.classes.has('kubus-takeover-active'), false);
});

test('PHP gateway: institution pages reach the renderer and are a takeover target of their own type', () => {
  const gateway = fs.readFileSync(SEO_PROXY, 'utf8');
  const htaccess = fs.readFileSync(path.join(__dirname, '..', 'web', '.htaccess'), 'utf8');

  // Both institution routes reach the renderer (any /en or /sl path does), not the app shell.
  assert.match(htaccess, /RewriteRule \^\(\?:en\|sl\)\/\.\+ seo-proxy\.php \[L,QSA\]/);
  assert.match(gateway, /preg_match\('#\^\/\(\?:en\|sl\)\(\?:\/\.\*\)\?\$#', \$path\) === 1/);

  // The takeover map carries the institution segments in both locales and keeps profiles as profiles.
  assert.doesNotMatch(gateway, /KUBUS_SSR_ONLY_SEGMENTS/);
  const segmentMap = gateway.indexOf('$segments = [');
  const map = gateway.slice(segmentMap, gateway.indexOf('$locale = $matches[1];', segmentMap));
  assert.match(map, /'institutions' => 'institution'/);
  assert.match(map, /'institucije' => 'institution'/);
  assert.match(map, /'profiles' => 'profile'/);
  assert.match(map, /'profili' => 'profile'/);

  // The compact-alias allowlist gained no institution head: institutions have no compact alias.
  const aliasPattern = gateway.match(/'#\^\/\(\?:a\|u\|e\|x[^']*'/)?.[0] ?? '';
  assert.ok(aliasPattern.length > 0);
  assert.doesNotMatch(aliasPattern, /institution/);
});

test('the app deep-link contract routes the institution URLs to the institution screen', () => {
  const read = (...parts) => fs.readFileSync(path.join(__dirname, '..', ...parts), 'utf8');
  const parser = read('lib', 'services', 'share', 'share_deep_link_parser.dart');
  const provider = read('lib', 'providers', 'public_entity_takeover_provider.dart');
  const types = read('lib', 'services', 'share', 'share_types.dart');
  const builder = read('lib', 'services', 'share', 'share_link_builder.dart');
  const navigation = read('lib', 'utils', 'share_deep_link_navigation.dart');
  const screen = read('lib', 'screens', 'web3', 'institution', 'institution_detail_screen.dart');
  // One table holds the words of every kind; the parser reads both languages from it, the builder and the takeover
  // write the path with it.
  assert.match(types, /enum ShareEntityType \{[^}]*institution/);
  assert.match(types, /ShareEntityType\.institution => \('institutions', 'institucije'\)/);
  assert.match(parser, /'en\/\$\{type\.publicWords\.\$1\}': AppRouteIntentType\.values\.byName\(type\.name\)/);
  assert.match(parser, /'sl\/\$\{type\.publicWords\.\$2\}': AppRouteIntentType\.values\.byName\(type\.name\)/);
  assert.match(builder, /target\.type\.publicPath\(/);
  assert.match(provider, /target\.type\.publicPath\(/);
  // The takeover wire type and the institution screen's readiness signal.
  assert.match(provider, /type == ShareEntityType\.nft \? 'collectible' : type\.name/);
  assert.match(navigation, /case ShareEntityType\.institution:/);
  assert.match(screen, /type: ShareEntityType\.institution,/);
  // The profile route stays the only profile-shaped takeover.
  assert.match(types, /ShareEntityType\.profile => \('profiles', 'profili'\)/);
});

// ---------------------------------------------------------------------------------------------------------------
// Part A of 0.8.8.2: the control that enters the app (rulings 52 to 63, the unit list of the scout's 4.5).
// The header control (a.kubus-open) and the status panel's app link start a wish while the app loads; the takeover
// then shows the same entity. A click that is not a plain one, or that comes after a failure, is left to the browser.
// ---------------------------------------------------------------------------------------------------------------

test('ruling 52: one delegated click listener on document, and none on the control itself', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', bootstrapElement: true });
  assert.equal(page.doc.listeners.get('click')?.length, 1, 'one click listener, on the document');
  assert.equal(page.control.listeners.get('click'), undefined, 'the control has no listener of its own');
});

// The wordmark inside a message or a label: the strong > em pairs, as their text. Ruling 59: "kubus" is bold italic.
const wordmarks = (node) => node.children
  .filter((child) => child.localName === 'strong' && child.children.length === 1 && child.children[0].localName === 'em')
  .map((child) => child.children[0].textContent);

for (const locale of ['en', 'sl']) {
  test(`ruling 54, ${locale}: a plain click while loading is default-prevented, records the wish, swaps the label and the panel message, and starts once`, () => {
    const page = buildPage(locale, { control: 'new', status: 'entity', bootstrapElement: true });
    const starts = [];
    const requested = [];
    page.doc.addEventListener('kubus:public-entry-requested', (event) => requested.push(event));
    page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));

    const event = page.control.dispatch('click');
    assert.equal(event.defaultPrevented, true, 'the navigation is prevented');
    assert.equal(page.navigations, 0, 'the handler never navigates itself (no assign, replace, href or open)');
    assert.equal(page.control.getAttribute('data-state'), 'opening');
    assert.equal(labelText(page.control), OPENING[locale], 'the label is the opening text');
    assert.equal(labelText(page.message), OPENING[locale], 'the panel live message carries the same text');
    assert.equal(starts.length, 1, 'the start hook is called once for the wish');
    assert.equal(requested.length, 1, 'the wish is announced on the document');
    assert.equal(page.status.dataset.state, 'opening', 'the takeover state itself does not change');
  });

  test(`ruling 54, ${locale}: a second plain click is ignored for 8 seconds after the wish, then follows the link`, () => {
    const page = buildPage(locale, { control: 'new', status: 'entity', bootstrapElement: true });
    const starts = [];
    page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));
    page.control.dispatch('click');

    page.advance(3000);
    assert.equal(page.control.dispatch('click').defaultPrevented, true, 'inside the window the second click does nothing');
    page.advance(4999);
    assert.equal(page.control.dispatch('click').defaultPrevented, true, 'still inside the window at 7999 ms');
    assert.equal(starts.length, 1, 'a second click starts nothing');

    page.advance(1);
    assert.equal(page.status.dataset.state, 'slow', 'the slow state arrives at 8 s');
    assert.equal(labelText(page.message), OPENING[locale], 'the slow state keeps the opening text after a wish');
    assert.equal(page.control.dispatch('click').defaultPrevented, false, 'after 8 s the click follows the link');
    assert.equal(page.navigations, 0, 'the script itself never navigates; the browser follows the link');
    assert.equal(starts.length, 1);
  });

  test(`ruling 59, ${locale}: the message carries the wordmark in bold italic after a wish, and the 8 s tick neither rewrites nor re-announces it`, () => {
    const page = buildPage(locale, { control: 'new', status: 'entity', bootstrapElement: true, trackMessageWrites: true });
    page.global.kubusPublicTakeover.registerStartNow(() => {});
    page.control.dispatch('click');
    assert.deepEqual(wordmarks(page.message), ['kubus'], 'the message wordmark is bold italic');
    assert.deepEqual(wordmarks(page.control), ['kubus'], 'the label wordmark is bold italic');

    const writes = page.textWrites.length;
    page.advance(8000);
    assert.equal(page.status.dataset.state, 'slow');
    assert.equal(page.textWrites.length, writes, 'the slow tick writes no text: the same sentence is not announced again');
    assert.deepEqual(wordmarks(page.message), ['kubus'], 'the wordmark is still there at 8 s');
    assert.equal(labelText(page.message), OPENING[locale]);
  });
}

test('ruling 54: ctrl, meta, shift, alt, a middle button, target other than self and an already prevented event are never intercepted', () => {
  const cases = [
    { name: 'ctrl', init: { ctrlKey: true } },
    { name: 'meta', init: { metaKey: true } },
    { name: 'shift', init: { shiftKey: true } },
    { name: 'alt', init: { altKey: true } },
    { name: 'middle button', init: { button: 1 } },
    { name: 'already prevented', init: { defaultPrevented: true } },
    { name: 'target=_blank', init: {}, target: '_blank' },
  ];
  for (const { name, init, target } of cases) {
    const page = buildPage('en', { control: 'new', status: 'entity', bootstrapElement: true });
    const starts = [];
    page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));
    if (target) page.control.setAttribute('target', target);
    let prevented = 0;
    page.control.dispatch('click', { ...init, preventDefault: () => { prevented += 1; } });
    assert.equal(prevented, 0, `${name}: the browser keeps its own click`);
    assert.equal(starts.length, 0, `${name}: no wish`);
    assert.equal(page.control.getAttribute('data-state'), null, `${name}: no opening state`);
    assert.equal(labelText(page.control), COPY.en.app, `${name}: the label is unchanged`);
  }
});

test('ruling 54: a click in the failed state is not intercepted', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', bootstrapElement: true });
  const starts = [];
  page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));
  page.global.kubusPublicTakeover.fail();
  let prevented = 0;
  page.control.dispatch('click', { preventDefault: () => { prevented += 1; } });
  assert.equal(prevented, 0, 'failed: the link is an ordinary link');
  assert.equal(starts.length, 0);
  assert.equal(page.reloadCount, 0, 'no automatic navigation or reload after a failure');
  assert.equal(page.control.getAttribute('href'), APP_ADDRESS.en, 'the header link keeps its address');
});

test('ruling 54: failure after a wish restores the original child nodes and removes the state', () => {
  const page = buildPage('sl', { control: 'new', status: 'entity', bootstrapElement: true });
  const original = [...page.control.childNodes];
  page.control.dispatch('click');
  assert.notEqual(page.control.childNodes[0], original[0], 'the label was swapped');

  page.global.kubusPublicTakeover.fail();
  assert.equal(page.control.childNodes.length, original.length);
  original.forEach((node, index) => {
    assert.equal(page.control.childNodes[index], node, 'the original node is restored, not a rebuilt copy');
  });
  assert.equal(page.control.getAttribute('data-state'), null, 'the opening state is removed');
  assert.equal(labelText(page.control), COPY.sl.app);
  assert.equal(page.message.textContent, COPY.sl.failure, 'the panel shows the failure text');
  assert.equal(page.control.getAttribute('href'), APP_ADDRESS.sl);

  let prevented = 0;
  page.control.dispatch('click', { preventDefault: () => { prevented += 1; } });
  assert.equal(prevented, 0, 'the wish is dropped: a later click is an ordinary link');
});

test('ruling 62: ready after a wish activates, moves focus into the host when the host takes it, and does not navigate', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', bootstrapElement: true, hostFocusTarget: true });
  const starts = [];
  page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));
  page.doc.activeElement = page.control;
  const event = page.control.dispatch('click');
  assert.equal(event.defaultPrevented, true);

  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-active'), true, 'the hand-over happens');
  assert.equal(page.navigations, 0, 'the hand-over does not navigate');
  const appFocus = page.host.querySelector('[tabindex]');
  assert.equal(page.doc.activeElement, appFocus, 'focus moved into the app host');
  assert.equal(page.host.getAttribute('tabindex'), null, 'the script adds no tabindex to the host');
  assert.equal(appFocus.getAttribute('tabindex'), '0', 'the app element keeps its own tabindex');
});

test('ruling 62: when the host does not take focus, focus stays where the hand-over leaves it', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', bootstrapElement: true });
  page.doc.activeElement = page.control;
  page.control.dispatch('click');
  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-active'), true);
  // The hand-over makes the SSR document inert, so the browser drops the control's focus and focus is at the body (null
  // here). Nothing in the host takes focus, so the script moves none into it.
  assert.equal(page.doc.activeElement, null, 'the control lost focus with its inert document; focus is not moved into the host');
  assert.equal(page.host.getAttribute('tabindex'), null);
});

test('ruling 54: a click during the fade after ready is swallowed, and the fade still completes', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', bootstrapElement: true, reducedMotion: false });
  page.tap();
  page.dispatchEntity(exactEntity('en'));
  assert.equal(page.classes.has('kubus-takeover-complete'), false, 'the fade is running');
  let prevented = 0;
  page.control.dispatch('click', { preventDefault: () => { prevented += 1; } });
  assert.equal(prevented, 1, 'the click during the fade is swallowed');
  page.advance(260);
  assert.equal(page.classes.has('kubus-takeover-complete'), true, 'the hand-over still completes');
});

test('ruling 63: an exception inside the handler leaves the event unprevented, and never escapes the listener', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', bootstrapElement: true });
  page.global.kubusPublicTakeover.registerStartNow(() => { throw new Error('start failed'); });
  let prevented = 0;
  assert.doesNotThrow(() => page.control.dispatch('click', { preventDefault: () => { prevented += 1; } }));
  assert.equal(prevented, 0, 'the browser keeps its own navigation');
});

// Ruling 60, mixed versions: the new script with the markup from before (no data-kubus-open, no data-opening-text,
// the /map?lang link) still works, with the built-in copy chosen by the document language.
for (const locale of ['en', 'sl']) {
  test(`ruling 60: old markup, ${locale}: the wish uses the built-in opening copy, and the script leaves the control's own /map link as it is`, () => {
    const page = buildPage(locale, { control: 'old', status: 'current', bootstrapElement: true });
    const original = [...page.control.childNodes];
    const starts = [];
    page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));

    const event = page.control.dispatch('click');
    assert.equal(event.defaultPrevented, true, 'a plain click on the old markup is still a wish');
    assert.equal(labelText(page.control), OPENING[locale], 'built-in copy, chosen by the document language');
    assert.equal(labelText(page.message), OPENING[locale]);
    assert.equal(page.control.getAttribute('href'), `/map?lang=${locale}`, 'the script never rewrites the control href');
    assert.equal(page.navigations, 0);
    assert.equal(starts.length, 1);

    page.global.kubusPublicTakeover.fail();
    original.forEach((node, index) => assert.equal(page.control.childNodes[index], node));
    assert.equal(page.control.getAttribute('href'), `/map?lang=${locale}`, 'after a failure the control is its own /map link, an ordinary link');
  });
}

// Ruling 54 and 60: a wish recorded before flutter_bootstrap.js registers its start is owed to the hook, which runs once when
// it registers. A later registration is not called for a wish that was already served.
test('ruling 60: a wish recorded before the start hook registers is owed to it: the hook runs once, and a later hook is not called', () => {
  const page = buildPage('en', { control: 'new', status: 'entity', bootstrapElement: true });
  page.control.dispatch('click');
  assert.equal(page.control.getAttribute('data-state'), 'opening', 'the wish is recorded before any hook exists');

  const starts = [];
  page.global.kubusPublicTakeover.registerStartNow(() => starts.push('start'));
  assert.equal(starts.length, 1, 'the owed start runs when the hook registers');

  const later = [];
  page.global.kubusPublicTakeover.registerStartNow(() => later.push('later'));
  assert.equal(later.length, 0, 'a hook registered after the wish is not called for it');
  assert.equal(starts.length, 1, 'the start still ran once');
});

test('ruling 63 and 59: the script never writes markup from attribute text, and the wish hook is part of the interface', () => {
  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  assert.doesNotMatch(js, /innerHTML|insertAdjacentHTML|outerHTML/, 'the label is built from text and element nodes');
  assert.match(js, /registerStartNow/, 'ruling 60: the start-now hook is exposed');
  assert.match(js, /kubus:public-entry-requested/, 'ruling 60: the wish event is dispatched on document');
  assert.match(js, /\.closest\("a"\)/, 'the delegated listener finds the link from the event target');
});

test('ruling 59 and 64: the opening copy is the same in the script and in the gateway, EN and SL', () => {
  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  for (const locale of ['en', 'sl']) {
    assert.ok(js.includes(`"${OPENING[locale]}"`), `takeover script has the ${locale} opening text`);
    assert.ok(php.includes(`'${OPENING[locale]}'`), `gateway has the ${locale} opening text`);
  }
});

test('ruling 55 and 64: the gateway panel link is the entity app address with rel="nofollow", and data-app-href carries it', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const markup = /function takeoverStatusMarkup[\s\S]*?\r?\n}\r?\n/.exec(php);
  assert.ok(markup, 'takeoverStatusMarkup exists');
  assert.doesNotMatch(markup[0], /\/map\?lang=/, 'the panel no longer points at the map');
  assert.match(markup[0], /' data-app-href="' \. \$href \. '" hidden>'/);
  assert.match(markup[0], /data-kubus-takeover-app href="' \. \$href \. '" rel="nofollow">/);
  assert.match(markup[0], /data-opening-text="' \. takeoverEscape\(\$copy\['opening'\]\) \. '"/);
  assert.match(php, /'app' => '\/app\/' \. \$locale \. '\/' \. \$segment \. '\/' \. strtr\(rawurlencode\(trim\(\$id\)\)/, 'the target carries the entity address, encoded as the backend encodes it');
});

// ---------------------------------------------------------------------------------------------------------------
// 0.8.8.2 part A, review round: the backend's markup as a committed snapshot (test/fixtures/backend-takeover-markup.json,
// written by scripts/sync_takeover_markup.mjs from the backend commit it names, never edited by hand) and the parity checks
// against it (rulings 55, 59, 64, 68).
// ---------------------------------------------------------------------------------------------------------------

const BACKEND = JSON.parse(fs.readFileSync(path.join(__dirname, 'fixtures', 'backend-takeover-markup.json'), 'utf8'));

// The snapshot names the backend commit it was rendered at, inside the file, and the committed generator that wrote it.
test('the backend markup snapshot records its backend commit and the committed generator that wrote it', () => {
  assert.match(BACKEND.commit, /^[0-9a-f]{40}$/, 'the backend commit is recorded inside the file');
  assert.equal(BACKEND.generatedBy, 'scripts/sync_takeover_markup.mjs');
  assert.ok(fs.existsSync(path.join(__dirname, '..', 'scripts', 'sync_takeover_markup.mjs')), 'the generator is committed');
});

// The attribute names of an element's opening tag, in order. A quoted value is consumed by its own match, so a space
// inside a value is never read as a name.
const openingTagNames = (html) => {
  const tag = html.slice(0, html.indexOf('>') + 1);
  return [...tag.matchAll(/\s([\w-]+)(?:="[^"]*")?/g)].map((match) => match[1]);
};
// The attribute values of an opening tag, with HTML entities decoded (the backend and the gateway encode ' as &#39;; &#039; is
// read too, for any writer that still uses it).
const decodeEntities = (text) => text
  .replace(/&#0?39;/g, "'")
  .replace(/&quot;/g, '"')
  .replace(/&lt;/g, '<')
  .replace(/&gt;/g, '>')
  .replace(/&amp;/g, '&');
const openingTagValues = (html) => {
  const tag = html.slice(0, html.indexOf('>') + 1);
  const values = {};
  for (const match of tag.matchAll(/\s([\w-]+)="([^"]*)"/g)) values[match[1]] = decodeEntities(match[2]);
  return values;
};
const phpCopyBlocks = (php) => ({ en: /'en' => \[([^\]]*)\]/.exec(php)[1], sl: /'sl' => \[([^\]]*)\]/.exec(php)[1] });
const phpCopyValue = (block, key) => decodeEntities(new RegExp(`'${key}' => '([^']*)'`).exec(block)[1]);

test('ruling 68: the header control fixture has the backend header link attributes, in the backend order', () => {
  for (const locale of ['en', 'sl']) {
    assert.deepEqual(
      [...headerControl(locale, 'new').attributes.keys()],
      openingTagNames(BACKEND[locale].headerControl),
      `${locale}: the fixture is the backend's a.kubus-open`,
    );
  }
});

test('ruling 59 and 64: the gateway copy, the script copy and the app markup equal the backend snapshot, EN and SL', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  const blocks = phpCopyBlocks(php);
  for (const locale of ['en', 'sl']) {
    const backend = openingTagValues(BACKEND[locale].panel);
    assert.equal(phpCopyValue(blocks[locale], 'pending'), backend['data-loading-text'], `gateway ${locale} pending`);
    assert.equal(phpCopyValue(blocks[locale], 'failure'), backend['data-failure-text'], `gateway ${locale} failure`);
    assert.equal(phpCopyValue(blocks[locale], 'retry'), backend['data-refresh-label'], `gateway ${locale} retry`);
    assert.equal(phpCopyValue(blocks[locale], 'opening'), backend['data-opening-text'], `gateway ${locale} opening`);

    const inner = /<a data-kubus-takeover-app [^>]*>([\s\S]*?)<\/a>/.exec(BACKEND[locale].panel)[1];
    assert.equal(phpCopyValue(blocks[locale], 'app'), inner, `gateway ${locale} app markup`);
  }
  // The script's copy objects: the sl literal comes first in the copy selection, then the en literal (as test 977 reads them).
  const scriptOpenings = [...js.matchAll(/opening: "([^"]*)"/g)].map((match) => match[1]);
  assert.deepEqual(scriptOpenings, [
    openingTagValues(BACKEND.sl.panel)['data-opening-text'],
    openingTagValues(BACKEND.en.panel)['data-opening-text'],
  ], 'the script carries the backend opening text, sl then en');
});

test('ruling 64: the gateway and the script list the panel attributes in the backend order', () => {
  const backendOrder = openingTagNames(BACKEND.en.panel);
  assert.deepEqual(backendOrder, [
    'id', 'data-kubus-takeover-status', 'data-state', 'data-locale', 'data-loading-text', 'data-failure-text',
    'data-refresh-label', 'data-opening-text', 'data-app-href', 'hidden',
  ], 'the snapshot itself is the backend order');

  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const phpFn = /function takeoverStatusMarkup[\s\S]*?\r?\n}\r?\n/.exec(php)[0];
  const phpNeedles = ['id="flutter', 'data-kubus-takeover-status', 'data-state=', 'data-locale=', 'data-loading-text=',
    'data-failure-text=', 'data-refresh-label=', 'data-opening-text=', 'data-app-href=', 'hidden>'];
  const phpPositions = phpNeedles.map((needle) => phpFn.indexOf(needle));
  assert.ok(phpPositions.every((index) => index > 0), 'every attribute is in the gateway markup');
  assert.deepEqual(phpPositions, [...phpPositions].sort((x, y) => x - y), 'the gateway writes them in the backend order');

  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  const createFn = /const createStatusElement = \(\) => \{[\s\S]*?\n  \};/.exec(js)[0];
  const scriptNames = ['"id"', '"data-kubus-takeover-status"', '"data-state"', '"data-locale"', '"data-loading-text"',
    '"data-failure-text"', '"data-refresh-label"', '"data-opening-text"', '"data-app-href"', '"hidden"'];
  const scriptPositions = scriptNames.map((needle) => createFn.indexOf(needle));
  assert.ok(scriptPositions.every((index) => index > 0), 'every attribute is set by the script');
  assert.deepEqual(scriptPositions, [...scriptPositions].sort((x, y) => x - y), 'the script sets them in the backend order');
});

test('ruling 55 and 64: the gateway app-address expression trims the id and restores the five characters the backend keeps (the byte check is in the gateway test)', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  assert.match(
    php,
    /strtr\(rawurlencode\(trim\(\$id\)\), \['%21' => '!', '%27' => "'", '%28' => '\(', '%29' => '\)', '%2A' => '\*'\]\)/,
    'the app address encodes the trimmed id and restores the five characters encodeURIComponent leaves alone',
  );
  // The backend's own address for the apostrophe id, from the snapshot: the characters are not percent-encoded.
  assert.equal(BACKEND.en.appHref, "/app/en/artworks/a'b(1)!*");
  assert.equal(BACKEND.id, "a'b(1)!*");
});

test('ruling 55 and 68: the header and panel links are real anchors with an href, and the pending panel has no script-only control', () => {
  const php = fs.readFileSync(SEO_PROXY, 'utf8');
  const js = fs.readFileSync(TAKEOVER_JS, 'utf8');
  const fn = /function takeoverStatusMarkup[\s\S]*?\r?\n}\r?\n/.exec(php)[0];
  const inject = /function injectTakeoverShell[\s\S]*?\r?\n}\r?\n/.exec(php)[0];

  // The panel's app link: a real anchor with href and nofollow, not a button and not a role="link".
  assert.match(fn, /'<a data-kubus-takeover-app href="' \. \$href \. '" rel="nofollow">'/, 'the panel app link is an anchor with href');
  assert.equal((fn.match(/<button/g) || []).length, 1, 'the only button is Retry');
  assert.doesNotMatch(fn, /role="link"|javascript:|<button[^>]*>[^<]*<a\b/, 'no button around a link, no script link');
  // The actions group is hidden inline and the section is emitted hidden: the pending panel shows no link without the script.
  assert.match(fn, /data-kubus-takeover-actions style="display:none"/);
  assert.match(fn, /' data-app-href="' \. \$href \. '" hidden>'/);
  // Both scripts the takeover needs are emitted with defer.
  assert.match(inject, /<script src="\/public_flutter_takeover\.js" defer><\/script>/);
  assert.match(inject, /<script src="\/flutter_bootstrap\.js" defer><\/script>/);

  // The backend's header link and panel link are real anchors too (the snapshot is the backend's output).
  assert.match(BACKEND.en.headerControl, /^<a class="kubus-open" href="\/app\/en\/artworks\/[^"]*" data-kubus-open rel="nofollow">/);
  assert.equal((BACKEND.en.panel.match(/<button/g) || []).length, 1);
  assert.match(BACKEND.en.panel, /<a data-kubus-takeover-app href="[^"]*" rel="nofollow">/);

  // The script builds its app link as an anchor and never as a script link.
  assert.match(js, /app = document\.createElement\("a"\);/);
  assert.doesNotMatch(js, /javascript:|setAttribute\("role", "link"\)/);
});
