import { attach, attachHeader } from './kubus-squares.js';
import './app-cursor.js';

const squareHosts = new Map();
const gatheredStates = new WeakMap();

function visible(element) {
  if (!element.isConnected || element.closest('[data-paused]')) return false;
  return rendered(element);
}

function rendered(element) {
  if (!element.isConnected) return false;
  const style = window.getComputedStyle(element);
  return style.display !== 'none' && style.visibility !== 'hidden' && element.getClientRects().length > 0;
}

function syncTakeoverBandHeight(status, borderBoxSize) {
  const documentShell = status.closest('#public-document');
  if (!documentShell) return;
  if (!rendered(status)) {
    documentShell.style.removeProperty('--kubus-takeover-band-height');
    return;
  }
  const box = Array.isArray(borderBoxSize) ? borderBoxSize[0] : borderBoxSize;
  const height = box?.blockSize ?? status.getBoundingClientRect().height;
  if (Number.isFinite(height) && height > 0) {
    documentShell.style.setProperty('--kubus-takeover-band-height', `${height}px`);
  } else {
    documentShell.style.removeProperty('--kubus-takeover-band-height');
  }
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
  // Handoff SSR ruling 89: gather runs in every motion setting; hidden-tab data-paused remains the control.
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

  const marks = [...document.querySelectorAll('[data-takeover-mark][data-kubus-squares][data-member="app"][data-solid]')];
  if (!marks.length) return;
  const statuses = new Set(marks.map((mark) => mark.closest('#flutter-takeover-status, [data-kubus-takeover-status]')).filter(Boolean));
  const observer = new MutationObserver(() => {
    marks.forEach(syncTakeoverMark);
    statuses.forEach((status) => syncTakeoverBandHeight(status));
  });
  const resizeObserver = new ResizeObserver((entries) => {
    for (const entry of entries) syncTakeoverBandHeight(entry.target, entry.borderBoxSize);
  });
  for (const status of statuses) {
    observer.observe(status, { attributes: true, attributeFilter: ['data-state', 'data-paused', 'hidden'], subtree: true });
    resizeObserver.observe(status, { box: 'border-box' });
    syncTakeoverBandHeight(status);
  }
  marks.forEach(syncTakeoverMark);
}

if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start, { once: true });
else start();
