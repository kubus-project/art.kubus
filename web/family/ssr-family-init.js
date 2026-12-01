import { attach, attachHeader } from './kubus-squares.js';

const squareHosts = new Map();
const gatheredStates = new WeakMap();

function visible(element) {
  if (!element.isConnected || element.closest('[data-paused]')) return false;
  const style = window.getComputedStyle(element);
  return style.display !== 'none' && style.visibility !== 'hidden' && element.getClientRects().length > 0;
}

function syncTakeoverMark(mark) {
  const status = mark.closest('#flutter-takeover-status, [data-kubus-takeover-status]');
  if (!status || !visible(mark)) {
    gatheredStates.delete(mark);
    return;
  }
  const state = status.getAttribute('data-state');
  if (!['loading', 'slow'].includes(state)) {
    gatheredStates.delete(mark);
    return;
  }
  if (gatheredStates.has(mark)) return;
  const handle = squareHosts.get(mark);
  if (!handle) return;
  gatheredStates.set(mark, true);
  handle.gather();
}

function start() {
  for (const host of document.querySelectorAll('[data-kubus-squares]')) {
    const handle = attach(host, {
      key: host.getAttribute('data-member') || undefined,
      solid: host.hasAttribute('data-solid'),
      current: host.getAttribute('aria-current') === 'page',
    });
    squareHosts.set(host, handle);
  }

  for (const header of document.querySelectorAll('[data-kubus-header]')) attachHeader(header);

  const marks = [...document.querySelectorAll('[data-takeover-mark]')];
  if (!marks.length) return;
  const observer = new MutationObserver(() => marks.forEach(syncTakeoverMark));
  for (const status of new Set(marks.map((mark) => mark.closest('#flutter-takeover-status, [data-kubus-takeover-status]')).filter(Boolean))) {
    observer.observe(status, { attributes: true, attributeFilter: ['data-state', 'data-paused', 'hidden'], subtree: true });
  }
  marks.forEach(syncTakeoverMark);
}

if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start, { once: true });
else start();
