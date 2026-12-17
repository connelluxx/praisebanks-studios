/* ==========================================================================
   PRAISEBANKS STUDIOS — SKELETON LOADING (behaviour)
   Load on every page, at the end of <body>, BEFORE main.js and any page
   script, so pages can call PBSkeleton straight away.

   window.PBSkeleton
     hold(key) / release(key)   keep the page overlay up until released
     region(el, {type, count})  -> { loading(), ready(), error(msg, onRetry) }
                                type: 'rows' | 'cards' | 'list'
     withTimeout(promise, ms)   rejects with Error('timeout') (default 10s)
     watchImages(root)          shimmer behind images until they load

   Styles live in skeleton.css.
   ========================================================================== */
(function () {
  'use strict';

  var MIN_VISIBLE_MS = 300;    // never flicker
  var MAX_VISIBLE_MS = 2500;   // never hold a page hostage
  var FADE_MS = 350;           // overlay fade-out (matches skeleton.css)
  var LEAVE_MS = 180;          // page fade-out on internal link clicks
  var LEAVE_RECOVER_MS = 3000; // un-fade if the navigation never happens
  var DEFAULT_TIMEOUT_MS = 10000;

  function now() { return (window.performance && performance.now) ? performance.now() : Date.now(); }
  function wait(ms) { return new Promise(function (r) { setTimeout(r, Math.max(0, ms)); }); }
  function escapeHTML(str) {
    return String(str).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }

  /* ---------- Holds (pages can keep the overlay up for their own data) ---------- */
  var holds = {};
  var holdWaiters = [];
  function holdCount() { return Object.keys(holds).length; }
  function hold(key) { holds[key] = true; }
  function release(key) {
    delete holds[key];
    if (!holdCount()) { holdWaiters.splice(0).forEach(function (fn) { fn(); }); }
  }
  function holdsSettled() {
    return new Promise(function (resolve) {
      if (!holdCount()) resolve(); else holdWaiters.push(resolve);
    });
  }
  // Holds queued before this file ran (used by tests / early inline scripts)
  (window.__skHolds || []).forEach(hold);

  /* ---------- Timeout helper ---------- */
  function withTimeout(promise, ms) {
    return new Promise(function (resolve, reject) {
      var timer = setTimeout(function () { reject(new Error('timeout')); }, ms || DEFAULT_TIMEOUT_MS);
      Promise.resolve(promise).then(
        function (value) { clearTimeout(timer); resolve(value); },
        function (err) { clearTimeout(timer); reject(err); }
      );
    });
  }

  /* ---------- Images ---------- */
  function imageSettled(img) {
    return new Promise(function (resolve) {
      if (img.complete) { resolve(); return; }
      img.addEventListener('load', resolve, { once: true });
      img.addEventListener('error', resolve, { once: true });
    });
  }
  function markImage(img) {
    if (img.complete) {
      img.classList.add(img.naturalWidth > 0 ? 'is-loaded' : 'is-failed');
      return;
    }
    img.addEventListener('load', function () { img.classList.add('is-loaded'); }, { once: true });
    img.addEventListener('error', function () { img.classList.add('is-failed'); }, { once: true });
  }
  function watchImages(root) {
    var imgs = (root || document).querySelectorAll('img');
    Array.prototype.forEach.call(imgs, function (img) {
      if (img.closest('.sk-overlay') || img.classList.contains('sk-img')) return;
      img.classList.add('sk-img');
      markImage(img);
    });
  }

  /* ---------- Data regions ---------- */
  var SHAPES = {
    rows: function () {
      return '<div class="sk-item"><span class="sk sk-circle" style="width:40px;height:40px"></span>' +
        '<div><span class="sk sk-line" style="width:55%"></span><span class="sk sk-line" style="width:32%"></span></div></div>';
    },
    cards: function () {
      return '<div class="sk-card"><span class="sk sk-title" style="width:62%"></span>' +
        '<span class="sk sk-line" style="margin-top:18px"></span><span class="sk sk-line" style="width:88%"></span>' +
        '<span class="sk sk-line" style="width:70%"></span>' +
        '<span class="sk sk-pill" style="margin-top:18px;height:38px;width:130px"></span></div>';
    },
    list: function (i) {
      return '<span class="sk sk-line" style="width:' + (i % 2 ? 78 : 100) + '%"></span>';
    }
  };

  function region(el, opts) {
    opts = opts || {};
    var type = SHAPES[opts.type] ? opts.type : 'rows';
    var count = opts.count || 3;
    return {
      loading: function () {
        if (!el) return;
        el.classList.remove('sk-in');
        el.setAttribute('aria-busy', 'true');
        var html = '';
        for (var i = 0; i < count; i++) html += SHAPES[type](i);
        el.innerHTML = '<div class="sk-region-' + type + '" aria-hidden="true">' + html + '</div>';
      },
      ready: function () {
        if (!el) return;
        el.removeAttribute('aria-busy');
        el.classList.remove('sk-in');
        void el.offsetWidth; // restart the fade-in
        el.classList.add('sk-in');
      },
      error: function (message, onRetry) {
        if (!el) return;
        el.removeAttribute('aria-busy');
        el.innerHTML = '<div class="sk-error" role="alert"><p>' + escapeHTML(message) + '</p>' +
          (onRetry ? '<button type="button" class="sk-retry">Try again</button>' : '') + '</div>';
        var btn = el.querySelector('.sk-retry');
        if (btn) {
          btn.addEventListener('click', function () {
            btn.disabled = true;
            onRetry();
          }, { once: true });
        }
      }
    };
  }

  /* ---------- Page-load overlay ---------- */
  function runOverlay() {
    var overlay = document.querySelector('.sk-overlay');
    if (!overlay) return;
    document.body.setAttribute('aria-busy', 'true');

    // Images visible on the first screen must be ready before we reveal
    var vh = window.innerHeight || 800;
    var critical = Array.prototype.filter.call(document.images, function (img) {
      if (img.closest('.sk-overlay')) return false;
      var r = img.getBoundingClientRect();
      return r.bottom > 0 && r.top < vh && r.width > 0;
    }).map(imageSettled);

    var fonts = (document.fonts && document.fonts.ready) ? document.fonts.ready : Promise.resolve();
    // Page scripts after this file may still call hold(), so only check
    // holds once the whole document has been parsed.
    var parsed = new Promise(function (resolve) {
      if (document.readyState !== 'loading') resolve();
      else document.addEventListener('DOMContentLoaded', resolve, { once: true });
    });
    var ready = Promise.all([fonts, Promise.all(critical), parsed.then(holdsSettled)]);
    var cap = wait(MAX_VISIBLE_MS - now());

    Promise.race([ready, cap]).then(function () {
      return wait(MIN_VISIBLE_MS - now());
    }).then(function () {
      overlay.classList.add('is-done');
      document.body.removeAttribute('aria-busy');
      setTimeout(function () {
        if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
      }, FADE_MS);
    });
  }

  /* ---------- Leave-page fade on internal links ---------- */
  function isInternalPageLink(link) {
    if (!link || !link.getAttribute) return false;
    var href = link.getAttribute('href');
    if (!href || href.charAt(0) === '#') return false;
    if (href.indexOf('mailto:') === 0 || href.indexOf('tel:') === 0) return false;
    if (link.target === '_blank' || link.hasAttribute('download')) return false;
    if (/^[a-z]+:\/\//i.test(href)) return false;
    return /\.html(\?.*)?(#.*)?$/i.test(href);
  }
  document.addEventListener('click', function (e) {
    if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    var link = e.target.closest ? e.target.closest('a') : null;
    if (!isInternalPageLink(link)) return;
    e.preventDefault();
    document.documentElement.classList.add('sk-leaving');
    setTimeout(function () {
      window.location.href = link.href;
      // If we are still here after a while, the navigation was cancelled
      // (Stop button, "stay on page" prompt…) — never leave the page faded.
      setTimeout(function () {
        document.documentElement.classList.remove('sk-leaving');
      }, LEAVE_RECOVER_MS);
    }, LEAVE_MS);
  });
  // Coming back via Back/Forward (bfcache) must never show a faded page
  window.addEventListener('pageshow', function () {
    document.documentElement.classList.remove('sk-leaving');
  });

  /* ---------- Public API + start ---------- */
  window.PBSkeleton = {
    hold: hold,
    release: release,
    region: region,
    withTimeout: withTimeout,
    watchImages: watchImages
  };

  watchImages(document);
  runOverlay();
})();
