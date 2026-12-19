// Web launch screen hand-off. index.html draws the DZEROTH mark on Deep Navy
// (#dz-splash) before any script runs; this removes it once Flutter has drawn
// its first frame (the Flutter SplashScreen, which shows the same mark at the
// same size and position), so the switch has no colour jump or blink.
// External file, not inline: the hosting CSP pins inline script hashes.
(function () {
  'use strict';
  function remove() {
    var el = document.getElementById('dz-splash');
    if (!el) return;
    var reduce = window.matchMedia &&
      window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (reduce) {
      el.remove();
      return;
    }
    el.classList.add('dz-splash--done');
    el.addEventListener('transitionend', function () { el.remove(); }, { once: true });
    // In case transitionend never fires (background tab).
    setTimeout(function () { if (el.isConnected) el.remove(); }, 600);
  }
  if (document.querySelector('flutter-view, flt-glass-pane')) {
    remove();
    return;
  }
  window.addEventListener('flutter-first-frame', remove, { once: true });
})();
