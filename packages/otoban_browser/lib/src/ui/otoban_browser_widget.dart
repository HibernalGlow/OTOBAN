import 'dart:async';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/otoban_browser_feature.dart';
import '../core/otoban_browser_fullscreen.dart';
import '../core/otoban_browser_sites.dart';
import '../core/otoban_browser_store.dart';
import '../core/otoban_browser_strings.dart';
import '../core/otoban_browser_suggestions.dart';
import '../core/otoban_browser_tab.dart';
import '../core/otoban_browser_tab_host.dart';
import '../core/otoban_browser_tabs_controller.dart';
import '../core/otoban_reader_mode_feature.dart';
import '../core/otoban_site_settings.dart';
import '../core/otoban_state_resource_scope.dart';
import '../media/otoban_media_models.dart';
import '../media/otoban_media_picker_sheet.dart';
import '../media/otoban_media_scanner.dart';
import '../tab_view/otoban_adblock_wiring.dart';
import '../tab_view/otoban_page_scripts.dart';
import '../tab_view/otoban_page_settings.dart';
import '../tab_view/otoban_tab_view.dart';
import '../tab_view/otoban_webview_guards.dart';
import 'otoban_address_bar.dart';
import 'otoban_browser_controller.dart';
import 'otoban_browser_data_sheets.dart';
import 'otoban_browser_icons.dart';
import 'otoban_browser_layout.dart';
import 'otoban_error_view.dart';
import 'otoban_find_bar.dart';
import 'otoban_menus.dart';
import 'otoban_tab_lists.dart';

/// Embeddable Fushi-derived browser component with tab management, navigation
/// chrome, reader mode, and multi-select DOM media extraction for Reader hosts.
class OtobanBrowser extends StatefulWidget {
  const OtobanBrowser({
    super.key,
    required this.initialUrl,
    required this.onSendToReader,
    this.controller,
    this.store,
    this.preferences,
    this.siteSettings,
    this.strings = const OtobanBrowserStrings(),
    this.adblockPolicy,
    this.features = const <OtobanBrowserFeature>[],
    this.incognitoAvailable = true,
    this.incognitoDelegate,
    this.incognitoEnvironment,
    this.regularEnvironment,
    this.mediaScanner = const OtobanMediaScanner(),
    this.mediaScanRunner,
    this.commandDelegate,
    this.cookieHeaderLookup,
    this.readerModeExtractor,
    this.customNewWindowDecline,
    this.onOpenExternalUrl,
    this.onDownloadRequest,
    this.onRequestExitBrowser,
    this.iconBuilder,
    this.webViewBuilder,
    this.toolbarTrailing,
    this.enableNetworkImages = true,
  });

  final Uri initialUrl;
  final ValueChanged<OtobanMediaCollection> onSendToReader;
  final OtobanBrowserController? controller;
  final OtobanBrowserStore? store;
  final OtobanBrowserPreferences? preferences;
  final OtobanSiteSettings? siteSettings;
  final OtobanBrowserStrings strings;
  final OtobanAdblockPolicy? adblockPolicy;
  final List<OtobanBrowserFeature> features;
  final bool incognitoAvailable;
  final OtobanIncognitoDelegate? incognitoDelegate;
  final WebViewEnvironment? incognitoEnvironment;
  final WebViewEnvironment? regularEnvironment;
  final OtobanMediaScanner mediaScanner;
  final OtobanTabMediaScanRunner? mediaScanRunner;
  final OtobanTabCommandDelegate? commandDelegate;
  final OtobanCookieHeaderLookup? cookieHeaderLookup;
  final OtobanReaderModeExtractor? readerModeExtractor;
  final OtobanDeclineNewWindowHook? customNewWindowDecline;
  final ValueChanged<Uri>? onOpenExternalUrl;
  final void Function(Uri url, DownloadStartRequest request)? onDownloadRequest;
  final VoidCallback? onRequestExitBrowser;
  final OtobanBrowserIconBuilder? iconBuilder;
  final OtobanTabWebViewBuilder? webViewBuilder;
  final Widget? toolbarTrailing;
  final bool enableNetworkImages;

  @override
  State<OtobanBrowser> createState() => OtobanBrowserState();
}

class OtobanBrowserState extends State<OtobanBrowser>
    with OtobanStateResourceScope<OtobanBrowser>
    implements OtobanBrowserTabHost {
  static final ValueNotifier<double> _idleProgress = ValueNotifier<double>(1);

  late OtobanBrowserController _controller;
  late bool _ownsController;
  late OtobanSuggestionsController _suggestions;
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final TextEditingController _addressController = TextEditingController();
  final FocusNode _addressFocusNode = FocusNode();
  final TextEditingController _findController = TextEditingController();
  final FocusNode _findFocusNode = FocusNode();

  List<OtobanSuggestion> _currentSuggestions = const <OtobanSuggestion>[];
  OtobanBrowserTab? _observedTab;
  bool _gridOpen = false;
  bool _drawerOpen = false;
  bool _scanningMedia = false;
  bool _isBookmarked = false;
  bool _addressEditing = false;
  OtobanCollapseState _collapseState = OtobanCollapseState.expanded;
  int _findCount = 0;
  int _findCurrent = 0;
  Timer? _findDebounce;
  OtobanMediaScanResult? _pendingScanResult;

  @override
  OtobanBrowserStore get store => _controller.store;

  @override
  OtobanBrowserPreferences get preferences => _controller.preferences;

  @override
  OtobanSiteSettings get siteSettings => _controller.siteSettings;

  @override
  OtobanBrowserStrings get strings => widget.strings;

  @override
  List<OtobanBrowserFeature> get features => _controller.features;

  @override
  void initState() {
    super.initState();
    _initController();
    _addressFocusNode.addListener(_onAddressFocusChanged);
    onTeardown(() {
      _addressFocusNode.removeListener(_onAddressFocusChanged);
      _addressController.dispose();
      _addressFocusNode.dispose();
      _findController.dispose();
      _findFocusNode.dispose();
      _findDebounce?.cancel();
      _pendingScanResult?.release();
      _pendingScanResult = null;
      _suggestions.dispose();
      if (_ownsController) {
        _controller.dispose();
      }
    });
  }

  void _initController() {
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ??
        OtobanBrowserController(
          store: widget.store,
          preferences: widget.preferences,
          siteSettings: widget.siteSettings,
          strings: widget.strings,
          mediaScanner: widget.mediaScanner,
          readerModeExtractor: widget.readerModeExtractor,
          extraFeatures: widget.features,
          incognitoDelegate: widget.incognitoDelegate,
          mediaScanRunner: widget.mediaScanRunner,
          commandDelegate: widget.commandDelegate,
          cookieHeaderLookup: widget.cookieHeaderLookup,
        );
    _suggestions = OtobanSuggestionsController(
      store: _controller.store,
      provider: () => _controller.preferences.searchProvider,
    );
    ownSubscription(
      _suggestions.suggestions.listen((List<OtobanSuggestion> list) {
        if (!mounted) return;
        setState(() => _currentSuggestions = list);
      }),
      slot: #suggestions,
    );
    listenTo(_controller, _onControllerChanged, slot: #controller);
    if (_controller.tabs.isEmpty) {
      _controller.tabs.openTab(widget.initialUrl, activate: true);
    }
    _bindActiveTab();
  }

  @override
  void didUpdateWidget(covariant OtobanBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (_ownsController) _controller.dispose();
      _initController();
    } else if (oldWidget.initialUrl != widget.initialUrl &&
        _controller.activeTab?.url != widget.initialUrl) {
      _controller.navigateTo(widget.initialUrl);
    }
  }

  void _onControllerChanged() {
    _bindActiveTab();
    if (mounted) setState(() {});
  }

  void _bindActiveTab() {
    final OtobanBrowserTab? next = _controller.activeTab;
    if (!identical(next, _observedTab)) {
      _observedTab = next;
      listenTo(next, _onActiveTabChanged, slot: #activeTab);
      _syncAddressText(next?.url);
      _collapseState = OtobanCollapseState.expanded;
      unawaited(_refreshBookmarkState(next?.url));
    }
  }

  void _onActiveTabChanged() {
    if (!_addressFocusNode.hasFocus) {
      _syncAddressText(_observedTab?.url);
    }
    unawaited(_refreshBookmarkState(_observedTab?.url));
    if (mounted) setState(() {});
  }

  void _syncAddressText(Uri? url) {
    final String text = url?.toString() ?? '';
    if (_addressController.text != text) {
      _addressController.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
  }

  Future<void> _refreshBookmarkState(Uri? url) async {
    if (url == null) {
      if (_isBookmarked && mounted) setState(() => _isBookmarked = false);
      return;
    }
    final OtobanBookmark? existing = await store.bookmarkForUrl(url);
    if (!mounted) return;
    final bool next = existing != null;
    if (next != _isBookmarked) setState(() => _isBookmarked = next);
  }

  void _onAddressFocusChanged() {
    if (_addressFocusNode.hasFocus) {
      _addressEditing = true;
      final String current = _observedTab?.url?.toString() ?? '';
      _addressController.value = TextEditingValue(
        text: current,
        selection: TextSelection(baseOffset: 0, extentOffset: current.length),
      );
    } else {
      _addressEditing = false;
      _currentSuggestions = const <OtobanSuggestion>[];
      _syncAddressText(_observedTab?.url);
    }
    if (mounted) setState(() {});
  }

  void _beginAddressEdit() {
    if (_addressEditing) {
      _addressFocusNode.requestFocus();
      return;
    }
    final String current = _observedTab?.url?.toString() ?? '';
    _addressController.value = TextEditingValue(
      text: current,
      selection: TextSelection(baseOffset: 0, extentOffset: current.length),
    );
    setState(() => _addressEditing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _addressFocusNode.requestFocus();
    });
  }

  @override
  OtobanBrowserTab openTab(
    Uri? url, {
    String? openerId,
    int? windowId,
    bool incognito = false,
    bool activate = true,
  }) => _controller.tabs.openTab(
    url,
    openerId: openerId,
    windowId: windowId,
    incognito: incognito,
    activate: activate,
  );

  @override
  void closeTab(OtobanBrowserTab tab) => _controller.tabs.closeTab(tab);

  @override
  bool isActive(OtobanBrowserTab tab) => _controller.tabs.isActive(tab);

  @override
  void onContentScrolled(
    OtobanBrowserTab tab, {
    required int y,
    required int dy,
  }) {
    if (!identical(tab, _controller.activeTab) || !mounted) return;
    final Size size = MediaQuery.sizeOf(context);
    final OtobanShellLayout layout = otobanLayoutFor(
      width: size.width,
      height: size.height,
      style: preferences.tabStyle,
      sidebarOpen: preferences.sidebarOpen,
      tabCount: _controller.tabs.length,
    );
    final OtobanCollapseState next = otobanNextCollapseState(
      current: _collapseState,
      enabled: preferences.collapseOnScroll,
      canCollapse: !_addressFocusNode.hasFocus && !(tab.findOpen),
      y: y,
      dy: dy,
      tabPresentation: layout.tabs,
    );
    if (next != _collapseState) {
      setState(() => _collapseState = next);
    }
  }

  @override
  void onFullscreenChanged(OtobanBrowserTab tab, {required bool fullscreen}) {
    if (!identical(tab, _controller.activeTab) || !mounted) return;
    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          fullscreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
        ),
      );
      unawaited(
        SystemChrome.setPreferredOrientations(
          otobanFullscreenOrientations(
            fullscreen: fullscreen,
            fit: tab.fullscreenFit,
            autoRotate: preferences.fullscreenAutoRotate,
          ),
        ),
      );
    }
    setState(() {});
  }

  @override
  void showNotice(String message, {bool isError = false, bool isWarning = false}) {
    final ScaffoldMessengerState? messenger = _messengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _submitAddress(String value) {
    _addressEditing = false;
    _addressFocusNode.unfocus();
    final Uri? resolved = _controller.submitInput(value);
    if (resolved != null) {
      _syncAddressText(resolved);
    }
  }

  void _selectSuggestion(OtobanSuggestion suggestion) {
    _addressEditing = false;
    _addressFocusNode.unfocus();
    if (suggestion.url != null) {
      _controller.navigateTo(suggestion.url!);
    } else if (suggestion.query != null) {
      _controller.submitInput(suggestion.query!);
    }
  }

  Future<void> _scanAndPickMedia() async {
    if (_scanningMedia) return;
    setState(() => _scanningMedia = true);
    OtobanMediaScanResult? scanResult;
    bool handedOff = false;
    try {
      scanResult = await _controller.scanActiveTabMedia();
      _pendingScanResult = scanResult;
      if (!mounted) return;
      setState(() => _scanningMedia = false);
      if (scanResult.isEmpty && scanResult.rejectedUnsupportedMedia.isEmpty) {
        showNotice(strings.scanMediaEmpty);
        return;
      }
      final OtobanMediaCollection? picked = await showOtobanMediaPickerSheet(
        context,
        scanResult: scanResult,
        strings: strings,
        loadNetworkThumbnails: widget.enableNetworkImages,
      );
      if (picked != null && picked.isNotEmpty) {
        handedOff = true;
        scanResult.releaseExcept(picked.items);
        widget.onSendToReader(picked);
      }
    } on Object {
      if (mounted) showNotice(strings.scanMediaFailed, isError: true);
    } finally {
      if (!handedOff) {
        scanResult?.release();
      }
      if (identical(_pendingScanResult, scanResult)) {
        _pendingScanResult = null;
      }
      if (mounted && _scanningMedia) setState(() => _scanningMedia = false);
    }
  }

  void _sendSingleImageToReader(OtobanMediaItem item) {
    widget.onSendToReader(
      OtobanMediaCollection(
        pageUri: item.pageUri,
        pageTitle: item.pageTitle,
        referer: item.referer,
        headers: <String, String>{
          if (item.referer != null) 'Referer': item.referer.toString(),
          if (item.headers['User-Agent'] != null)
            'User-Agent': item.headers['User-Agent']!,
        },
        items: <OtobanMediaItem>[item],
      ),
    );
  }

  Future<void> _toggleBookmark() async {
    final OtobanBrowserTab? tab = _controller.activeTab;
    final Uri? url = tab?.url;
    if (tab == null || url == null) return;
    final OtobanBookmark? existing = await store.bookmarkForUrl(url);
    if (existing != null) {
      await store.deleteBookmark(existing.id);
    } else {
      await store.addBookmark(title: tab.displayTitle, url: url);
    }
    await _refreshBookmarkState(url);
  }

  void _openFind() {
    final OtobanBrowserTab? tab = _controller.activeTab;
    if (tab == null) return;
    tab.update(findOpen: true);
    _findFocusNode.requestFocus();
  }

  void _closeFind() {
    final OtobanBrowserTab? tab = _controller.activeTab;
    if (tab == null) return;
    tab.update(findOpen: false);
    _findController.clear();
    _findCount = 0;
    _findCurrent = 0;
    unawaited(tab.controller?.evaluateJavascript(source: kOtobanFindClearScript));
  }

  void _onFindQueryChanged(String query) {
    _findDebounce?.cancel();
    _findDebounce = Timer(const Duration(milliseconds: 120), () async {
      final InAppWebViewController? ctrl = _controller.activeTab?.controller;
      if (ctrl == null) return;
      final Object? raw = await ctrl.evaluateJavascript(
        source: otobanFindRunScript(query),
      );
      final OtobanFindResult res = parseOtobanFindResult(raw);
      if (mounted) {
        setState(() {
          _findCount = res.count;
          _findCurrent = res.current;
        });
      }
    });
  }

  Future<void> _stepFind({required bool forward}) async {
    final InAppWebViewController? ctrl = _controller.activeTab?.controller;
    if (ctrl == null) return;
    final Object? raw = await ctrl.evaluateJavascript(
      source: otobanFindStepScript(forward: forward),
    );
    final OtobanFindResult res = parseOtobanFindResult(raw);
    if (mounted) {
      setState(() {
        _findCount = res.count;
        _findCurrent = res.current;
      });
    }
  }

  Future<bool> handleBackNavigation() async {
    final OtobanBrowserTab? tab = _controller.activeTab;
    final OtobanBackStep step = otobanBackStep(
      fullscreen: tab?.fullscreen ?? false,
      findOpen: tab?.findOpen ?? false,
      gridOpen: _gridOpen,
      drawerOpen: _drawerOpen,
      addressFocused: _addressFocusNode.hasFocus,
      canGoBack: tab?.canGoBack ?? false,
      isChildTab:
          tab != null && otobanCanCloseChildOnBack(tab, _controller.tabs.tabs),
    );
    switch (step) {
      case OtobanBackStep.exitFullscreen:
        tab?.update(fullscreen: false);
        await tab?.controller?.evaluateJavascript(
          source: kOtobanExitFullscreenScript,
        );
        return true;
      case OtobanBackStep.closeFindBar:
        _closeFind();
        return true;
      case OtobanBackStep.closeTabGrid:
        setState(() => _gridOpen = false);
        return true;
      case OtobanBackStep.closeSidebarDrawer:
        setState(() => _drawerOpen = false);
        return true;
      case OtobanBackStep.unfocusAddressBar:
        _addressFocusNode.unfocus();
        return true;
      case OtobanBackStep.webGoBack:
        return _controller.goBack(tab: tab);
      case OtobanBackStep.closeChildTab:
        if (tab != null) _controller.closeTab(tab);
        return true;
      case OtobanBackStep.exitBrowser:
        widget.onRequestExitBrowser?.call();
        return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final OtobanBrowserTab? activeTab = _controller.activeTab;
    final List<OtobanBrowserAction> toolbarActions = <OtobanBrowserAction>[];
    final List<OtobanBrowserAction> menuActions = <OtobanBrowserAction>[];
    if (activeTab != null) {
      for (final OtobanBrowserFeature feature in features) {
        for (final OtobanBrowserAction action in feature.actions(
          context,
          activeTab,
        )) {
          if (action.placement == OtobanBrowserActionPlacement.toolbar) {
            toolbarActions.add(action);
          } else {
            menuActions.add(action);
          }
        }
      }
      toolbarActions.sort(
        (OtobanBrowserAction a, OtobanBrowserAction b) =>
            a.priority.compareTo(b.priority),
      );
      menuActions.sort(
        (OtobanBrowserAction a, OtobanBrowserAction b) =>
            a.priority.compareTo(b.priority),
      );
    }

    return OtobanBrowserIconTheme(
      iconBuilder: widget.iconBuilder,
      child: ScaffoldMessenger(
        key: _messengerKey,
        child: Scaffold(
          body: SafeArea(
            child: LayoutBuilder(
              builder: (BuildContext ctx, BoxConstraints constraints) {
                final bool overlaySize =
                    constraints.maxWidth >= kOtobanCompactBreakpoint &&
                    (constraints.maxWidth < kOtobanSidebarTabMinWidth ||
                        constraints.maxHeight < kOtobanCompactHeight);
                final OtobanShellLayout layout = otobanLayoutFor(
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  style: preferences.tabStyle,
                  sidebarOpen: overlaySize
                      ? _drawerOpen
                      : preferences.sidebarOpen,
                  tabCount: _controller.tabs.length,
                );
                final OtobanTabOverflow tabOverflow = otobanTabOverflowFor(
                  width: constraints.maxWidth,
                  showSidebar: layout.showSidebar,
                  style: preferences.tabStyle,
                );
                final bool fullscreen = activeTab?.fullscreen ?? false;
                final bool collapsed =
                    !fullscreen &&
                    _collapseState == OtobanCollapseState.collapsed;

                void switchTabStyle(OtobanTabStyle next) {
                  if (next == OtobanTabStyle.sidebar) {
                    if (overlaySize) {
                      preferences.update(tabStyle: next);
                      setState(() => _drawerOpen = true);
                    } else {
                      preferences.update(tabStyle: next, sidebarOpen: true);
                    }
                  } else {
                    preferences.update(tabStyle: next);
                    if (_drawerOpen) setState(() => _drawerOpen = false);
                  }
                }

                final Widget? chromeToolbar = !fullscreen && !collapsed
                    ? _buildToolbar(
                        ctx,
                        activeTab: activeTab,
                        layout: layout,
                        tabOverflow: tabOverflow,
                        toolbarActions: toolbarActions,
                        menuActions: menuActions,
                        onSwitchTabStyle: switchTabStyle,
                      )
                    : null;
                final Widget? collapsedBar = !fullscreen && collapsed
                    ? InkWell(
                        onTap: () => setState(
                          () => _collapseState = OtobanCollapseState.expanded,
                        ),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          color: Theme.of(
                            ctx,
                          ).colorScheme.surfaceContainerHighest,
                          child: Text(
                            activeTab?.url?.host ?? strings.expandToolbar,
                            textAlign: TextAlign.center,
                            style: Theme.of(ctx).textTheme.labelSmall,
                          ),
                        ),
                      )
                    : null;
                final Widget? findBar =
                    activeTab != null && activeTab.findOpen && !fullscreen
                    ? OtobanFindBar(
                        controller: _findController,
                        focusNode: _findFocusNode,
                        strings: strings,
                        matchCount: _findCount,
                        currentMatch: _findCurrent,
                        onQueryChanged: _onFindQueryChanged,
                        onStepPrevious: () => _stepFind(forward: false),
                        onStepNext: () => _stepFind(forward: true),
                        onClose: _closeFind,
                      )
                    : null;

                return Stack(
                  children: <Widget>[
                    Column(
                      children: <Widget>[
                        if (!fullscreen && layout.showTopStrip)
                          OtobanTabStrip(
                            controller: _controller.tabs,
                            strings: strings,
                            onNewTab: () => openTab(null, activate: true),
                            onSwitchToSidebar: layout.canSidebar
                                ? () => switchTabStyle(OtobanTabStyle.sidebar)
                                : null,
                            loadNetworkIcons: widget.enableNetworkImages,
                          ),
                        if (!layout.bottomChrome && chromeToolbar != null)
                          chromeToolbar,
                        if (!layout.bottomChrome && collapsedBar != null)
                          collapsedBar,
                        ?findBar,
                        Expanded(
                          key: const ValueKey<String>('otoban_browser_content'),
                          child: Row(
                            children: <Widget>[
                              if (!fullscreen && layout.showPushSidebar)
                                OtobanTabSidebar(
                                  controller: _controller.tabs,
                                  width: layout.sidebarWidth,
                                  strings: strings,
                                  onNewTab: () => openTab(null, activate: true),
                                  onNewIncognitoTab: () => openTab(
                                    null,
                                    incognito: true,
                                    activate: true,
                                  ),
                                  onSwitchToTopTabs: () =>
                                      switchTabStyle(OtobanTabStyle.topStrip),
                                  onCloseSidebar: () =>
                                      preferences.update(sidebarOpen: false),
                                  incognitoAvailable: widget.incognitoAvailable,
                                  loadNetworkIcons: widget.enableNetworkImages,
                                ),
                              Expanded(child: _buildViewport(activeTab)),
                            ],
                          ),
                        ),
                        if (layout.bottomChrome && collapsedBar != null)
                          collapsedBar,
                        if (layout.bottomChrome && chromeToolbar != null)
                          chromeToolbar,
                      ],
                    ),
                    if (!fullscreen && layout.showOverlaySidebar) ...<Widget>[
                      Positioned.fill(
                        child: GestureDetector(
                          key: const ValueKey<String>('otoban_sidebar_scrim'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _drawerOpen = false),
                          child: const ColoredBox(color: Color(0x52000000)),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        top: 0,
                        bottom: 0,
                        width: layout.sidebarWidth,
                        child: DecoratedBox(
                          decoration: const BoxDecoration(
                            borderRadius: BorderRadius.horizontal(
                              right: Radius.circular(16),
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: Color(0x28000000),
                                blurRadius: 20,
                                offset: Offset(4, 0),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: const BorderRadius.horizontal(
                              right: Radius.circular(16),
                            ),
                            child: OtobanTabSidebar(
                              key: const ValueKey<String>(
                                'otoban_overlay_sidebar',
                              ),
                              controller: _controller.tabs,
                              width: layout.sidebarWidth,
                              strings: strings,
                              onNewTab: () => openTab(null, activate: true),
                              onNewIncognitoTab: () => openTab(
                                null,
                                incognito: true,
                                activate: true,
                              ),
                              onTabSelected: () =>
                                  setState(() => _drawerOpen = false),
                              onSwitchToTopTabs: () =>
                                  switchTabStyle(OtobanTabStyle.topStrip),
                              onCloseSidebar: () =>
                                  setState(() => _drawerOpen = false),
                              incognitoAvailable: widget.incognitoAvailable,
                              loadNetworkIcons: widget.enableNetworkImages,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (_addressFocusNode.hasFocus &&
                        _currentSuggestions.isNotEmpty)
                      Positioned(
                        left: layout.showPushSidebar ? layout.sidebarWidth : 0,
                        right: 0,
                        top: layout.bottomChrome
                            ? null
                            : (layout.showTopStrip ? 96 : 56),
                        bottom: layout.bottomChrome ? 56 : null,
                        child: OtobanSuggestionsOverlay(
                          suggestions: _currentSuggestions,
                          onSelect: _selectSuggestion,
                        ),
                      ),
                    if (_gridOpen)
                      Positioned.fill(
                        child: OtobanTabGrid(
                          controller: _controller.tabs,
                          strings: strings,
                          onCloseGrid: () => setState(() => _gridOpen = false),
                          onNewTab: () => openTab(null, activate: true),
                          onNewIncognitoTab: () =>
                              openTab(null, incognito: true, activate: true),
                          onReopenClosedTab: () => unawaited(
                            _controller.tabs.reopenClosedTab(),
                          ),
                          incognitoAvailable: widget.incognitoAvailable,
                          loadNetworkIcons: widget.enableNetworkImages,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar(
    BuildContext context, {
    required OtobanBrowserTab? activeTab,
    required OtobanShellLayout layout,
    required OtobanTabOverflow tabOverflow,
    required List<OtobanBrowserAction> toolbarActions,
    required List<OtobanBrowserAction> menuActions,
    required ValueChanged<OtobanTabStyle> onSwitchTabStyle,
  }) {
    final bool compact = layout.compact;
    final bool medium = layout.medium;
    final double buttonExtent = compact ? 36 : (medium ? 40 : 48);
    final BoxConstraints? iconConstraints = (compact || medium)
        ? BoxConstraints.tightFor(width: buttonExtent, height: buttonExtent)
        : null;
    final EdgeInsetsGeometry? iconPadding =
        (compact || medium) ? EdgeInsets.zero : null;
    final ButtonStyle? iconButtonStyle = (compact || medium)
        ? IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          )
        : null;
    final double iconSize = (compact || medium) ? 20 : 22;
    final VoidCallback? onReloadOrStop = activeTab == null
        ? null
        : (activeTab.loading
              ? () => unawaited(_controller.stopLoading(tab: activeTab))
              : () => unawaited(_controller.reload(tab: activeTab)));
    final List<OtobanBrowserAction> inlineActions = compact
        ? const <OtobanBrowserAction>[]
        : toolbarActions;
    final List<OtobanBrowserAction> overflowMenuActions = compact
        ? <OtobanBrowserAction>[...toolbarActions, ...menuActions]
        : menuActions;
    final bool showSidebarToggle = layout.canSidebar &&
        preferences.tabStyle == OtobanTabStyle.sidebar;
    final bool showTabStyleToggle = layout.canSidebar &&
        !layout.showPushSidebar &&
        !layout.showTopStrip;

    return Material(
      key: const ValueKey<String>('otoban_toolbar'),
      color: Theme.of(context).colorScheme.surface,
      elevation: 1,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 2 : (medium ? 6 : 4),
          layout.bottomChrome ? 4 : 6,
          compact ? 2 : (medium ? 6 : 4),
          layout.bottomChrome ? 6 : 4,
        ),
        child: Row(
          children: <Widget>[
            if (showSidebarToggle)
              IconButton(
                key: const ValueKey<String>('otoban_sidebar_toggle_button'),
                tooltip: strings.tabsTitle,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                isSelected: layout.showSidebar,
                onPressed: () {
                  if (layout.sidebarOverlays) {
                    setState(() => _drawerOpen = !_drawerOpen);
                  } else {
                    preferences.update(sidebarOpen: !preferences.sidebarOpen);
                  }
                },
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  OtobanBrowserIcon.sidebar,
                  size: iconSize,
                  filled: layout.showSidebar,
                ),
              ),
            IconButton(
              key: const ValueKey<String>('otoban_back_button'),
              tooltip: strings.back,
              constraints: iconConstraints,
              padding: iconPadding,
              style: iconButtonStyle,
              iconSize: iconSize,
              onPressed: (activeTab?.canGoBack ?? false)
                  ? () => unawaited(_controller.goBack(tab: activeTab))
                  : (widget.onRequestExitBrowser != null
                        ? () => unawaited(handleBackNavigation())
                        : null),
              icon: OtobanBrowserIconTheme.buildIcon(
                context,
                OtobanBrowserIcon.back,
                size: iconSize,
              ),
            ),
            if (!compact)
              IconButton(
                key: const ValueKey<String>('otoban_forward_button'),
                tooltip: strings.forward,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                onPressed: (activeTab?.canGoForward ?? false)
                    ? () => unawaited(_controller.goForward(tab: activeTab))
                    : null,
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  OtobanBrowserIcon.forward,
                  size: iconSize,
                ),
              ),
            if (!compact)
              IconButton(
                key: const ValueKey<String>('otoban_reload_button'),
                tooltip: strings.refresh,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                onPressed: onReloadOrStop,
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  (activeTab?.loading ?? false)
                      ? OtobanBrowserIcon.close
                      : OtobanBrowserIcon.refresh,
                  size: iconSize,
                ),
              ),
            Expanded(
              child: OtobanAddressBar(
                controller: _addressController,
                focusNode: _addressFocusNode,
                focused: _addressEditing || _addressFocusNode.hasFocus,
                url: activeTab?.url,
                incognito: activeTab?.incognito ?? false,
                progressListenable:
                    activeTab?.progressListenable ?? _idleProgress,
                loading: activeTab?.loading ?? false,
                strings: strings,
                onChanged: _suggestions.update,
                onSubmitted: _submitAddress,
                onRequestFocus: _beginAddressEdit,
                onReloadOrStop: compact ? onReloadOrStop : null,
                showProgressOnTop: layout.bottomChrome,
              ),
            ),
            IconButton(
              key: const ValueKey<String>('otoban_scan_media_button'),
              tooltip: strings.scanMedia,
              constraints: iconConstraints,
              padding: iconPadding,
              style: iconButtonStyle,
              iconSize: iconSize,
              onPressed: activeTab?.url == null || _scanningMedia
                  ? null
                  : _scanAndPickMedia,
              icon: _scanningMedia
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : OtobanBrowserIconTheme.buildIcon(
                      context,
                      OtobanBrowserIcon.scanMedia,
                      size: iconSize,
                    ),
            ),
            for (final OtobanBrowserAction action in inlineActions)
              IconButton(
                tooltip: action.label,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                isSelected: action.selected,
                onPressed: action.onPressed,
                icon: action.iconSlot != null
                    ? OtobanBrowserIconTheme.buildIcon(
                        context,
                        action.iconSlot!,
                        size: iconSize,
                        filled: action.selected,
                      )
                    : Icon(action.icon, size: iconSize),
              ),
            if (showTabStyleToggle)
              IconButton(
                key: const ValueKey<String>('otoban_tab_style_toggle_button'),
                tooltip: preferences.tabStyle == OtobanTabStyle.sidebar
                    ? strings.tabStyleTop
                    : strings.tabStyleSidebar,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                onPressed: () => onSwitchTabStyle(
                  preferences.tabStyle == OtobanTabStyle.sidebar
                      ? OtobanTabStyle.topStrip
                      : OtobanTabStyle.sidebar,
                ),
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  preferences.tabStyle == OtobanTabStyle.sidebar
                      ? OtobanBrowserIcon.topTabs
                      : OtobanBrowserIcon.sidebar,
                  size: iconSize,
                ),
              ),
            OtobanTabCountButton(
              key: const ValueKey<String>('otoban_tab_count_button'),
              count: _controller.tabs.length,
              tooltip: strings.tabsTitle,
              incognito: activeTab?.incognito ?? false,
              compact: compact,
              buttonExtent: buttonExtent,
              onPressed: () {
                if (layout.canSidebar &&
                    preferences.tabStyle == OtobanTabStyle.sidebar) {
                  if (layout.sidebarOverlays) {
                    setState(() => _drawerOpen = !_drawerOpen);
                  } else {
                    preferences.update(sidebarOpen: !preferences.sidebarOpen);
                  }
                } else {
                  setState(() => _gridOpen = !_gridOpen);
                }
              },
            ),
            OtobanOverflowMenuButton(
              tab: activeTab,
              preferences: preferences,
              strings: strings,
              tabCount: _controller.tabs.length,
              canSidebar: layout.canSidebar,
              isBookmarked: _isBookmarked,
              incognitoAvailable: widget.incognitoAvailable,
              desktopSupported: otobanDesktopModeSupported(),
              menuFeatureActions: overflowMenuActions,
              tabOverflow: tabOverflow,
              showForwardInMenu: compact,
              compact: compact,
              buttonExtent: buttonExtent,
              onForward: (activeTab?.canGoForward ?? false)
                  ? () => unawaited(_controller.goForward(tab: activeTab))
                  : null,
              onNewTab: () => openTab(null, activate: true),
              onNewIncognitoTab: () =>
                  openTab(null, incognito: true, activate: true),
              onToggleBookmark: () => unawaited(_toggleBookmark()),
              onScanMedia: _scanAndPickMedia,
              onFindInPage: _openFind,
              onToggleDesktopSite: () {
                if (activeTab != null) {
                  activeTab.update(desktopMode: !activeTab.desktopMode);
                }
              },
              onToggleForceDark: () =>
                  preferences.update(forceDark: !preferences.forceDark),
              onStepZoom: (int delta) {
                if (activeTab != null) {
                  activeTab.update(textZoom: activeTab.textZoom + delta);
                }
              },
              onToggleTabStyle: () => onSwitchTabStyle(
                preferences.tabStyle == OtobanTabStyle.sidebar
                    ? OtobanTabStyle.topStrip
                    : OtobanTabStyle.sidebar,
              ),
              onShowBookmarks: () => unawaited(
                showOtobanBookmarksDialog(
                  context,
                  store: store,
                  strings: strings,
                  onOpenUrl: _controller.navigateTo,
                ),
              ),
              onShowHistory: () => unawaited(
                showOtobanHistoryDialog(
                  context,
                  store: store,
                  strings: strings,
                  onOpenUrl: _controller.navigateTo,
                ),
              ),
              onCopyLink: () {
                final Uri? u = activeTab?.url;
                if (u != null) {
                  unawaited(Clipboard.setData(ClipboardData(text: u.toString())));
                  showNotice(strings.copiedToClipboard);
                }
              },
              onOpenExternal: () {
                final Uri? u = activeTab?.url;
                if (u == null) return;
                if (widget.onOpenExternalUrl != null) {
                  widget.onOpenExternalUrl!(u);
                } else {
                  showNotice(strings.openExternalFailed, isWarning: true);
                }
              },
              onCloseTab: () {
                if (activeTab != null) closeTab(activeTab);
              },
              onCloseOtherTabs: () {
                if (activeTab != null) {
                  _controller.tabs.closeOtherTabs(activeTab);
                }
              },
              onReopenClosedTab: () =>
                  unawaited(_controller.tabs.reopenClosedTab()),
            ),
            if (widget.toolbarTrailing != null) widget.toolbarTrailing!,
          ],
        ),
      ),
    );
  }

  Widget _buildViewport(OtobanBrowserTab? activeTab) {
    final List<OtobanBrowserTab> liveTabs = _controller.tabs.tabs
        .where(_controller.tabs.isLive)
        .toList();

    return Stack(
      children: <Widget>[
        for (final OtobanBrowserTab tab in liveTabs)
          Positioned.fill(
            key: ValueKey<String>('otoban_tab_${tab.id}'),
            child: Offstage(
              offstage: !identical(tab, activeTab),
              child: OtobanTabView(
                tab: tab,
                host: this,
                adblockPolicy: widget.adblockPolicy,
                incognitoAvailable: widget.incognitoAvailable,
                incognitoEnvironment: widget.incognitoEnvironment,
                regularEnvironment: widget.regularEnvironment,
                customNewWindowDecline: widget.customNewWindowDecline,
                cookieHeaderLookup: widget.cookieHeaderLookup,
                onSendImageToReader: _sendSingleImageToReader,
                onDownloadRequest: widget.onDownloadRequest,
                onPopupBlocked: (Uri url, VoidCallback allow) {
                  _messengerKey.currentState?.showSnackBar(
                    SnackBar(
                      content: Text('${strings.popupBlocked}: ${url.host}'),
                      action: SnackBarAction(
                        label: strings.popupAllowAndOpen,
                        onPressed: allow,
                      ),
                    ),
                  );
                },
                webViewBuilder: widget.webViewBuilder,
              ),
            ),
          ),
        if (activeTab == null || activeTab.url == null)
          Center(
            child: Text(
              strings.searchHint,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (activeTab?.error != null)
          Positioned.fill(
            child: OtobanErrorView(
              error: activeTab!.error!,
              strings: strings,
              onRetry: () => unawaited(_controller.reload(tab: activeTab)),
            ),
          ),
      ],
    );
  }
}
