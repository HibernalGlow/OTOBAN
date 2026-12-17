import 'dart:convert';

import '../core/otoban_browser_scroll_collapse.dart';

/// In-page JS hooks adapted from Fushi's `web_browser_page_scripts.dart`.
const String kOtobanScrollHandler = 'otobanBrowserScroll';
const int kOtobanScrollRunGapMs = 250;
const String kOtobanFullscreenHandler = 'otobanBrowserFullscreen';
const String kOtobanContextMenuHandler = 'otobanBrowserContextMenu';

const String kOtobanScrollScript =
    '''
(function(){
  if (window.__otobanBrowserScroll) return;
  window.__otobanBrowserScroll = true;
  var T = $kOtobanCollapseScrollThreshold, GAP = $kOtobanScrollRunGapMs;
  var last = -1, pending = false, target = null;
  var runDir = 0, runAcc = 0, runSent = false, topSent = false, lastAt = 0;
  function rearm(){ runSent = false; }
  function yOf(t){
    if (!t || t === document || t === document.documentElement || t === document.body) {
      return window.scrollY || document.documentElement.scrollTop || 0;
    }
    return t.scrollTop || 0;
  }
  function send(y, dy){
    var b = window.flutter_inappwebview;
    if (b && b.callHandler) b.callHandler('$kOtobanScrollHandler', y, dy);
  }
  function flush(){
    pending = false;
    var y = Math.round(yOf(target));
    if (last < 0) { last = y; return; }
    var dy = y - last;
    last = y;
    if (dy === 0) return;
    var now = Date.now();
    if (now - lastAt > GAP) rearm();
    lastAt = now;
    if (y <= 0) {
      runDir = 0; runAcc = 0; runSent = false;
      if (!topSent) { topSent = true; send(y, dy); }
      return;
    }
    topSent = false;
    var dir = dy > 0 ? 1 : -1;
    if (dir !== runDir) { runDir = dir; runAcc = 0; runSent = false; }
    runAcc += dy;
    if (!runSent && Math.abs(runAcc) > T) { runSent = true; send(y, runAcc); }
  }
  document.addEventListener('scroll', function(e){
    var t = e.target;
    if (t !== target) { target = t; last = Math.round(yOf(t)); rearm(); return; }
    if (!pending) { pending = true; requestAnimationFrame(flush); }
  }, {capture: true, passive: true});
  window.addEventListener('pointerdown', rearm, {capture: true, passive: true});
  window.addEventListener('touchstart', rearm, {capture: true, passive: true});
})();
''';

String otobanFullscreenScript({required bool takeover}) =>
    '''
(function(){
  if (window.__otobanBrowserFullscreen) return;
  window.__otobanBrowserFullscreen = true;
  var TAKEOVER = ${takeover ? 'true' : 'false'};
  var ATTR = 'data-otoban-page-fullscreen';
  var ANCESTOR = 'data-otoban-page-fullscreen-ancestor';
  var ROOT = 'data-otoban-page-fullscreen-root';
  var pseudo = null, fitSent = '';
  var TOP = (function(){ try { return window.top === window; } catch (_) { return false; } })();
  function newDoc(){
    return Date.now().toString(36) + '-' + Math.random().toString(36).slice(2);
  }
  var DOC = TOP ? newDoc() : null;
  var DP = Document.prototype;
  function origGet(name){
    var d = Object.getOwnPropertyDescriptor(DP, name);
    return d && d.get ? d.get : null;
  }
  var nativeFs = origGet('fullscreenElement');
  var nativeWebkitFs = origGet('webkitFullscreenElement');
  function call(get){
    try { return get ? get.call(document) : null; } catch (_) { return null; }
  }
  function send(on, fit, start){
    var b = window.flutter_inappwebview;
    if (b && b.callHandler) b.callHandler('$kOtobanFullscreenHandler', on, fit, DOC, !!start);
  }
  function announce(){ if (TOP) send(false, '', true); }
  announce();
  window.addEventListener('flutterInAppWebViewPlatformReady', announce);
  window.addEventListener('pageshow', function(e){
    if (e && e.persisted && TOP) { DOC = newDoc(); announce(); }
  });
  function videoOf(el){
    if (!el) return null;
    if (el.tagName === 'VIDEO') return el;
    var vs = el.querySelectorAll ? el.querySelectorAll('video') : [];
    var best = null, area = -1;
    for (var i = 0; i < vs.length; i++) {
      var r = vs[i].getBoundingClientRect();
      var a = r.width * r.height;
      if (a > area) { area = a; best = vs[i]; }
    }
    return best;
  }
  function fitOf(el){
    var v = videoOf(el);
    var w = 0, h = 0;
    if (v && v.videoWidth && v.videoHeight) { w = v.videoWidth; h = v.videoHeight; }
    else if (v) { var r = v.getBoundingClientRect(); w = r.width; h = r.height; }
    if (!w || !h) return 'unknown';
    return h > w ? 'portrait' : 'landscape';
  }
  function report(){
    var el = pseudo || call(nativeFs) || call(nativeWebkitFs);
    var fit = el ? fitOf(el) : '';
    fitSent = fit;
    send(!!el, fit);
  }
  document.addEventListener('fullscreenchange', function(e){
    if (!e.__otobanPseudo) report();
  });
  document.addEventListener('webkitfullscreenchange', function(e){
    if (!e.__otobanPseudo) report();
  });
  if (!TAKEOVER) return;
  function refit(e){
    if (!pseudo || !e.target || e.target.tagName !== 'VIDEO') return;
    var fit = fitOf(pseudo);
    if (fit !== fitSent) { fitSent = fit; send(true, fit); }
  }
  document.addEventListener('loadedmetadata', refit, true);
  document.addEventListener('resize', refit, true);
  function targetFor(el){
    if (!el || el.tagName !== 'VIDEO') return el;
    var r = el.getBoundingClientRect();
    var area = Math.max(1, r.width * r.height);
    var best = el;
    for (var p = el.parentElement; p && p !== document.body && p !== document.documentElement; p = p.parentElement) {
      var pr = p.getBoundingClientRect();
      if (pr.width * pr.height > area * 1.6) break;
      best = p;
    }
    return best;
  }
  var style = null;
  function ensureStyle(){
    if (style && style.isConnected) return;
    style = document.createElement('style');
    style.textContent =
      '[' + ATTR + ']{position:fixed!important;inset:0!important;left:0!important;top:0!important;' +
      'width:100vw!important;height:100vh!important;height:100dvh!important;max-width:none!important;' +
      'max-height:none!important;min-width:0!important;min-height:0!important;margin:0!important;' +
      'padding:0!important;transform:none!important;border:0!important;border-radius:0!important;' +
      'z-index:2147483000!important;background:#000!important;box-sizing:border-box!important}' +
      '[' + ATTR + '] video,video[' + ATTR + ']{object-fit:contain!important}' +
      '[' + ANCESTOR + ']{transform:none!important;filter:none!important;perspective:none!important;' +
      'contain:none!important;will-change:auto!important;backdrop-filter:none!important}' +
      'html[' + ROOT + '],html[' + ROOT + '] body{overflow:hidden!important}';
    (document.head || document.documentElement).appendChild(style);
  }
  function fire(el){
    var names = ['fullscreenchange', 'webkitfullscreenchange'];
    for (var i = 0; i < names.length; i++) {
      var ev;
      try { ev = new Event(names[i], {bubbles: true}); } catch (_) { continue; }
      ev.__otobanPseudo = true;
      (el && el.isConnected ? el : document).dispatchEvent(ev);
    }
  }
  function enter(req){
    var el = targetFor(req);
    if (!el || el === pseudo) return;
    if (pseudo) leave(false);
    ensureStyle();
    pseudo = el;
    el.setAttribute(ATTR, '');
    for (var p = el.parentElement; p; p = p.parentElement) p.setAttribute(ANCESTOR, '');
    document.documentElement.setAttribute(ROOT, '');
    var vs = el.tagName === 'VIDEO' ? [el] : el.querySelectorAll('video');
    for (var i = 0; i < vs.length; i++) {
      vs[i].setAttribute('playsinline', '');
      vs[i].setAttribute('webkit-playsinline', '');
    }
    fire(el);
    report();
  }
  function leave(notify){
    var el = pseudo;
    if (!el) return;
    pseudo = null;
    el.removeAttribute(ATTR);
    var marked = document.querySelectorAll('[' + ANCESTOR + ']');
    for (var i = 0; i < marked.length; i++) marked[i].removeAttribute(ANCESTOR);
    document.documentElement.removeAttribute(ROOT);
    if (notify) { fire(el); report(); }
  }
  window.addEventListener('pagehide', function(){ if (pseudo) leave(true); });
  new MutationObserver(function(){
    if (pseudo && !pseudo.isConnected) leave(true);
  }).observe(document.documentElement, {childList: true, subtree: true});
  function requestPseudo(){ enter(this); return Promise.resolve(); }
  function exitPseudo(orig){
    return function(){
      if (pseudo) { leave(true); return Promise.resolve(); }
      return orig ? orig.apply(this, arguments) : Promise.resolve();
    };
  }
  var EP = Element.prototype;
  EP.requestFullscreen = requestPseudo;
  EP.webkitRequestFullscreen = requestPseudo;
  EP.webkitRequestFullScreen = requestPseudo;
  if (window.HTMLVideoElement) {
    var VP = HTMLVideoElement.prototype;
    VP.webkitEnterFullscreen = requestPseudo;
    VP.webkitEnterFullScreen = requestPseudo;
    VP.webkitExitFullscreen = exitPseudo(null);
    VP.webkitExitFullScreen = exitPseudo(null);
    try {
      Object.defineProperty(VP, 'webkitDisplayingFullscreen', {configurable: true,
        get: function(){ return !!pseudo && (pseudo === this || pseudo.contains(this)); }});
      Object.defineProperty(VP, 'webkitSupportsFullscreen', {configurable: true,
        get: function(){ return true; }});
    } catch (_) {}
  }
  DP.exitFullscreen = exitPseudo(DP.exitFullscreen);
  DP.webkitExitFullscreen = exitPseudo(DP.webkitExitFullscreen);
  DP.webkitCancelFullScreen = exitPseudo(DP.webkitCancelFullScreen);
  function define(name, get){
    try { Object.defineProperty(DP, name, {configurable: true, get: get}); } catch (_) {}
  }
  function pseudoOr(orig){
    return function(){ return pseudo || call(orig); };
  }
  define('fullscreenElement', pseudoOr(nativeFs));
  define('webkitFullscreenElement', pseudoOr(nativeWebkitFs));
  define('webkitCurrentFullScreenElement', pseudoOr(origGet('webkitCurrentFullScreenElement')));
  define('fullscreenEnabled', function(){ return true; });
  define('webkitFullscreenEnabled', function(){ return true; });
  define('fullscreen', function(){ return !!pseudo; });
  define('webkitIsFullScreen', function(){ return !!pseudo; });
  window.addEventListener('keydown', function(e){
    if (pseudo && e.key === 'Escape' && !e.defaultPrevented) leave(true);
  });
})();
''';

const String kOtobanContextMenuScript =
    '''
(function(){
  if (window.__otobanBrowserContextMenu) return;
  window.__otobanBrowserContextMenu = true;
  document.addEventListener('contextmenu', function(e){
    var link = null, linkText = '', image = null;
    for (var n = e.target; n && n.nodeType === 1; n = n.parentElement) {
      var tag = n.tagName;
      if (!image && tag === 'IMG') image = n.currentSrc || n.src || null;
      if (!image && tag === 'PICTURE') {
        var img = n.querySelector('img');
        if (img) image = img.currentSrc || img.src || null;
      }
      if (!link && tag === 'A' && n.href) {
        link = n.href;
        linkText = (n.innerText || n.textContent || '').trim().slice(0, 200);
      }
    }
    if (!link && !image) return;
    e.preventDefault();
    var b = window.flutter_inappwebview;
    if (b && b.callHandler) {
      b.callHandler('$kOtobanContextMenuHandler', {
        link: link, linkText: linkText, image: image,
        x: e.clientX, y: e.clientY
      });
    }
  }, true);
})();
''';

const String kOtobanExitFullscreenScript =
    'if (document.fullscreenElement && document.exitFullscreen) '
    'document.exitFullscreen(); '
    'else if (document.webkitFullscreenElement && document.webkitExitFullscreen) '
    'document.webkitExitFullscreen();';

const String kOtobanFaviconScript = '''
(function(){
  function abs(h){ try { return new URL(h, location.href).href; } catch (e) { return null; } }
  var best = null, bestScore = 1e9;
  var links = document.querySelectorAll('link[rel]');
  for (var i = 0; i < links.length; i++) {
    var l = links[i];
    var rel = (l.getAttribute('rel') || '').toLowerCase().split(/\\s+/);
    if (rel.indexOf('icon') < 0 && rel.indexOf('apple-touch-icon') < 0) continue;
    var href = l.getAttribute('href');
    if (!href) continue;
    var type = (l.getAttribute('type') || '').toLowerCase();
    if (type.indexOf('svg') >= 0 || /\\.svgz?(\\?|#|\$)/i.test(href) ||
        /^data:image\\/svg/i.test(href)) continue;
    var size = 0;
    var m = /(\\d+)x(\\d+)/.exec(l.getAttribute('sizes') || '');
    if (m) size = parseInt(m[1], 10);
    var score = rel.indexOf('icon') >= 0 ? 0 : 1000;
    score += size ? Math.abs(size - 32) : 16;
    if (score < bestScore) { bestScore = score; best = abs(href); }
  }
  if (best) return best;
  if (location.protocol === 'http:' || location.protocol === 'https:') {
    return location.origin + '/favicon.ico';
  }
  return null;
})();
''';

const String kOtobanFindInstallScript = r'''
(function(){
  if (window.__otobanFind) return;
  var MAX = 1000;
  var ranges = [], index = -1;
  var hasHl = typeof CSS !== 'undefined' && CSS.highlights && typeof Highlight !== 'undefined';
  function ensureStyle(){
    if (document.getElementById('otoban-find-style')) return;
    var s = document.createElement('style');
    s.id = 'otoban-find-style';
    s.textContent = '::highlight(otoban-find){background-color:rgba(255,213,0,.55);color:inherit;}' +
      '::highlight(otoban-find-current){background-color:#ff9632;color:#000;}';
    (document.head || document.documentElement).appendChild(s);
  }
  function result(){ return JSON.stringify({count: ranges.length, current: index + 1}); }
  function paint(){
    if (!hasHl) {
      var sel = window.getSelection();
      if (sel) { sel.removeAllRanges(); if (index >= 0) sel.addRange(ranges[index]); }
      return;
    }
    CSS.highlights.set('otoban-find', new Highlight(...ranges));
    if (index >= 0) CSS.highlights.set('otoban-find-current', new Highlight(ranges[index]));
    else CSS.highlights.delete('otoban-find-current');
  }
  function reveal(){
    if (index < 0) return;
    var r = ranges[index];
    var el = r.startContainer.parentElement;
    if (el && el.scrollIntoView) el.scrollIntoView({block: 'center', inline: 'nearest'});
  }
  function clear(){
    ranges = []; index = -1;
    if (hasHl) { CSS.highlights.delete('otoban-find'); CSS.highlights.delete('otoban-find-current'); }
    return result();
  }
  function run(q){
    clear();
    if (!q || !document.body) return result();
    ensureStyle();
    var needle = q.toLowerCase();
    var walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, {
      acceptNode: function(n){
        var p = n.parentElement;
        if (!p) return NodeFilter.FILTER_REJECT;
        var tag = p.tagName;
        if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'NOSCRIPT' || tag === 'TEMPLATE') return NodeFilter.FILTER_REJECT;
        return NodeFilter.FILTER_ACCEPT;
      }
    });
    var node;
    while ((node = walker.nextNode()) && ranges.length < MAX) {
      var hay = node.nodeValue.toLowerCase();
      var from = 0, at;
      while ((at = hay.indexOf(needle, from)) >= 0 && ranges.length < MAX) {
        var r = document.createRange();
        r.setStart(node, at);
        r.setEnd(node, at + needle.length);
        if (r.getClientRects().length) ranges.push(r);
        from = at + needle.length;
      }
    }
    index = ranges.length ? 0 : -1;
    paint(); reveal();
    return result();
  }
  function step(dir){
    if (!ranges.length) return result();
    index = (index + dir + ranges.length) % ranges.length;
    paint(); reveal();
    return result();
  }
  window.__otobanFind = {run: run, step: step, clear: clear};
})();
''';

String otobanFindRunScript(String query) =>
    '$kOtobanFindInstallScript\nwindow.__otobanFind.run(${jsonEncode(query)});';

String otobanFindStepScript({required bool forward}) =>
    '$kOtobanFindInstallScript\nwindow.__otobanFind.step(${forward ? 1 : -1});';

const String kOtobanFindClearScript =
    'window.__otobanFind ? window.__otobanFind.clear() : null;';

typedef OtobanFindResult = ({int count, int current});

OtobanFindResult parseOtobanFindResult(Object? raw) {
  Object? value = raw;
  if (value is String) {
    try {
      value = jsonDecode(value);
    } on FormatException {
      return (count: 0, current: 0);
    }
  }
  if (value is Map) {
    final Object? count = value['count'];
    final Object? current = value['current'];
    if (count is num && current is num) {
      return (count: count.toInt(), current: current.toInt());
    }
  }
  return (count: 0, current: 0);
}
