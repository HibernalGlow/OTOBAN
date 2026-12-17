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

  var images = [];
  var imgNodes = document.querySelectorAll('img');
  for (var i = 0; i < imgNodes.length; i++) {
    var img = imgNodes[i];
    var url = imageRawUrl(img);
    var rect = img.getBoundingClientRect ? img.getBoundingClientRect() : { width: 0, height: 0 };
    images.push({
      url: url,
      w: img.complete && img.naturalWidth ? Math.round(img.naturalWidth) : 0,
      h: img.complete && img.naturalHeight ? Math.round(img.naturalHeight) : 0,
      dw: Math.round(rect.width || 0),
      dh: Math.round(rect.height || 0),
      label: cleanStr(img.getAttribute('alt') || img.getAttribute('title'))
    });
  }

  var videos = [];
  var videoNodes = document.querySelectorAll('video');
  for (var vIdx = 0; vIdx < videoNodes.length; vIdx++) {
    var v = videoNodes[vIdx];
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
    videos.push({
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
    });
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
