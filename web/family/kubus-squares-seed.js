/*
 * kubus-squares-seed.js: the visit's seed for the square titles (family ruling 88). A classic script, not a module: it
 * must run before the first paint, so it is loaded in the head, from the site's own origin, as a plain synchronous script:
 *   <script src="/family/kubus-squares-seed.js"></script>
 * It writes data-kubus-seed="0", "1" or "2" on <html>. kubus-squares.css maps that seed and each title's slot to its
 * orientation (down, up or flat), so nothing is drawn here and nothing moves: every square title reserves the box of its
 * tallest allowed orientation. The seed is never the previous visit's where storage allows (the last value is kept in
 * localStorage). Without this script the attribute is absent and every square title is down.
 */
(function () {
  'use strict';
  var KEY = 'kubus-squares.seed';
  var SEEDS = ['0', '1', '2'];
  var last = null;
  try {
    last = window.localStorage.getItem(KEY);
  } catch (e) {
    last = null;
  }
  var pool = SEEDS.filter(function (s) { return s !== last; });
  if (pool.length === 0) pool = SEEDS;
  var pick = pool[Math.floor(Math.random() * pool.length)];
  try {
    window.localStorage.setItem(KEY, pick);
  } catch (e) {
    // storage blocked: nothing to remember, any seed may come up
  }
  document.documentElement.setAttribute('data-kubus-seed', pick);
})();
