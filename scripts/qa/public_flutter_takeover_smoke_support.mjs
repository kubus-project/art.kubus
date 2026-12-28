export function parseTakeoverEventDetail(detail) {
  if (typeof detail !== 'string') return detail;
  try {
    return JSON.parse(detail);
  } catch {
    return null;
  }
}

export const productionGuestRestoreUrl =
  'https://api.kubus.site/api/auth/browser-session/restore';

export function isExpectedGuestRestore({ url, status, method, errorCode }) {
  return url === productionGuestRestoreUrl
    && method === 'POST'
    && status === 401
    && errorCode === 'BROWSER_SESSION_INVALID';
}

export function isGuestRestoreConsoleError({ text, url }, expectedRestoreCount) {
  return expectedRestoreCount > 0
    && url === productionGuestRestoreUrl
    && /^Failed to load resource: the server responded with a status of 401 \([^)]*\)$/.test(text);
}

export function isAbort(errorText) {
  return /abort|cancel/i.test(errorText || '');
}

// The app's HTTP library closes the reader after every answer. Chromium then sometimes
// reports an answer that was read to the end as aborted. Such a report is set aside only
// when every request for that address was read to its end, so none of them can have been cut off.
export function withoutFullyReadAnswers(failedRequests, requestedUrls, readToEnd) {
  const count = (list, url) => list.filter((entry) => entry === url).length;
  return failedRequests.filter(({ url, error }) => !isAbort(error)
    || count(readToEnd, url) === 0
    || count(readToEnd, url) < count(requestedUrls, url));
}

// Runs in the page before the app: notes the address of every good answer whose body was read to its end.
export function recordFullyReadAnswers() {
  const read = [];
  const urls = new WeakMap(); // by body, so an answer is noted once, or never after a cancel
  const bodies = new WeakMap(); // by reader
  globalThis.__kubusFullyReadAnswers = read;
  const nativeFetch = globalThis.fetch;
  globalThis.fetch = async function fetch(...args) {
    const response = await Reflect.apply(nativeFetch, this, args);
    if (response.ok && response.body) urls.set(response.body, response.url);
    return response;
  };
  const nativeGetReader = ReadableStream.prototype.getReader;
  ReadableStream.prototype.getReader = function getReader(...args) {
    const reader = Reflect.apply(nativeGetReader, this, args);
    bodies.set(reader, this);
    return reader;
  };
  const nativeRead = ReadableStreamDefaultReader.prototype.read;
  ReadableStreamDefaultReader.prototype.read = async function readChunk(...args) {
    const chunk = await Reflect.apply(nativeRead, this, args);
    const body = bodies.get(this);
    if (chunk.done && urls.has(body)) {
      read.push(urls.get(body));
      urls.delete(body);
    }
    return chunk;
  };
  // A read still waiting when the app cancels also ends with done, but that answer was cut off.
  const nativeCancel = ReadableStreamDefaultReader.prototype.cancel;
  ReadableStreamDefaultReader.prototype.cancel = function cancel(...args) {
    urls.delete(bodies.get(this));
    return Reflect.apply(nativeCancel, this, args);
  };
}
