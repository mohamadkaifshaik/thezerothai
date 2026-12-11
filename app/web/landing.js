(function () {
  'use strict';

  var reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var gsap = window.gsap;

  var yearEl = document.getElementById('year');
  if (yearEl) yearEl.textContent = String(new Date().getFullYear());

  // ---- Mobile menu ----
  var menuBtn = document.getElementById('menu-toggle');
  var drawer = document.getElementById('mobile-drawer');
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
    window.matchMedia('(min-width: 761px)').addEventListener('change', function (m) { if (m.matches) setMenu(false); });
  }

  // ---- Hero: one orchestrated entrance ----
  if (gsap && !reducedMotion) {
    gsap.timeline({ defaults: { ease: 'power3.out' } })
      .from('.hero-status', { y: 10, opacity: 0, duration: 0.5 })
      .from('.hero-title', { y: 24, opacity: 0, duration: 0.8 }, 0.08)
      .from('.hero-lede, .hero-actions, .store-row, .store-note', { y: 14, opacity: 0, duration: 0.6, stagger: 0.07 }, 0.3)
      .from('.device-hero', { y: 40, opacity: 0, rotate: 2, duration: 0.95 }, 0.2)
      .from('.plan-float', { x: -20, opacity: 0, duration: 0.6 }, 0.7)
      .from('.e2ee-float', { x: 20, opacity: 0, duration: 0.6 }, 0.85);
  }

  // ---- Showcase tabs (WAI-ARIA tabs, vertical on desktop, horizontal on phones) ----
  var tabs = Array.prototype.slice.call(document.querySelectorAll('.sc-tab'));
  var activeDesc = document.getElementById('sc-active-desc');
  function selectTab(tab, focus) {
    tabs.forEach(function (t) {
      var on = t === tab;
      t.setAttribute('aria-selected', String(on));
      t.tabIndex = on ? 0 : -1;
      var panel = document.getElementById(t.getAttribute('aria-controls'));
      if (!panel) return;
      if (on && panel.hidden) {
        panel.hidden = false;
        if (!reducedMotion) {
          panel.classList.remove('is-entering');
          void panel.offsetWidth;
          panel.classList.add('is-entering');
        }
      } else if (!on) {
        panel.hidden = true;
      }
    });
    if (activeDesc) {
      var d = tab.querySelector('.sc-tab-desc');
      activeDesc.textContent = d ? d.textContent : '';
    }
    if (focus) {
      tab.focus();
      if (tab.scrollIntoView && window.matchMedia('(max-width: 760px)').matches) {
        tab.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: reducedMotion ? 'auto' : 'smooth' });
      }
    }
  }
  tabs.forEach(function (tab, i) {
    tab.addEventListener('click', function () { selectTab(tab, false); });
    tab.addEventListener('keydown', function (e) {
      var next = null;
      if (e.key === 'ArrowDown' || e.key === 'ArrowRight') next = tabs[(i + 1) % tabs.length];
      else if (e.key === 'ArrowUp' || e.key === 'ArrowLeft') next = tabs[(i - 1 + tabs.length) % tabs.length];
      else if (e.key === 'Home') next = tabs[0];
      else if (e.key === 'End') next = tabs[tabs.length - 1];
      if (next) { e.preventDefault(); selectTab(next, true); }
    });
  });

  // ---- Plans demo ----
  var plans = [
    { id: 'p1', cat: 'coffee', title: 'Filter coffee and design critique', when: 'Today 6:30 PM, 45 min', where: 'Third Wave, Jubilee Hills', host: 'Ananya R.', spots: '2 spots left', cost: 'Everyone pays own' },
    { id: 'p2', cat: 'study', title: 'Quiet 90-minute deep-work sprint', when: 'Today 7:00 PM, 90 min', where: 'Roastery Coffee House, Banjara Hills', host: 'Vikram S.', spots: '3 spots left', cost: 'Free' },
    { id: 'p3', cat: 'walk', title: 'KBR Park 5K morning loop', when: 'Tomorrow 6:30 AM, 60 min', where: 'Main gate, KBR Park', host: 'Suresh K.', spots: '4 spots left', cost: 'Free' },
    { id: 'p4', cat: 'sports', title: 'Doubles badminton, intermediate', when: 'Today 8:00 PM, 60 min', where: 'Gamepoint, Madhapur', host: 'Priya S.', spots: '1 spot left', cost: 'Split evenly' }
  ];
  var requested = {};
  var listEl = document.getElementById('plan-list');
  var countEl = document.getElementById('plans-count');

  function el(tag, cls, text) {
    var n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text != null) n.textContent = text;
    return n;
  }

  function renderPlans(cat) {
    if (!listEl) return;
    var items = cat === 'all' ? plans : plans.filter(function (p) { return p.cat === cat; });
    listEl.textContent = '';
    if (countEl) countEl.textContent = items.length + (items.length === 1 ? ' open plan' : ' open plans');
    if (!items.length) {
      listEl.appendChild(el('li', 'plans-empty', 'No open plans for this activity yet. Post one and be the first.'));
      return;
    }
    items.forEach(function (p) {
      var li = el('li', 'plan-item');
      var info = el('div');
      var tags = el('div', 'plan-tags');
      tags.appendChild(el('span', null, p.cost));
      tags.appendChild(el('span', null, p.spots));
      info.appendChild(tags);
      info.appendChild(el('h3', null, p.title));
      info.appendChild(el('p', null, p.where + '. ' + p.when + '. Hosted by ' + p.host));
      var btn = el('button', 'join-btn', requested[p.id] ? 'Requested' : 'Request to join');
      btn.type = 'button';
      btn.setAttribute('aria-pressed', String(!!requested[p.id]));
      btn.setAttribute('aria-label', (requested[p.id] ? 'Requested: ' : 'Request to join: ') + p.title);
      btn.addEventListener('click', function () {
        requested[p.id] = !requested[p.id];
        btn.textContent = requested[p.id] ? 'Requested' : 'Request to join';
        btn.setAttribute('aria-pressed', String(requested[p.id]));
        btn.setAttribute('aria-label', (requested[p.id] ? 'Requested: ' : 'Request to join: ') + p.title);
      });
      li.appendChild(info);
      li.appendChild(btn);
      listEl.appendChild(li);
    });
  }
  var pills = document.querySelectorAll('.f-pill');
  pills.forEach(function (b) {
    b.addEventListener('click', function () {
      pills.forEach(function (x) { x.setAttribute('aria-pressed', String(x === b)); });
      renderPlans(b.getAttribute('data-cat'));
    });
  });
  renderPlans('all');

  // ---- Rankings demo ----
  var boards = {
    district: { label: 'Hyderabad district', rows: [
      ['Suresh K.', '14 plans hosted', 24500], ['Ananya R.', '9 plans, 6 articles', 18200], ['Rahul M.', '11 articles', 15800],
      ['Priya S.', '7 plans, 4 videos', 12400], ['Amit R.', '12 videos', 11800], ['Neha K.', '6 plans, 9 posts', 10150],
      ['Vikram S.', '5 plans, 3 articles', 9800], ['Farah A.', '10 videos', 9120], ['Kiran T.', '4 plans, 12 posts', 8640], ['Divya N.', '8 articles', 8010]
    ] },
    state: { label: 'Telangana', rows: [
      ['Suresh K.', 'Hyderabad', 24500], ['Lakshmi V.', 'Warangal', 21900], ['Ananya R.', 'Hyderabad', 18200], ['Rahul M.', 'Hyderabad', 15800],
      ['Sai P.', 'Karimnagar', 14300], ['Priya S.', 'Hyderabad', 12400], ['Arjun D.', 'Nizamabad', 12050], ['Amit R.', 'Hyderabad', 11800],
      ['Meera J.', 'Khammam', 10900], ['Neha K.', 'Hyderabad', 10150]
    ] },
    country: { label: 'India', rows: [
      ['Aditi M.', 'Mumbai', 41200], ['Karthik S.', 'Bengaluru', 38750], ['Riya P.', 'Pune', 33400], ['Imran K.', 'Delhi', 30900],
      ['Suresh K.', 'Hyderabad', 24500], ['Lakshmi V.', 'Warangal', 21900], ['Joseph T.', 'Kochi', 21100], ['Nandini R.', 'Chennai', 20450],
      ['Ankit G.', 'Jaipur', 19800], ['Ananya R.', 'Hyderabad', 18200]
    ] }
  };
  var rowsEl = document.getElementById('board-rows');
  var boardLabel = document.getElementById('board-label');
  function renderBoard(scope) {
    var b = boards[scope];
    if (!b || !rowsEl) return;
    if (boardLabel) boardLabel.textContent = b.label;
    rowsEl.textContent = '';
    b.rows.forEach(function (r, i) {
      var li = el('li', 'board-row' + (i < 3 ? ' top' : ''));
      li.appendChild(el('span', 'rank', '#' + (i + 1)));
      var who = el('span', 'who');
      who.appendChild(el('b', null, r[0]));
      who.appendChild(el('small', null, r[1]));
      li.appendChild(who);
      li.appendChild(el('span', 'pts', r[2].toLocaleString('en-IN') + ' pts'));
      rowsEl.appendChild(li);
    });
  }
  var segs = Array.prototype.slice.call(document.querySelectorAll('.seg-btn'));
  function selectSeg(btn, focus) {
    segs.forEach(function (s) { s.setAttribute('aria-selected', String(s === btn)); s.tabIndex = s === btn ? 0 : -1; });
    renderBoard(btn.getAttribute('data-scope'));
    if (focus) btn.focus();
  }
  segs.forEach(function (s, i) {
    s.addEventListener('click', function () { selectSeg(s, false); });
    s.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowRight') { e.preventDefault(); selectSeg(segs[(i + 1) % segs.length], true); }
      if (e.key === 'ArrowLeft') { e.preventDefault(); selectSeg(segs[(i - 1 + segs.length) % segs.length], true); }
    });
  });
  renderBoard('district');

  // ---- MLS diagram: draws once when it scrolls into view ----
  var diagram = document.getElementById('mls-diagram');
  if (diagram && gsap && !reducedMotion && 'IntersectionObserver' in window) {
    var arcs = diagram.querySelectorAll('.mls-arc');
    var shackle = document.getElementById('mls-shackle');
    arcs.forEach(function (a) { var l = a.getTotalLength(); gsap.set(a, { strokeDasharray: l, strokeDashoffset: l }); });
    if (shackle) gsap.set(shackle, { y: -8 });
    var io = new IntersectionObserver(function (entries) {
      if (!entries[0].isIntersecting) return;
      io.disconnect();
      gsap.timeline()
        .to(arcs, { strokeDashoffset: 0, duration: 1, stagger: 0.2, ease: 'power2.inOut' })
        .to(shackle, { y: 0, duration: 0.45, ease: 'back.out(2)' }, '-=0.1');
    }, { threshold: 0.4 });
    io.observe(diagram);
  }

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
      if (card && !reducedMotion) {
        card.classList.remove('is-highlighted');
        void card.offsetWidth;
        card.classList.add('is-highlighted');
      }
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
