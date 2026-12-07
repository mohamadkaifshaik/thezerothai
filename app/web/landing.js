(function () {
  'use strict';

  var reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  var hasGsap = typeof window.gsap !== 'undefined';
  if (hasGsap && typeof window.ScrollTrigger !== 'undefined') {
    window.gsap.registerPlugin(window.ScrollTrigger);
  }

  // ---- 1. Mobile Nav Drawer ----
  var menuBtn = document.getElementById('menu-toggle');
  var drawer = document.getElementById('mobile-drawer');
  if (menuBtn && drawer) {
    menuBtn.addEventListener('click', function () {
      var open = drawer.classList.toggle('open');
      menuBtn.setAttribute('aria-expanded', String(open));
    });
    drawer.querySelectorAll('a').forEach(function (a) {
      a.addEventListener('click', function () {
        drawer.classList.remove('open');
        menuBtn.setAttribute('aria-expanded', 'false');
      });
    });
  }

  // ---- 2. Hero Intro Choreography (SVG Line-Draw + Masked Headline + Pulse) ----
  if (hasGsap && !reducedMotion) {
    var outline = document.getElementById('hero-mark-outline');
    var fill = document.getElementById('hero-mark-fill');
    var slash = document.getElementById('hero-mark-slash');

    var tl = window.gsap.timeline({ defaults: { ease: 'power3.out' } });

    if (outline && fill && slash) {
      var len = outline.getTotalLength();
      var slashLen = slash.getTotalLength();
      window.gsap.set(outline, { strokeDasharray: len, strokeDashoffset: len, opacity: 1 });
      window.gsap.set(fill, { opacity: 0 });
      window.gsap.set(slash, { strokeDasharray: slashLen, strokeDashoffset: slashLen });

      tl.to(outline, { strokeDashoffset: 0, duration: 0.9, ease: 'power2.inOut' })
        .to(fill, { opacity: 1, duration: 0.35 }, '-=0.25')
        .to(outline, { opacity: 0, duration: 0.35 }, '<')
        .to(slash, { strokeDashoffset: 0, duration: 0.45, ease: 'back.out(1.7)' }, '-=0.2');
    }

    tl.from('.line-inner', { yPercent: 112, duration: 0.85, stagger: 0.12, ease: 'power4.out' }, 0.12)
      .from('.hero-lede', { y: 18, opacity: 0, duration: 0.65 }, 0.45)
      .from('.hero-cta-row > *', { y: 14, opacity: 0, duration: 0.55, stagger: 0.08 }, 0.55)
      .from('#hero-live-card', { y: 26, opacity: 0, scale: 0.96, duration: 0.8, ease: 'power3.out' }, 0.4);

    // Subtle proximity radar pulse
    window.gsap.to('.pulse-ring', {
      scale: 1.07,
      opacity: 0.08,
      duration: 2.8,
      stagger: { each: 0.55, repeat: -1, yoyo: true },
      ease: 'sine.inOut'
    });
  }

  // ---- 3. Subtle Magnetic CTAs (Desktop Pointer Only) ----
  if (hasGsap && !reducedMotion && window.matchMedia('(pointer: fine)').matches) {
    document.querySelectorAll('.magnetic').forEach(function (el) {
      el.addEventListener('mousemove', function (e) {
        var r = el.getBoundingClientRect();
        var dx = (e.clientX - (r.left + r.width / 2)) * 0.18;
        var dy = (e.clientY - (r.top + r.height / 2)) * 0.22;
        window.gsap.to(el, { x: dx, y: dy, duration: 0.28, ease: 'power2.out' });
      });
      el.addEventListener('mouseleave', function () {
        window.gsap.to(el, { x: 0, y: 0, duration: 0.45, ease: 'elastic.out(1, 0.45)' });
      });
    });
  }

  // ---- 4. Interactive Nearby Intentions (Spring Pill Filter + Request Toggle) ----
  var nearbyPlans = [
    {
      id: 'p1', cat: 'coffee', dist: '400m away · 6:30 PM', cost: 'Everyone pays own',
      title: 'Filter coffee & design critique',
      meta: 'Third Wave, Jubilee Hills · 45 min · Ananya R. · 2 spots left'
    },
    {
      id: 'p2', cat: 'study', dist: '650m away · 7:00 PM', cost: 'Free',
      title: '90-min quiet deep-work sprint',
      meta: 'Roastery Coffee House · 90 min · Vikram S. · 3 spots left'
    },
    {
      id: 'p3', cat: 'walk', dist: '800m away · Tomorrow 6:30 AM', cost: 'Free',
      title: 'KBR Park 5K morning loop',
      meta: 'Main Gate, KBR Park · 60 min · Suresh K. · 4 spots left'
    },
    {
      id: 'p4', cat: 'sports', dist: '1.1km · 8:00 PM', cost: 'Split evenly',
      title: 'Doubles badminton — intermediate',
      meta: 'Gamepoint Madhapur · 60 min · Priya S. · 1 spot left'
    }
  ];

  var requestedSet = {};
  var filterBar = document.getElementById('nearby-filter-bar');
  var pillInd = document.getElementById('nearby-pill-indicator');
  var listEl = document.getElementById('intentions-list');
  var countEl = document.getElementById('nearby-count');

  function movePillIndicator(targetBtn, instant) {
    if (!pillInd || !targetBtn) return;
    var left = targetBtn.offsetLeft;
    var width = targetBtn.offsetWidth;
    if (hasGsap && !reducedMotion && !instant) {
      window.gsap.to(pillInd, {
        x: left - 5.6,
        width: width,
        duration: 0.48,
        ease: 'back.out(1.45)'
      });
    } else {
      pillInd.style.transform = 'translateX(' + (left - 5.6) + 'px)';
      pillInd.style.width = width + 'px';
    }
  }

  function renderNearby(cat) {
    if (!listEl) return;
    var items = cat === 'all' ? nearbyPlans : nearbyPlans.filter(function (p) { return p.cat === cat; });
    if (countEl) {
      countEl.textContent = items.length + (items.length === 1 ? ' live plan' : ' live plans');
    }
    listEl.innerHTML = items.map(function (p) {
      var isReq = !!requestedSet[p.id];
      return (
        '<article class="intention-row">' +
          '<div>' +
            '<div class="intention-chips">' +
              '<span class="dist-chip tabular">' + p.dist + '</span>' +
              '<span class="cost-chip">' + p.cost + '</span>' +
            '</div>' +
            '<h3 class="intention-title">' + p.title + '</h3>' +
            '<p class="intention-meta">' + p.meta + '</p>' +
          '</div>' +
          '<button class="join-btn' + (isReq ? ' requested' : '') + '" type="button" data-plan="' + p.id + '">' +
            (isReq ? 'Requested ✓' : 'Request to join') +
          '</button>' +
        '</article>'
      );
    }).join('');

    listEl.querySelectorAll('.join-btn').forEach(function (btn) {
      btn.addEventListener('click', function () {
        var id = btn.getAttribute('data-plan');
        requestedSet[id] = !requestedSet[id];
        btn.classList.toggle('requested', requestedSet[id]);
        btn.textContent = requestedSet[id] ? 'Requested ✓' : 'Request to join';
        if (hasGsap && !reducedMotion) {
          window.gsap.fromTo(btn, { scale: 0.92 }, { scale: 1, duration: 0.35, ease: 'back.out(2.2)' });
        }
      });
    });

    if (hasGsap && !reducedMotion) {
      window.gsap.fromTo(
        listEl.querySelectorAll('.intention-row'),
        { y: 14, opacity: 0 },
        { y: 0, opacity: 1, duration: 0.4, stagger: 0.05, ease: 'power3.out' }
      );
    }
  }

  if (filterBar) {
    var catBtns = filterBar.querySelectorAll('.cat-pill');
    catBtns.forEach(function (btn) {
      btn.addEventListener('click', function () {
        catBtns.forEach(function (b) { b.setAttribute('aria-pressed', String(b === btn)); });
        movePillIndicator(btn, false);
        renderNearby(btn.getAttribute('data-cat'));
      });
    });
    renderNearby('all');
    window.addEventListener('load', function () { movePillIndicator(catBtns[0], true); });
    window.addEventListener('resize', function () {
      var active = filterBar.querySelector('.cat-pill[aria-pressed="true"]');
      if (active) movePillIndicator(active, true);
    });
  }

  // ---- 5. Scroll-Driven Sticky Walkthrough + Pearl -> Navy Surface Shift ----
  var walkSection = document.getElementById('walkthrough');
  var siteNav = document.getElementById('site-nav');
  var walkSteps = document.querySelectorAll('.walk-step');
  var phoneSlides = document.querySelectorAll('.phone-slide');

  function setWalkStep(idx) {
    walkSteps.forEach(function (s, i) { s.classList.toggle('active', i === idx); });
    phoneSlides.forEach(function (s, i) { s.classList.toggle('active', i === idx); });
    if (walkSection) {
      var dark = idx === 2;
      walkSection.classList.toggle('is-navy', dark);
      if (siteNav) siteNav.classList.toggle('is-dark', dark);
    }
  }

  walkSteps.forEach(function (step, i) {
    step.addEventListener('click', function () { setWalkStep(i); });
    if (hasGsap && typeof window.ScrollTrigger !== 'undefined') {
      window.ScrollTrigger.create({
        trigger: step,
        start: 'top 58%',
        end: 'bottom 42%',
        onEnter: function () { setWalkStep(i); },
        onEnterBack: function () { setWalkStep(i); }
      });
    }
  });

  // Keep navbar dark over rankings, privacy, and waitlist sections
  if (hasGsap && typeof window.ScrollTrigger !== 'undefined' && siteNav) {
    window.ScrollTrigger.create({
      trigger: '#rankings',
      start: 'top 76px',
      endTrigger: '.site-footer',
      end: 'bottom top',
      onEnter: function () { siteNav.classList.add('is-dark'); },
      onLeaveBack: function () {
        var inNavyStep = walkSection && walkSection.classList.contains('is-navy');
        siteNav.classList.toggle('is-dark', !!inNavyStep);
      }
    });
  }

  // ---- 6. Regional Leaderboards Module (Sliding Teal Indicator + Stagger) ----
  var boards = {
    district: {
      label: 'Hyderabad · District Top 10',
      rows: [
        { rank: 1, name: 'Suresh K.', handle: '@suresh_k', tag: 'Video Creator', pts: '24,500 pts', trend: 'up' },
        { rank: 2, name: 'Ananya R.', handle: '@ananya_r', tag: 'Plan Host', pts: '18,200 pts', trend: 'up' },
        { rank: 3, name: 'Rahul M.', handle: '@rahul_m', tag: 'Post Creator', pts: '15,800 pts', trend: 'flat' },
        { rank: 4, name: 'Priya Sharma', handle: '@priya_s', tag: 'Plan Host', pts: '12,400 pts', trend: 'up' },
        { rank: 5, name: 'Amit Reddy', handle: '@amit_r', tag: 'Microblogger', pts: '11,800 pts', trend: 'down' }
      ]
    },
    state: {
      label: 'Telangana · State Top 10',
      rows: [
        { rank: 1, name: 'Suresh K.', handle: '@suresh_k', tag: 'Video Creator', pts: '24,500 pts', trend: 'up' },
        { rank: 2, name: 'Ananya R.', handle: '@ananya_r', tag: 'Plan Host', pts: '18,200 pts', trend: 'flat' },
        { rank: 3, name: 'Karthik V.', handle: '@karthik_v', tag: 'Plan Host', pts: '16,940 pts', trend: 'up' },
        { rank: 4, name: 'Rahul M.', handle: '@rahul_m', tag: 'Post Creator', pts: '15,800 pts', trend: 'down' },
        { rank: 5, name: 'Sneha Rao', handle: '@sneha_rao', tag: 'Microblogger', pts: '14,110 pts', trend: 'up' }
      ]
    },
    country: {
      label: 'India · Country Top 10',
      rows: [
        { rank: 1, name: 'Arjun Bhat', handle: '@arjun_b', tag: 'Plan Host', pts: '31,820 pts', trend: 'up' },
        { rank: 2, name: 'Divya Menon', handle: '@divya_m', tag: 'Microblogger', pts: '28,450 pts', trend: 'up' },
        { rank: 3, name: 'Suresh K.', handle: '@suresh_k', tag: 'Video Creator', pts: '24,500 pts', trend: 'up' },
        { rank: 4, name: 'Rohan Deshmukh', handle: '@rohan_d', tag: 'Plan Host', pts: '22,100 pts', trend: 'flat' },
        { rank: 5, name: 'Meera Joshi', handle: '@meera_j', tag: 'Video Creator', pts: '20,640 pts', trend: 'down' }
      ]
    }
  };

  var scopeTabs = document.getElementById('scope-tabs');
  var scopeSlider = document.getElementById('scope-slider');
  var boardLabel = document.getElementById('board-region-label');
  var boardRows = document.getElementById('board-rows');

  function moveScopeSlider(btn, instant) {
    if (!scopeSlider || !btn) return;
    var left = btn.offsetLeft;
    var width = btn.offsetWidth;
    if (hasGsap && !reducedMotion && !instant) {
      window.gsap.to(scopeSlider, { x: left - 4, width: width, duration: 0.42, ease: 'power3.out' });
    } else {
      scopeSlider.style.transform = 'translateX(' + (left - 4) + 'px)';
      scopeSlider.style.width = width + 'px';
    }
  }

  function renderBoard(scope) {
    var data = boards[scope] || boards.district;
    if (boardLabel) boardLabel.textContent = data.label;
    if (!boardRows) return;
    boardRows.innerHTML = data.rows.map(function (r) {
      var arrow = r.trend === 'up'
        ? '<span class="trend-up" aria-label="Up">▲</span>'
        : r.trend === 'down'
          ? '<span class="trend-down" aria-label="Down">▼</span>'
          : '<span class="trend-flat" aria-label="Unchanged">—</span>';
      var initials = r.name.split(' ').map(function (w) { return w[0]; }).join('').slice(0, 2);
      return (
        '<div class="lb-row' + (r.rank === 1 ? ' rank-1' : '') + '">' +
          '<span class="lb-rank tabular">#' + r.rank + '</span>' +
          '<div class="lb-creator">' +
            '<span class="avatar-initials" aria-hidden="true">' + initials + '</span>' +
            '<div><div class="lb-name">' + r.name + '</div><div class="lb-handle">' + r.handle + '</div></div>' +
          '</div>' +
          '<span class="lb-tag">' + r.tag + '</span>' +
          '<span class="lb-score tabular">' + arrow + ' ' + r.pts + '</span>' +
        '</div>'
      );
    }).join('');

    if (hasGsap && !reducedMotion) {
      window.gsap.fromTo(
        boardRows.querySelectorAll('.lb-row'),
        { y: 16, opacity: 0 },
        { y: 0, opacity: 1, duration: 0.42, stagger: 0.045, ease: 'power3.out' }
      );
    }
  }

  if (scopeTabs) {
    var sBtns = scopeTabs.querySelectorAll('.scope-tab');
    sBtns.forEach(function (btn) {
      btn.addEventListener('click', function () {
        sBtns.forEach(function (b) { b.setAttribute('aria-selected', String(b === btn)); });
        moveScopeSlider(btn, false);
        renderBoard(btn.getAttribute('data-scope'));
      });
    });
    renderBoard('district');
    window.addEventListener('load', function () { moveScopeSlider(sBtns[0], true); });
    window.addEventListener('resize', function () {
      var active = scopeTabs.querySelector('.scope-tab[aria-selected="true"]');
      if (active) moveScopeSlider(active, true);
    });
  }

  // ---- 7. Scroll-Triggered MLS Cryptographic Handshake Animation ----
  if (hasGsap && typeof window.ScrollTrigger !== 'undefined' && !reducedMotion) {
    var arcs = document.querySelectorAll('.mls-arc');
    var shackle = document.getElementById('mls-shackle');
    if (arcs.length && shackle) {
      arcs.forEach(function (arc) {
        var l = arc.getTotalLength();
        window.gsap.set(arc, { strokeDasharray: l, strokeDashoffset: l });
      });
      window.gsap.set(shackle, { y: -9 });

      var mlsTl = window.gsap.timeline({
        scrollTrigger: {
          trigger: '#mls-diagram',
          start: 'top 74%',
          once: true
        }
      });
      mlsTl
        .to(arcs, { strokeDashoffset: 0, duration: 1.05, stagger: 0.2, ease: 'power2.inOut' })
        .to(shackle, { y: 0, duration: 0.45, ease: 'back.out(2)' }, '-=0.15')
        .fromTo('.mls-halo', { scale: 0.85, transformOrigin: '230px 160px' }, { scale: 1.06, duration: 0.5, yoyo: true, repeat: 1, ease: 'sine.inOut' }, '-=0.25');
    }
  }

  // ---- 8. Frontend Waitlist Form ----
  var form = document.getElementById('waitlist-form');
  var emailIn = document.getElementById('waitlist-email');
  var cityIn = document.getElementById('waitlist-city');
  var ageIn = document.getElementById('waitlist-age');
  var errOut = document.getElementById('waitlist-error');
  var doneBox = document.getElementById('waitlist-done');
  var cityOut = document.getElementById('waitlist-city-out');

  if (form && emailIn && errOut && doneBox) {
    form.addEventListener('submit', function (e) {
      e.preventDefault();
      errOut.textContent = '';
      var email = (emailIn.value || '').trim();
      if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        errOut.textContent = 'Please enter a valid email address.';
        emailIn.focus();
        return;
      }
      if (ageIn && !ageIn.checked) {
        errOut.textContent = 'Dzeroth is for adults aged 18 or older.';
        ageIn.focus();
        return;
      }
      if (cityOut) {
        cityOut.textContent = (cityIn && cityIn.value) ? cityIn.value : 'your city';
      }
      form.style.display = 'none';
      doneBox.classList.add('visible');
      if (hasGsap && !reducedMotion) {
        window.gsap.from(doneBox, { y: 14, opacity: 0, duration: 0.45, ease: 'power3.out' });
      }
    });
  }
})();
