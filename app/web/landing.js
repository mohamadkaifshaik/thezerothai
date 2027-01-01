(function () {
  'use strict';

  var reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  var yearEl = document.getElementById('year');
  if (yearEl) yearEl.textContent = String(new Date().getFullYear());

  // ---- Mobile menu ----
  var menuBtn = document.getElementById('menu-toggle');
  var drawer = document.getElementById('mobile-menu');
  function setMenu(open) {
    if (!menuBtn || !drawer) return;
    drawer.hidden = !open;
    menuBtn.setAttribute('aria-expanded', String(open));
  }
  if (menuBtn && drawer) {
    menuBtn.addEventListener('click', function () { setMenu(drawer.hidden); });
    drawer.addEventListener('click', function (e) { if (e.target.closest('a')) setMenu(false); });
    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && !drawer.hidden) { setMenu(false); menuBtn.focus(); }
    });
    window.matchMedia('(min-width: 861px)').addEventListener('change', function (m) { if (m.matches) setMenu(false); });
  }

  // ---- Plans board: sample plans by day and activity ----
  var plans = Array.prototype.slice.call(document.querySelectorAll('.plan'));
  var none = document.getElementById('board-none');
  var count = document.getElementById('board-count');
  var picked = { day: 'tonight', activity: '' };
  function showPlans() {
    var shown = 0;
    plans.forEach(function (p) {
      var fits = p.getAttribute('data-day') === picked.day && (!picked.activity || p.getAttribute('data-activity') === picked.activity);
      p.hidden = !fits;
      p.open = false;
      if (fits) shown += 1;
    });
    none.hidden = shown > 0;
    count.textContent = shown === 1 ? '1 sample plan' : shown + ' sample plans';
  }
  ['day', 'activity'].forEach(function (key) {
    var btns = document.querySelectorAll('.chip[data-' + key + ']');
    btns.forEach(function (b) {
      b.addEventListener('click', function () {
        btns.forEach(function (x) { x.setAttribute('aria-pressed', String(x === b)); });
        picked[key] = b.getAttribute('data-' + key);
        showPlans();
      });
    });
  });
  // One plan is open at a time. A key press on a summary is a click too.
  plans.forEach(function (p) {
    p.querySelector('summary').addEventListener('click', function () {
      plans.forEach(function (x) { if (x !== p) x.open = false; });
    });
  });

  // ---- Waitlist ----
  var form = document.getElementById('waitlist-form');
  var emailIn = document.getElementById('wl-email');
  var emailErr = document.getElementById('wl-email-error');
  var alertEl = document.getElementById('wl-alert');
  var submitBtn = document.getElementById('wl-submit');
  var sourceIn = document.getElementById('wl-source');
  var hpIn = document.getElementById('wl-website');
  var done = document.getElementById('wl-done');
  var doneTitle = document.getElementById('wl-done-title');
  var doneText = document.getElementById('wl-done-text');
  var againBtn = document.getElementById('wl-again');
  var card = document.querySelector('.waitlist-card');
  var EMAIL_RE = /^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$/;
  var PLATFORM_NAMES = { android: 'the Android app', ios: 'the iPhone app' };

  function setPlatform(p) {
    var r = document.getElementById(p === 'android' ? 'wl-android' : p === 'ios' ? 'wl-ios' : 'wl-both');
    if (r) r.checked = true;
  }
  function selectedPlatform() {
    var r = form && form.querySelector('input[name="platform"]:checked');
    return r ? r.value : 'both';
  }

  // Store badges and waitlist links: scroll to the form, preselect the platform, focus the email field.
  document.addEventListener('click', function (e) {
    var a = e.target.closest('a[href="#waitlist"], a[href="#waitlist-form"]');
    if (!a || !form) return;
    e.preventDefault();
    var platform = a.getAttribute('data-platform');
    if (platform) setPlatform(platform);
    if (sourceIn) sourceIn.value = a.getAttribute('data-source') || 'download';
    if (done && !done.hidden) showForm();
    // On wide screens the section and the form fit together; on phones bring the form itself into view.
    var narrow = window.matchMedia('(max-width: 1040px)').matches;
    var target = narrow && card ? card : document.getElementById('waitlist');
    target.scrollIntoView({ behavior: reducedMotion ? 'auto' : 'smooth', block: narrow ? 'center' : 'start' });
    if (history.replaceState) history.replaceState(null, '', '#waitlist');
    window.setTimeout(function () {
      if (emailIn) emailIn.focus({ preventScroll: true });
    }, reducedMotion ? 0 : 450);
  });

  function setEmailError(msg) {
    if (!emailErr || !emailIn) return;
    emailErr.textContent = msg || '';
    if (msg) emailIn.setAttribute('aria-invalid', 'true');
    else emailIn.removeAttribute('aria-invalid');
  }
  function setBusy(busy) {
    if (!submitBtn) return;
    submitBtn.disabled = busy;
    submitBtn.setAttribute('aria-busy', String(busy));
    submitBtn.querySelector('.btn-label').textContent = busy ? 'Joining…' : 'Join the waitlist';
  }
  function showDone(platform) {
    doneTitle.textContent = "You're on the list.";
    doneText.textContent = platform === 'android' || platform === 'ios'
      ? 'We will email you once when ' + PLATFORM_NAMES[platform] + ' launches.'
      : 'We will email you once when the Android app launches, and once for the iPhone app.';
    form.hidden = true;
    done.hidden = false;
    done.focus();
  }
  function showForm() {
    form.reset();
    setEmailError('');
    alertEl.textContent = '';
    done.hidden = true;
    form.hidden = false;
  }
  if (againBtn) againBtn.addEventListener('click', function () { showForm(); emailIn.focus(); });

  if (emailIn) {
    emailIn.addEventListener('input', function () { if (emailIn.getAttribute('aria-invalid')) setEmailError(''); });
  }

  if (form) {
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      alertEl.textContent = '';
      var email = (emailIn.value || '').trim();
      if (!email) { setEmailError('Enter your email address.'); emailIn.focus(); return; }
      if (email.length > 254 || !EMAIL_RE.test(email)) { setEmailError('Enter an email address like name@example.com.'); emailIn.focus(); return; }
      setEmailError('');
      setBusy(true);

      var controller = 'AbortController' in window ? new AbortController() : null;
      var timer = controller ? window.setTimeout(function () { controller.abort(); }, 15000) : null;
      fetch('/api/waitlist', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'same-origin',
        signal: controller ? controller.signal : undefined,
        body: JSON.stringify({ email: email, platform: selectedPlatform(), source: sourceIn ? sourceIn.value : 'download', website: hpIn ? hpIn.value : '' })
      }).then(function (res) {
        return res.json().catch(function () { return {}; }).then(function (body) { return { res: res, body: body }; });
      }).then(function (r) {
        var status = r.body && r.body.status;
        if (r.res.ok && (status === 'subscribed' || status === 'already_subscribed')) { // the second: an older API
          showDone(r.body.platform);
          return;
        }
        if (status === 'invalid_email') { setEmailError('Enter an email address like name@example.com.'); emailIn.focus(); return; }
        if (r.res.status === 429) {
          alertEl.textContent = 'Too many tries from this connection. Wait a few minutes, then try again.';
          return;
        }
        alertEl.textContent = 'We could not add you just now. Check your connection and try again.';
      }).catch(function () {
        alertEl.textContent = 'We could not reach DZEROTH. Check your connection and try again.';
      }).then(function () {
        if (timer) window.clearTimeout(timer);
        setBusy(false);
      });
    });
  }
})();
