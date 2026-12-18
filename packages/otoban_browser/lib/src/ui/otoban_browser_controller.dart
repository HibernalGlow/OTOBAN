import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/otoban_browser_feature.dart';
import '../core/otoban_browser_sites.dart';
import '../core/otoban_browser_store.dart';
import '../core/otoban_browser_strings.dart';
import '../core/otoban_browser_tab.dart';
import '../core/otoban_browser_tabs_controller.dart';
import '../core/otoban_memory_browser_store.dart';
import '../core/otoban_reader_mode_feature.dart';
import '../core/otoban_site_settings.dart';
import '../media/otoban_media_models.dart';
import '../media/otoban_media_scanner.dart';

/// Testable runner override for active-tab DOM media scanning.
typedef OtobanTabMediaScanRunner =
    Future<OtobanMediaScanResult> Function(OtobanBrowserTab tab);

/// Optional delegation seam for WebView navigation commands in widget tests.
abstract interface class OtobanTabCommandDelegate {
  Future<void> loadUrl(OtobanBrowserTab tab, Uri url);
  Future<bool> goBack(OtobanBrowserTab tab);
  Future<bool> goForward(OtobanBrowserTab tab);
  Future<void> reload(OtobanBrowserTab tab);
  Future<void> stopLoading(OtobanBrowserTab tab);
}

/// Programmatic controller backing an [OtobanBrowser] instance.
///
/// Decoupled from Riverpod/AppModel so callers can pass it optionally or let
/// [OtobanBrowser] create and manage one automatically.
class OtobanBrowserController extends ChangeNotifier {
  OtobanBrowserController({
    OtobanBrowserStore? store,
    OtobanBrowserPreferences? preferences,
    OtobanSiteSettings? siteSettings,
    OtobanBrowserStrings strings = const OtobanBrowserStrings(),
    OtobanMediaScanner mediaScanner = const OtobanMediaScanner(),
    OtobanReaderModeExtractor? readerModeExtractor,
    List<OtobanBrowserFeature> extraFeatures = const <OtobanBrowserFeature>[],
    OtobanIncognitoDelegate? incognitoDelegate,
    OtobanTabMediaScanRunner? mediaScanRunner,
    OtobanTabCommandDelegate? commandDelegate,
    OtobanCookieHeaderLookup? cookieHeaderLookup,
    int maxLiveTabs = kOtobanMaxLiveTabs,
  }) : store = store ?? MemoryOtobanBrowserStore(),
       preferences = preferences ?? OtobanBrowserPreferences(),
       siteSettings = siteSettings ?? OtobanSiteSettings(),
       _strings = strings,
       _mediaScanner = mediaScanner,
       _mediaScanRunner = mediaScanRunner,
       _commandDelegate = commandDelegate,
       _cookieHeaderLookup = cookieHeaderLookup {
    readerMode = OtobanReaderModeFeature(
      strings: _strings,
      extractor: readerModeExtractor,
      onNotice: (message, {isWarning = false}) => _readerNotices.add(message),
    );
    features = List<OtobanBrowserFeature>.unmodifiable(<OtobanBrowserFeature>[
      readerMode,
      ...extraFeatures,
    ]);
    tabs = OtobanTabsController(
      store: this.store,
      features: features,
      maxLiveTabs: maxLiveTabs,
      incognitoDelegate: incognitoDelegate,
    );
    tabs.addListener(notifyListeners);
    this.preferences.addListener(notifyListeners);
  }

  final OtobanBrowserStore store;
  final OtobanBrowserPreferences preferences;
  final OtobanSiteSettings siteSettings;
  final OtobanBrowserStrings _strings;
  final OtobanMediaScanner _mediaScanner;
  final OtobanTabMediaScanRunner? _mediaScanRunner;
  final OtobanTabCommandDelegate? _commandDelegate;
  final OtobanCookieHeaderLookup? _cookieHeaderLookup;

  final _readerNotices = StreamController<String>.broadcast();
  Stream<String> get readerNotices => _readerNotices.stream;

  late final OtobanReaderModeFeature readerMode;
  late final List<OtobanBrowserFeature> features;
  late final OtobanTabsController tabs;

  bool _disposed = false;

  OtobanBrowserTab? get activeTab => tabs.activeTab;

  void navigateTo(Uri url, {OtobanBrowserTab? tab}) {
    final OtobanBrowserTab? target = tab ?? activeTab;
    if (target == null) {
      tabs.openTab(url, activate: true);
      return;
    }
    target.setError(null);
    target.update(url: url, loading: true, progress: 0);
    final OtobanTabCommandDelegate? delegate = _commandDelegate;
    if (delegate != null) {
      unawaited(delegate.loadUrl(target, url));
      return;
    }
    final InAppWebViewController? controller = target.controller;
    if (controller != null) {
      unawaited(
        controller.loadUrl(urlRequest: URLRequest(url: WebUri.uri(url))),
      );
    }
  }

  /// Resolves user text (URL or search query) and loads it in the active tab.
  Uri? submitInput(String input, {OtobanBrowserTab? tab}) {
    final Uri? resolved = resolveOtobanBrowserInput(
      input,
      preferences.searchProvider,
    );
    if (resolved == null) return null;
    navigateTo(resolved, tab: tab);
    return resolved;
  }

  Future<bool> goBack({OtobanBrowserTab? tab}) async {
    final OtobanBrowserTab? target = tab ?? activeTab;
    if (target == null) return false;
    final OtobanTabCommandDelegate? delegate = _commandDelegate;
    if (delegate != null) {
      return delegate.goBack(target);
    }
    final InAppWebViewController? controller = target.controller;
    if (controller == null) return false;
    if (!await controller.canGoBack()) return false;
    await controller.goBack();
    return true;
  }

  Future<bool> goForward({OtobanBrowserTab? tab}) async {
    final OtobanBrowserTab? target = tab ?? activeTab;
    if (target == null) return false;
    final OtobanTabCommandDelegate? delegate = _commandDelegate;
    if (delegate != null) {
      return delegate.goForward(target);
    }
    final InAppWebViewController? controller = target.controller;
    if (controller == null) return false;
    if (!await controller.canGoForward()) return false;
    await controller.goForward();
    return true;
  }

  Future<void> reload({OtobanBrowserTab? tab}) async {
    final OtobanBrowserTab? target = tab ?? activeTab;
    if (target == null) return;
    target.setError(null);
    final OtobanTabCommandDelegate? delegate = _commandDelegate;
    if (delegate != null) {
      await delegate.reload(target);
      return;
    }
    final InAppWebViewController? controller = target.controller;
    if (controller != null) {
      await controller.reload();
    } else if (target.url != null) {
      target.update(loading: true, progress: 0);
    }
  }

  Future<void> stopLoading({OtobanBrowserTab? tab}) async {
    final OtobanBrowserTab? target = tab ?? activeTab;
    if (target == null) return;
    final OtobanTabCommandDelegate? delegate = _commandDelegate;
    if (delegate != null) {
      await delegate.stopLoading(target);
      return;
    }
    await target.controller?.stopLoading();
  }

  OtobanBrowserTab openTab(
    Uri? url, {
    String? openerId,
    bool incognito = false,
    bool activate = true,
  }) => tabs.openTab(
    url,
    openerId: openerId,
    incognito: incognito,
    activate: activate,
  );

  void closeTab(OtobanBrowserTab tab) => tabs.closeTab(tab);

  /// Scans currently rendered DOM media (images and directly playable videos),
  /// strictly filtering out `blob:`, MSE, and DRM/EME streams.
  Future<OtobanMediaScanResult> scanActiveTabMedia() async {
    final OtobanBrowserTab? tab = activeTab;
    if (tab == null) {
      return OtobanMediaScanResult(
        pageUri: Uri.parse('about:blank'),
        pageTitle: '',
        items: const <OtobanMediaItem>[],
      );
    }
    if (_mediaScanRunner != null) {
      return _mediaScanRunner(tab);
    }
    final InAppWebViewController? controller = tab.controller;
    final Uri pageUri = tab.url ?? Uri.parse('about:blank');
    if (controller == null) {
      return OtobanMediaScanResult(
        pageUri: pageUri,
        pageTitle: tab.title,
        referer: pageUri,
        items: const <OtobanMediaItem>[],
      );
    }
    final OtobanCookieHeaderLookup? cookieLookup =
        tab.incognito || !_mediaScanner.options.includeCookies
        ? null
        : (_cookieHeaderLookup ?? _defaultCookieLookup);
    return _mediaScanner.scanWebView(
      controller,
      fallbackPageUri: pageUri,
      fallbackTitle: tab.title,
      cookieHeader: cookieLookup,
    );
  }

  static Future<String?> _defaultCookieLookup(Uri mediaUri) =>
      otobanWebViewCookieLookup(mediaUri, incognito: false);

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    tabs.removeListener(notifyListeners);
    preferences.removeListener(notifyListeners);
    tabs.dispose();
    for (final OtobanBrowserFeature f in features) {
      f.dispose();
    }
    unawaited(_readerNotices.close());
    super.dispose();
  }
}
