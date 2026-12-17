import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

bool otobanDesktopModeSupportedOn(TargetPlatform platform) =>
    platform == TargetPlatform.android || platform == TargetPlatform.iOS;

bool otobanDesktopModeSupported() =>
    otobanDesktopModeSupportedOn(defaultTargetPlatform);

const String kOtobanFallbackDesktopUserAgent =
    'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36';

String otobanDesktopUserAgentFrom(String? mobileUserAgent) {
  final String ua = mobileUserAgent?.trim() ?? '';
  final RegExpMatch? chrome = RegExp(r'Chrome/[\d.]+').firstMatch(ua);
  if (chrome == null) return kOtobanFallbackDesktopUserAgent;
  return 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) ${chrome.group(0)} Safari/537.36';
}

String? otobanUserAgentFor({
  required TargetPlatform platform,
  required bool desktopMode,
  required String? defaultUserAgent,
}) {
  if (platform != TargetPlatform.android) return null;
  if (!desktopMode) {
    final String ua = defaultUserAgent?.trim() ?? '';
    return ua.isEmpty ? null : ua;
  }
  return otobanDesktopUserAgentFrom(defaultUserAgent);
}

enum OtobanTextZoomMode { nativeTextZoom, textSizeAdjust, cssZoom }

OtobanTextZoomMode otobanTextZoomModeOn(TargetPlatform platform) =>
    switch (platform) {
      TargetPlatform.android => OtobanTextZoomMode.nativeTextZoom,
      TargetPlatform.iOS => OtobanTextZoomMode.textSizeAdjust,
      _ => OtobanTextZoomMode.cssZoom,
    };

const String _kTextZoomStyleId = 'otoban-browser-text-zoom';

String? otobanTextZoomScript(int percent, OtobanTextZoomMode mode) {
  final String css = switch (mode) {
    OtobanTextZoomMode.nativeTextZoom => '',
    OtobanTextZoomMode.textSizeAdjust =>
      percent == 100
          ? ''
          : 'html{-webkit-text-size-adjust:$percent% !important;'
                'text-size-adjust:$percent% !important;}',
    OtobanTextZoomMode.cssZoom =>
      percent == 100 ? '' : 'html{zoom:$percent% !important;}',
  };
  if (mode == OtobanTextZoomMode.nativeTextZoom) return null;
  return _styleScript(_kTextZoomStyleId, css);
}

const String _kForceDarkStyleId = 'otoban-browser-force-dark';

String otobanForceDarkScript({required bool enabled}) {
  if (!enabled) return _styleScript(_kForceDarkStyleId, '');
  const String css =
      'html{filter:invert(1) hue-rotate(180deg) !important;'
      'background:#fff !important;}'
      'img,picture,video,canvas,iframe,svg image,embed,object,'
      '[style*="background-image"]{filter:invert(1) hue-rotate(180deg) !important;}';
  return '''
(function(){
  function lum(c){
    var m = /rgba?\\(([\\d.]+),\\s*([\\d.]+),\\s*([\\d.]+)(?:,\\s*([\\d.]+))?/.exec(c || '');
    if (!m) return null;
    if (m[4] !== undefined && parseFloat(m[4]) < 0.1) return null;
    return (0.2126 * m[1] + 0.7152 * m[2] + 0.0722 * m[3]) / 255;
  }
  function pageIsDark(){
    try {
      var meta = document.querySelector('meta[name="color-scheme"]');
      var cs = getComputedStyle(document.documentElement).colorScheme || '';
      if (/dark/.test(cs) && !/light/.test(cs)) return true;
      if (meta && /^\\s*dark\\s*\$/.test(meta.content || '')) return true;
      var l = lum(getComputedStyle(document.body || document.documentElement).backgroundColor);
      if (l === null) l = lum(getComputedStyle(document.documentElement).backgroundColor);
      return l !== null && l < 0.4;
    } catch (e) { return false; }
  }
  var id = '$_kForceDarkStyleId';
  var old = document.getElementById(id);
  if (old) old.remove();
  if (pageIsDark()) return;
  ${_styleScript(_kForceDarkStyleId, css)}
})();
''';
}

String _styleScript(String id, String css) =>
    '''
(function(){
  var id = ${jsonEncode(id)};
  var css = ${jsonEncode(css)};
  var el = document.getElementById(id);
  if (!css) { if (el) el.remove(); return; }
  if (!el) {
    el = document.createElement('style');
    el.id = id;
    (document.head || document.documentElement).appendChild(el);
  }
  el.textContent = css;
})();
''';

const String kOtobanPageStyleScriptGroup = 'otoban-browser-page-style';

String otobanPageStyleScript({
  required TargetPlatform platform,
  required int textZoom,
  required bool forceDark,
}) {
  final StringBuffer out = StringBuffer();
  final String? zoom = otobanTextZoomScript(
    textZoom,
    otobanTextZoomModeOn(platform),
  );
  if (zoom != null) out.writeln(zoom);
  out.writeln(otobanForceDarkScript(enabled: forceDark));
  return out.toString();
}

UserScript otobanPageStyleUserScript({
  required TargetPlatform platform,
  required int textZoom,
  required bool forceDark,
}) => UserScript(
  groupName: kOtobanPageStyleScriptGroup,
  source: otobanPageStyleScript(
    platform: platform,
    textZoom: textZoom,
    forceDark: forceDark,
  ),
  injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
);

Future<void> applyOtobanPageStyle(
  InAppWebViewController controller, {
  required TargetPlatform platform,
  required int textZoom,
  required bool forceDark,
}) async {
  await controller.removeUserScriptsByGroupName(
    groupName: kOtobanPageStyleScriptGroup,
  );
  await controller.addUserScript(
    userScript: otobanPageStyleUserScript(
      platform: platform,
      textZoom: textZoom,
      forceDark: forceDark,
    ),
  );
  await controller.evaluateJavascript(
    source: otobanPageStyleScript(
      platform: platform,
      textZoom: textZoom,
      forceDark: forceDark,
    ),
  );
}

void applyOtobanPageSettings(
  InAppWebViewSettings settings, {
  required TargetPlatform platform,
  required bool desktopMode,
  required int textZoom,
  required bool forceDark,
  required String? defaultUserAgent,
}) {
  final String? userAgent = otobanUserAgentFor(
    platform: platform,
    desktopMode: desktopMode,
    defaultUserAgent: defaultUserAgent,
  );
  if (userAgent != null) settings.userAgent = userAgent;
  if (platform == TargetPlatform.android) {
    settings.useWideViewPort = true;
    settings.loadWithOverviewMode = desktopMode;
    settings.textZoom = textZoom;
  }
  if (platform == TargetPlatform.iOS) {
    settings.preferredContentMode = desktopMode
        ? UserPreferredContentMode.DESKTOP
        : UserPreferredContentMode.RECOMMENDED;
  }
}

class OtobanFullscreenZoomGuard {
  static const double tolerance = 0.01;

  double? _scale;
  double? _scaleBeforeFullscreen;
  bool _fullscreen = false;
  bool _restoring = false;

  bool get restoring => _restoring;

  double? onScaleChanged(double newScale) {
    if (!newScale.isFinite || newScale <= 0) return null;
    _scale = newScale;
    if (_fullscreen || !_restoring) return null;
    return _correction();
  }

  void onEnterFullscreen() {
    if (_fullscreen) return;
    _fullscreen = true;
    _restoring = false;
    _scaleBeforeFullscreen = _scale;
  }

  double? onExitFullscreen() {
    if (!_fullscreen) return null;
    _fullscreen = false;
    _restoring = _scaleBeforeFullscreen != null;
    return _restoring ? _correction() : null;
  }

  void stop() => _restoring = false;

  void reset() {
    _fullscreen = false;
    _restoring = false;
    _scaleBeforeFullscreen = null;
  }

  double? _correction() {
    final double? target = _scaleBeforeFullscreen;
    final double? current = _scale;
    if (target == null || current == null) return null;
    final double factor = target / current;
    if ((factor - 1).abs() < tolerance) return null;
    return factor;
  }
}
