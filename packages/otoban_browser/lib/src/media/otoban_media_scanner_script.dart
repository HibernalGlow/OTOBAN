/// Passive `AT_DOCUMENT_START` observer to detect MSE `createObjectURL` blobs
/// and EME/DRM attachment on `<video>` elements without interfering with playback.
const String kOtobanMediaProbeBootScript = r'''
(function () {
  'use strict';
  if (window.__otobanMediaProbeState) return;
  var state = {
    mseUrls: Object.create(null),
    drmElements: typeof WeakSet === 'function' ? new WeakSet() : null
  };
  window.__otobanMediaProbeState = state;

  try {
    if (typeof URL !== 'undefined' && typeof URL.createObjectURL === 'function') {
      var origCreate = URL.createObjectURL;
      URL.createObjectURL = function (obj) {
        var result = origCreate.apply(this, arguments);
        try {
          if (obj && (
            (typeof MediaSource !== 'undefined' && obj instanceof MediaSource) ||
            (typeof ManagedMediaSource !== 'undefined' && obj instanceof ManagedMediaSource) ||
            (typeof MediaStream !== 'undefined' && obj instanceof MediaStream)
          )) {
            state.mseUrls[String(result)] = true;
          }
        } catch (_) {}
        return result;
      };
    }
  } catch (_) {}

  try {
    if (typeof HTMLMediaElement !== 'undefined' && HTMLMediaElement.prototype.setMediaKeys) {
      var origSetMediaKeys = HTMLMediaElement.prototype.setMediaKeys;
      HTMLMediaElement.prototype.setMediaKeys = function (keys) {
        try {
          if (keys && state.drmElements) state.drmElements.add(this);
        } catch (_) {}
        return origSetMediaKeys.apply(this, arguments);
      };
    }
  } catch (_) {}

  try {
    document.addEventListener('encrypted', function (e) {
      if (e && e.target && state.drmElements) {
        try { state.drmElements.add(e.target); } catch (_) {}
      }
    }, true);
  } catch (_) {}
})();
''';

/// Inspects currently rendered DOM `<img>`, `<picture>`, and `<video>` nodes.
///
/// Adapted from Fushi's `web_comic_scanner.js` image attribute resolution and
/// `web_video_glue.js` EME/MSE inspection, returning JSON for Dart validation.
const String kOtobanDomMediaScanScript = r'''
(function () {
  'use strict';
  var LAZY_ATTRIBUTES = [
    'data-src',
    'data-original',
    'data-lazy-src',
    'data-lazy',
    'data-url',
    'data-echo',
    'data-actualsrc',
    'data-cfsrc',
    'data-full',
    'data-img',
    'lazy-src',
    'file',
    '_src'
  ];

  function cleanStr(v) {
    return v == null ? '' : String(v).trim();
  }

  function largestFromSrcset(srcset) {
    if (!srcset) return '';
    var best = '';
    var bestScore = -1;
    String(srcset).split(',').forEach(function (part) {
      var bits = part.trim().split(/\s+/);
      var url = cleanStr(bits[0]);
      if (!url) return;
      var score = 1;
      var desc = bits[1] || '';
      var m = /^([\d.]+)([wx])$/i.exec(desc);
      if (m) score = parseFloat(m[1]) * (m[2].toLowerCase() === 'w' ? 1 : 1000);
      if (score > bestScore) {
        bestScore = score;
        best = url;
      }
    });
    return best;
  }

  function isNonWebRaw(url) {
    return /^(data|blob|javascript|about|mediastream|file):/i.test(url);
  }

  function lazyImageUrl(el) {
    for (var i = 0; i < LAZY_ATTRIBUTES.length; i++) {
      var attr = cleanStr(el.getAttribute(LAZY_ATTRIBUTES[i]));
      if (attr && !isNonWebRaw(attr)) return attr;
    }
    var dataSrcset = largestFromSrcset(el.getAttribute('data-srcset'));
    if (dataSrcset && !isNonWebRaw(dataSrcset)) return dataSrcset;
    var srcset = largestFromSrcset(el.getAttribute('srcset'));
    if (srcset && !isNonWebRaw(srcset)) return srcset;
    if (el.parentElement && el.parentElement.tagName === 'PICTURE') {
      var sources = el.parentElement.querySelectorAll('source');
      for (var s = 0; s < sources.length; s++) {
        var picUrl = largestFromSrcset(sources[s].getAttribute('srcset'));
        if (picUrl && !isNonWebRaw(picUrl)) return picUrl;
      }
    }
    return '';
  }

  function imageRawUrl(img) {
    var current = cleanStr(img.currentSrc || img.getAttribute('src'));
    if (current && !isNonWebRaw(current) && img.complete && img.naturalWidth > 1) {
      return current;
    }
    return lazyImageUrl(img) || current;
  }

  var state = window.__otobanMediaProbeState || { mseUrls: {}, drmElements: null };

  // DOM evidence only. Never discard a candidate on the basis of a region.
  // Check every ancestor: a card inside a recommendation rail may be an
  // <article> itself, even when that rail is part of the primary article.
  var outside = /\b(related|recommend(?:ed|ations?)?|suggest(?:ed|ions?)?|read next|read also|more stories|you may also like|sidebar|side bar|nav|navigation|footer|comments?|promoted|sponsored|advert(?:ising|isements?)?|ads?)\b|相关推荐|相关阅读|相关文章|更多推荐|猜你喜欢|延伸阅读|推荐阅读/i;
  var recommendationHeading = /^(?:related(?: (?:posts|articles|stories|videos|content))?|recommend(?:ed|ations?)(?: for you)?|suggested (?:posts|articles|videos)|read next|read also|more stories|you may also like|相关推荐|相关阅读|相关文章|更多推荐|猜你喜欢|延伸阅读|推荐阅读)\s*[:：]?$/i;
  var article = /\b(?:article|post|entry|story) (?:body|content|text|main)\b|\barticlebody\b/i;
  function regionOf(el) {
    var inArticle = false;
    for (var p = el; p && p !== document.body; p = p.parentElement) {
      var tag = p.tagName;
      var role = p.getAttribute('role');
      if (/^(NAV|ASIDE|FOOTER)$/.test(tag) ||
          /^(navigation|complementary|contentinfo|banner)$/.test(role)) {
        return 'outside';
      }
      var label = [p.id, p.getAttribute('class'), p.getAttribute('aria-label'),
                   p.getAttribute('data-testid')].join(' ')
        .replace(/([a-z])([A-Z])/g, '$1 $2').replace(/[-_]+/g, ' ');
      // Layout modifiers describe a sibling, not the contents of the wrapper.
      label = label.replace(/\b(?:with|without|has|no) (?:a )?(?:sidebar|side bar|nav|navigation|footer|ads?)\b/gi, '');
      if (outside.test(label)) return 'outside';
      if (tag === 'SECTION' || tag === 'DIV') {
        var first = p.firstElementChild;
        if (first && /^H[2-6]$/.test(first.tagName) &&
            recommendationHeading.test(cleanStr(first.textContent).slice(0, 100))) return 'outside';
      }
      if (tag === 'ARTICLE' || role === 'article' || article.test(label) ||
          /\barticleBody\b/i.test(p.getAttribute('itemprop'))) inArticle = true;
      if (tag === 'HEADER' && !p.closest('article,[role="article"]')) return 'outside';
    }
    return inArticle ? 'article' : 'unknown';
  }

  function readImage(img) {
    var url = imageRawUrl(img);
    var rect = img.getBoundingClientRect ? img.getBoundingClientRect() : { width: 0, height: 0 };
    return {
      url: url,
      w: img.complete && img.naturalWidth ? Math.round(img.naturalWidth) : 0,
      h: img.complete && img.naturalHeight ? Math.round(img.naturalHeight) : 0,
      dw: Math.round(rect.width || 0),
      dh: Math.round(rect.height || 0),
      label: cleanStr(img.getAttribute('alt') || img.getAttribute('title'))
    };
  }

  function readVideo(v) {
    var cur = cleanStr(v.currentSrc);
    var srcAttr = cleanStr(v.getAttribute('src') || v.src);
    var poster = cleanStr(v.getAttribute('poster') || v.poster);
    var rectV = v.getBoundingClientRect ? v.getBoundingClientRect() : { width: 0, height: 0 };
    var sources = [];
    var sourceNodes = v.querySelectorAll('source');
    for (var sIdx = 0; sIdx < sourceNodes.length; sIdx++) {
      var sn = sourceNodes[sIdx];
      sources.push({
        src: cleanStr(sn.getAttribute('src') || sn.src),
        type: cleanStr(sn.getAttribute('type') || sn.type)
      });
    }
    var hasMediaKeys = false;
    try { hasMediaKeys = Boolean(v.mediaKeys); } catch (_) {}
    var hasDrmFlag = false;
    try { hasDrmFlag = Boolean(state.drmElements && state.drmElements.has(v)); } catch (_) {}
    var hasSrcObject = false;
    try { hasSrcObject = Boolean(v.srcObject); } catch (_) {}
    var isMse = Boolean(
      hasSrcObject ||
      (cur && state.mseUrls && state.mseUrls[cur]) ||
      (srcAttr && state.mseUrls && state.mseUrls[srcAttr])
    );
    return {
      currentSrc: cur,
      src: srcAttr,
      sources: sources,
      poster: poster,
      w: v.videoWidth ? Math.round(v.videoWidth) : Math.round(rectV.width || 0),
      h: v.videoHeight ? Math.round(v.videoHeight) : Math.round(rectV.height || 0),
      duration: (typeof v.duration === 'number' && isFinite(v.duration) && v.duration > 0) ? v.duration : null,
      drm: hasMediaKeys || hasDrmFlag,
      mse: isMse,
      label: cleanStr(v.getAttribute('title') || v.getAttribute('aria-label'))
    };
  }

  var images = [];
  var videos = [];
  var nodes = document.querySelectorAll('img,video');
  for (var i = 0; i < nodes.length; i++) {
    var el = nodes[i];
    var isVideo = el.tagName === 'VIDEO';
    var item = isVideo ? readVideo(el) : readImage(el);
    item.order = i;
    item.region = regionOf(el);
    (isVideo ? videos : images).push(item);
  }

  return JSON.stringify({
    pageUrl: location.href,
    title: cleanStr(document.title),
    userAgent: typeof navigator !== 'undefined' ? cleanStr(navigator.userAgent) : '',
    images: images,
    videos: videos
  });
})();
''';
