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

  function el(tag, text) {
    var n = document.createElement(tag);
    if (text != null) n.textContent = text;
    return n;
  }
  // A row of buttons where exactly one is pressed.
  function choice(selector, pick) {
    var btns = document.querySelectorAll(selector);
    btns.forEach(function (b) {
      b.addEventListener('click', function () {
        btns.forEach(function (x) { x.setAttribute('aria-pressed', String(x === b)); });
        pick(b);
      });
    });
  }

  // ---- Hero: sample plans by when you are free ----
  var plans = {
    tonight: [
      ['Tonight 6:30 PM', 'Filter coffee and design critique', 'Jubilee Hills, 2 spots left'],
      ['Tonight 7 PM', 'Quiet deep-work sprint', 'Banjara Hills, 3 spots left'],
      ['Tonight 8 PM', 'Doubles badminton', 'Madhapur, 1 spot left']
    ],
    tomorrow: [
      ['Tomorrow 6:30 AM', '5K loop at KBR Park', 'Main gate, 4 spots left'],
      ['Tomorrow 1 PM', 'Biryani lunch, table for six', 'Secunderabad, 2 spots left'],
      ['Tomorrow 7 PM', 'Board games for beginners', 'Kondapur, 3 spots left']
    ],
    weekend: [
      ['Saturday 10 AM', 'Weekend build sprint', 'Hitech City, 5 spots left'],
      ['Saturday 4 PM', 'Film photo walk', 'Charminar, 3 spots left'],
      ['Sunday 9 AM', 'Book swap and breakfast', 'Himayatnagar, 4 spots left']
    ]
  };
  choice('.chip', function (b) {
    document.querySelectorAll('#orbit .plan-card').forEach(function (c, i) {
      var p = plans[b.getAttribute('data-when')][i];
      c.querySelector('.when').textContent = p[0];
      c.querySelector('h2').textContent = p[1];
      c.querySelector('.where').textContent = p[2];
    });
  });

  // ---- Rankings: sample board per level (the city board is in the HTML) ----
  var boards = {
    city: ['Hyderabad', [['Suresh K.', 'Plans, posts', '24,500'], ['Ananya R.', 'Plans, articles', '18,200'], ['Rahul M.', 'Articles', '15,800'], ['Priya S.', 'Plans, videos', '12,400'], ['Amit R.', 'Videos', '11,800']]],
    state: ['Telangana', [['Suresh K.', 'Hyderabad', '24,500'], ['Lakshmi V.', 'Warangal', '21,900'], ['Ananya R.', 'Hyderabad', '18,200'], ['Rahul M.', 'Hyderabad', '15,800'], ['Sai P.', 'Karimnagar', '14,300']]],
    country: ['India', [['Aditi M.', 'Mumbai', '41,200'], ['Karthik S.', 'Bengaluru', '38,750'], ['Riya P.', 'Pune', '33,400'], ['Imran K.', 'Delhi', '30,900'], ['Suresh K.', 'Hyderabad', '24,500']]]
  };
  choice('.seg-btn', function (b) {
    var board = boards[b.getAttribute('data-scope')];
    document.getElementById('board-label').textContent = board[0];
    var rows = document.getElementById('board-rows');
    rows.textContent = '';
    board[1].forEach(function (r, i) {
      var tr = el('tr');
      tr.appendChild(el('td', String(i + 1)));
      var who = el('th', r[0]);
      who.scope = 'row';
      who.appendChild(el('span', r[1]));
      tr.appendChild(who);
      tr.appendChild(el('td', r[2]));
      rows.appendChild(tr);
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
  var PLATFORM_NAMES = { android: 'the Android app', ios: 'the iPhone app', both: 'the Android and iPhone apps' };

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
  function showDone(already, platform) {
    var name = PLATFORM_NAMES[platform] || PLATFORM_NAMES.both;
    doneTitle.textContent = already ? "You're already on the list." : "You're on the list.";
    doneText.textContent = already
      ? 'We have your email. We will tell you when ' + name + ' launches.'
      : 'We will email you once when ' + name + ' launches.';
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
        if (r.res.ok && (status === 'subscribed' || status === 'already_subscribed')) {
          showDone(status === 'already_subscribed', r.body.platform);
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
