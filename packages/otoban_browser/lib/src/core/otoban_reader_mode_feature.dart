import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:otoban_reader_document/otoban_reader_document.dart';
import 'package:otoban_web_core/otoban_web_core.dart';

import 'otoban_browser_feature.dart';
import 'otoban_browser_strings.dart';
import 'otoban_browser_tab.dart';
import 'otoban_browser_tabs_controller.dart';
import '../ui/otoban_browser_icons.dart';

/// Captures doctype + rendered outerHTML from the active WebView document.
const String kOtobanPageHtmlScript =
    '(function(){var d=document.doctype;'
    'var dt=d?"<!DOCTYPE "+d.name+">":"";'
    'return dt+document.documentElement.outerHTML;})()';

typedef OtobanReaderModeExtractor =
    Future<WebArticle> Function(Uint8List html, Uri url);

typedef OtobanReaderNoticeCallback =
    void Function(String message, {bool isWarning});

/// Reader-mode browser feature adapted from Fushi's WebBrowserReaderModeFeature,
/// decoupled from WidgetRef, FushiToast, and bookshelf persistence.
class OtobanReaderModeFeature extends OtobanBrowserFeature {
  OtobanReaderModeFeature({
    required OtobanBrowserStrings strings,
    OtobanReaderModeExtractor? extractor,
    OtobanReaderNoticeCallback? onNotice,
    OtobanErrorLogger? onError,
  }) : _strings = strings,
       _extract = extractor ?? _defaultExtract,
       _onNotice = onNotice,
       _onError = onError;

  static Future<WebArticle> _defaultExtract(Uint8List html, Uri url) =>
      WebArticleExtractor.extract(html, url);

  final OtobanBrowserStrings _strings;
  final OtobanReaderModeExtractor _extract;
  final OtobanReaderNoticeCallback? _onNotice;
  final OtobanErrorLogger? _onError;
  final Set<String> _activeTabs = <String>{};
  final Set<String> _busy = <String>{};
  final OtobanBrowserFeatureNotifier _changes = OtobanBrowserFeatureNotifier();

  @override
  String get id => 'reader-mode';

  bool isActive(OtobanBrowserTab tab) => _activeTabs.contains(tab.id);

  @override
  Listenable get actionsChanged => _changes;

  @override
  Future<void> onLoadStop(
    OtobanBrowserTab tab,
    InAppWebViewController controller,
    Uri? url,
  ) async {
    if (_activeTabs.remove(tab.id)) _changes.notify();
  }

  @override
  void onTabClosed(OtobanBrowserTab tab) {
    _activeTabs.remove(tab.id);
    _busy.remove(tab.id);
  }

  Future<void> _enter(BuildContext context, OtobanBrowserTab tab) async {
    final InAppWebViewController? controller = tab.controller;
    final Uri? url = tab.url;
    if (controller == null || url == null || !_busy.add(tab.id)) return;
    _changes.notify();
    try {
      final Object? rawHtml = await controller.evaluateJavascript(
        source: kOtobanPageHtmlScript,
      );
      if (rawHtml is! String || rawHtml.isEmpty) {
        _onNotice?.call(_strings.readerModeEmpty, isWarning: true);
        return;
      }
      final Uint8List html = Uint8List.fromList(utf8.encode(rawHtml));
      final WebArticle article = await _extract(html, url);
      if (!otobanReaderModeAccepts(article)) {
        _onNotice?.call(_strings.readerModeEmpty, isWarning: true);
        return;
      }
      if (!context.mounted) return;
      final OtobanReaderTheme theme = otobanReaderThemeOf(context);
      await controller.evaluateJavascript(
        source: buildOtobanReaderInstallScript(
          bodyHtml: buildOtobanReaderBody(article, siteName: url.host),
          css: buildOtobanReaderCss(theme),
        ),
      );
      if (tab.url != url) return;
      _activeTabs.add(tab.id);
    } on Object catch (error, stack) {
      _onError?.call('OtobanReaderMode.enter', error, stack);
      _onNotice?.call(_strings.readerModeEmpty, isWarning: true);
    } finally {
      _busy.remove(tab.id);
      _changes.notify();
    }
  }

  Future<void> _exit(OtobanBrowserTab tab) async {
    _activeTabs.remove(tab.id);
    _changes.notify();
    try {
      await tab.controller?.reload();
    } on Object catch (error, stack) {
      _onError?.call('OtobanReaderMode.exit', error, stack);
    }
  }

  @override
  List<OtobanBrowserAction> actions(
    BuildContext context,
    OtobanBrowserTab tab,
  ) {
    final bool active = isActive(tab);
    final bool busy = _busy.contains(tab.id);
    final bool canEnter =
        !busy &&
        !tab.loading &&
        tab.controller != null &&
        otobanReaderModeSupportsUrl(tab.url);
    return <OtobanBrowserAction>[
      OtobanBrowserAction(
        id: 'reader-mode',
        icon: Icons.chrome_reader_mode_outlined,
        iconSlot: OtobanBrowserIcon.readerMode,
        label: active ? _strings.readerModeExit : _strings.readerModeEnter,
        selected: active,
        placement: OtobanBrowserActionPlacement.toolbar,
        priority: 60,
        onPressed: active
            ? () => unawaited(_exit(tab))
            : canEnter
            ? () => unawaited(_enter(context, tab))
            : null,
      ),
    ];
  }

  @override
  void dispose() {
    _activeTabs.clear();
    _busy.clear();
    _changes.dispose();
  }
}

OtobanReaderTheme otobanReaderThemeOf(BuildContext context) {
  final ThemeData theme = Theme.of(context);
  final ColorScheme scheme = theme.colorScheme;
  return OtobanReaderTheme(
    background: otobanCssColor(scheme.surface),
    text: otobanCssColor(scheme.onSurface),
    muted: otobanCssColor(scheme.onSurfaceVariant),
    accent: otobanCssColor(scheme.primary),
    dark: theme.brightness == Brightness.dark,
  );
}

String otobanCssColor(Color c) {
  String hex(double v) =>
      (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${hex(c.r)}${hex(c.g)}${hex(c.b)}';
}
