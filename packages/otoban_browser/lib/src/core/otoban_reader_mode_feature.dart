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
import 'otoban_reader_dom.dart';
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
       _extract = extractor,
       _onNotice = onNotice,
       _onError = onError;

  static const _timeout = Duration(seconds: 10);

  final OtobanBrowserStrings _strings;
  final OtobanReaderModeExtractor? _extract;
  final OtobanReaderNoticeCallback? _onNotice;
  final OtobanErrorLogger? _onError;
  final Set<String> _activeTabs = <String>{};
  final Map<String, Object> _busy = {};
  final OtobanBrowserFeatureNotifier _changes = OtobanBrowserFeatureNotifier();

  @override
  String get id => 'reader-mode';

  bool isActive(OtobanBrowserTab tab) => _activeTabs.contains(tab.id);

  @override
  Listenable get actionsChanged => _changes;

  bool isBusy(OtobanBrowserTab tab) => _busy.containsKey(tab.id);

  void _reset(OtobanBrowserTab tab) {
    final pending = _busy.remove(tab.id);
    if (_activeTabs.remove(tab.id) || pending != null) _changes.notify();
  }

  @override
  void onUrlChanged(
    BuildContext context,
    OtobanBrowserTab tab,
    InAppWebViewController controller,
    Uri? url,
  ) => _reset(tab);

  @override
  Future<void> onLoadStop(
    OtobanBrowserTab tab,
    InAppWebViewController controller,
    Uri? url,
  ) async => _reset(tab);

  @override
  void onTabClosed(OtobanBrowserTab tab) {
    _activeTabs.remove(tab.id);
    _busy.remove(tab.id);
  }

  @override
  void onWebViewDisposed(OtobanBrowserTab tab) => onTabClosed(tab);

  @override
  void onTabActiveChanged(OtobanBrowserTab tab, {required bool active}) {
    if (!active) _busy.remove(tab.id);
  }

  Future<WebArticle> _article(
    InAppWebViewController controller,
    Uri url,
  ) async {
    final extractor = _extract;
    if (extractor == null) {
      try {
        // Avoid copying a whole document across the bridge on hosts without FFI.
        FushiWebCoreLibrary.instance;
      } on NativeLibraryUnavailableError {
        final snapshot = await controller.evaluateJavascript(
          source: kOtobanReaderDomScript,
        );
        return otobanReaderDomArticle(snapshot, url);
      }
    }
    final html = await controller.evaluateJavascript(
      source: kOtobanPageHtmlScript,
    );
    if (html is! String || html.trim().isEmpty) throw const FormatException();
    return (extractor ?? WebArticleExtractor.extract)(utf8.encode(html), url);
  }

  Future<void> _toggle(BuildContext context, OtobanBrowserTab tab) async {
    final controller = tab.controller;
    final url = tab.url;
    if (controller == null || url == null || isBusy(tab) || tab.loading) return;
    final exiting = isActive(tab);
    final token = Object();
    _busy[tab.id] = token;
    _changes.notify();
    bool current() =>
        identical(_busy[tab.id], token) &&
        identical(tab.controller, controller) &&
        tab.url == url &&
        context.mounted;
    try {
      if (exiting) {
        await controller.reload().timeout(_timeout);
        if (current()) _activeTabs.remove(tab.id);
        return;
      }
      final article = await _article(controller, url).timeout(_timeout);
      if (!context.mounted || !current()) return;
      if (!otobanReaderModeAccepts(article)) throw const FormatException();
      final installed = await controller
          .evaluateJavascript(
            source: buildOtobanReaderInstallScript(
              bodyHtml: buildOtobanReaderBody(article, siteName: url.host),
              css: buildOtobanReaderCss(otobanReaderThemeOf(context)),
            ),
          )
          .timeout(_timeout);
      if (!current()) return;
      if (installed != true && installed != 1) {
        throw StateError('Reader document installation failed');
      }
      _activeTabs.add(tab.id);
    } on Object catch (error, stack) {
      if (!current()) return;
      _onError?.call(
        exiting ? 'OtobanReaderMode.exit' : 'OtobanReaderMode.enter',
        error,
        stack,
      );
      _onNotice?.call(switch (error) {
        TimeoutException() => _strings.readerModeTimeout,
        FormatException() => _strings.readerModeEmpty,
        _ => _strings.readerModeFailed,
      }, isWarning: true);
    } finally {
      if (identical(_busy[tab.id], token)) {
        _busy.remove(tab.id);
        _changes.notify();
      }
    }
  }

  @override
  List<OtobanBrowserAction> actions(
    BuildContext context,
    OtobanBrowserTab tab,
  ) {
    final bool active = isActive(tab);
    final bool busy = isBusy(tab);
    final bool canToggle =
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
        onPressed: canToggle ? () => unawaited(_toggle(context, tab)) : null,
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
