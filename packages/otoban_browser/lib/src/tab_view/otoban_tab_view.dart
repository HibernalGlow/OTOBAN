import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/otoban_browser_feature.dart';
import '../core/otoban_browser_fullscreen.dart';
import '../core/otoban_browser_strings.dart';
import '../core/otoban_browser_tab.dart';
import '../core/otoban_browser_tab_host.dart';
import '../core/otoban_browser_tabs_controller.dart';
import '../core/otoban_site_settings.dart';
import '../core/otoban_state_resource_scope.dart';
import '../media/otoban_media_models.dart';
import '../media/otoban_media_scanner.dart';
import '../media/otoban_media_scanner_script.dart';
import '../ui/otoban_browser_icons.dart';
import 'otoban_adblock_wiring.dart';
import 'otoban_context_menu.dart';
import 'otoban_load_errors.dart';
import 'otoban_page_scripts.dart';
import 'otoban_page_settings.dart';
import 'otoban_visit_recorder.dart';
import 'otoban_webview_guards.dart';

/// Optional widget test seam replacing the platform [InAppWebView].
typedef OtobanTabWebViewBuilder =
    Widget Function(
      BuildContext context,
      OtobanBrowserTab tab,
      OtobanBrowserTabHost host,
    );

/// WebView host for one live [OtobanBrowserTab], adapted from Fushi's
/// `WebBrowserTabView` and decoupled from Fushi App providers/toasts.
class OtobanTabView extends StatefulWidget {
  const OtobanTabView({
    super.key,
    required this.tab,
    required this.host,
    this.adblockPolicy,
    this.incognitoAvailable = true,
    this.incognitoEnvironment,
    this.regularEnvironment,
    this.customNewWindowDecline,
    this.onSendImageToReader,
    this.cookieHeaderLookup,
    this.onDownloadRequest,
    this.onPopupBlocked,
    this.onErrorLog,
    this.webViewBuilder,
  });

  final OtobanBrowserTab tab;
  final OtobanBrowserTabHost host;
  final OtobanAdblockPolicy? adblockPolicy;
  final bool incognitoAvailable;
  final WebViewEnvironment? incognitoEnvironment;
  final WebViewEnvironment? regularEnvironment;
  final OtobanDeclineNewWindowHook? customNewWindowDecline;
  final ValueChanged<OtobanMediaItem>? onSendImageToReader;
  final OtobanCookieHeaderLookup? cookieHeaderLookup;
  final void Function(Uri url, DownloadStartRequest request)? onDownloadRequest;
  final void Function(Uri targetUrl, VoidCallback allowAndOpen)? onPopupBlocked;
  final OtobanErrorLogger? onErrorLog;
  final OtobanTabWebViewBuilder? webViewBuilder;

  @override
  State<OtobanTabView> createState() => _OtobanTabViewState();
}

class _OtobanTabViewState extends State<OtobanTabView>
    with OtobanStateResourceScope<OtobanTabView> {
  final GlobalKey _viewportKey = GlobalKey();
  late OtobanAdblockWiring _adblock;
  late OtobanVisitRecorder _visits;
  late OtobanWebViewDeathGuard _deathGuard;
  final OtobanNavigationLog _navLog = OtobanNavigationLog();
  final OtobanFullscreenDocumentGate _fsGate = OtobanFullscreenDocumentGate();
  final OtobanFullscreenZoomGuard _fsZoomGuard = OtobanFullscreenZoomGuard();
  PullToRefreshController? _pullToRefresh;

  Uri? _lastUrl;
  bool _wasActive = false;
  bool _appliedDesktopMode = false;
  int _appliedTextZoom = 100;
  bool _appliedForceDark = false;
  String? _defaultUserAgent;
  int? _pendingHttpErrorStatus;
  Uri? _pendingHttpErrorUrl;
  String _lastUserAgent = '';

  @override
  void initState() {
    super.initState();
    _adblock = OtobanAdblockWiring(widget.adblockPolicy);
    _lastUrl = widget.tab.url;
    _wasActive = widget.host.isActive(widget.tab);
    _appliedDesktopMode = widget.tab.desktopMode;
    _appliedTextZoom = widget.tab.textZoom;
    _appliedForceDark = widget.host.preferences.forceDark;

    _visits = OtobanVisitRecorder(
      record: (Uri url, String title) {
        if (widget.tab.incognito) return;
        unawaited(widget.host.store.recordVisit(url: url, title: title));
      },
    );
    _deathGuard = OtobanWebViewDeathGuard(
      surface: 'otoban_tab_${widget.tab.id}',
      flushBeforeRebuild: () async => _visits.flush(),
      afterRebuild: () {
        widget.tab.attachController(null);
        if (mounted) setState(() {});
      },
    );
    _initPullToRefresh();
    _bindListeners();
    onTeardown(() {
      _visits.flush();
      widget.tab.attachViewport(null);
      widget.tab.attachController(null);
      for (final OtobanBrowserFeature f in widget.host.features) {
        f.onWebViewDisposed(widget.tab);
      }
      _pullToRefresh?.dispose();
    });
  }

  void _initPullToRefresh() {
    if (widget.webViewBuilder != null) return;
    if (InAppWebViewPlatform.instance == null) return;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    if (!widget.host.preferences.pullToRefresh) return;
    _pullToRefresh = PullToRefreshController(
      onRefresh: () async {
        _visits.onReload();
        await widget.tab.controller?.reload();
      },
    );
  }

  void _bindListeners() {
    listenTo(widget.tab, _onTabChanged, slot: #tab);
    listenTo(widget.host.preferences, _onPrefsChanged, slot: #prefs);
    widget.tab.attachViewport(_mapViewportRectToGlobal);
  }

  @override
  void didUpdateWidget(covariant OtobanTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.adblockPolicy, widget.adblockPolicy)) {
      _adblock = OtobanAdblockWiring(widget.adblockPolicy);
    }
    if (!identical(oldWidget.tab, widget.tab) ||
        !identical(oldWidget.host, widget.host)) {
      _bindListeners();
    }
  }

  Rect? _mapViewportRectToGlobal(Rect local) {
    final RenderBox? box =
        _viewportKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final Offset topLeft = box.localToGlobal(local.topLeft);
    return Rect.fromLTWH(topLeft.dx, topLeft.dy, local.width, local.height);
  }

  void _onTabChanged() {
    final bool active = widget.host.isActive(widget.tab);
    if (active != _wasActive) {
      _wasActive = active;
      for (final OtobanBrowserFeature f in widget.host.features) {
        f.onTabActiveChanged(widget.tab, active: active);
      }
      if (!active && widget.tab.fullscreen) {
        unawaited(_exitFullscreen());
      }
    }
    if (widget.tab.url != _lastUrl && widget.tab.url != null) {
      final Uri target = widget.tab.url!;
      _lastUrl = target;
      final InAppWebViewController? ctrl = widget.tab.controller;
      if (ctrl != null) {
        unawaited(_loadIfDifferent(ctrl, target));
      }
    }
    unawaited(_syncPageSettings());
  }

  void _onPrefsChanged() {
    unawaited(_syncPageSettings());
  }

  Future<void> _loadIfDifferent(
    InAppWebViewController controller,
    Uri target,
  ) async {
    final WebUri? current = await controller.getUrl();
    if (current?.uriValue == target) return;
    await controller.loadUrl(urlRequest: URLRequest(url: WebUri.uri(target)));
  }

  Future<void> _syncPageSettings() async {
    final InAppWebViewController? controller = widget.tab.controller;
    if (controller == null) return;
    final bool desktopChanged = widget.tab.desktopMode != _appliedDesktopMode;
    final bool zoomChanged = widget.tab.textZoom != _appliedTextZoom;
    final bool darkChanged =
        widget.host.preferences.forceDark != _appliedForceDark;
    if (!desktopChanged && !zoomChanged && !darkChanged) return;

    _appliedDesktopMode = widget.tab.desktopMode;
    _appliedTextZoom = widget.tab.textZoom;
    _appliedForceDark = widget.host.preferences.forceDark;

    final InAppWebViewSettings? current = await controller.getSettings();
    if (current != null) {
      applyOtobanPageSettings(
        current,
        platform: defaultTargetPlatform,
        desktopMode: _appliedDesktopMode,
        textZoom: _appliedTextZoom,
        forceDark: _appliedForceDark,
        defaultUserAgent: _defaultUserAgent,
      );
      await controller.setSettings(settings: current);
      _lastUserAgent = current.userAgent ?? _lastUserAgent;
    }
    await applyOtobanPageStyle(
      controller,
      platform: defaultTargetPlatform,
      textZoom: _appliedTextZoom,
      forceDark: _appliedForceDark,
    );
    if (desktopChanged && _lastUrl != null) {
      await controller.reload();
    }
  }

  UnmodifiableListView<UserScript> _buildInitialScripts(Uri? initialUrl) {
    final List<UserScript> scripts = <UserScript>[
      UserScript(
        groupName: 'otoban_media_probe',
        source: kOtobanMediaProbeBootScript,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: false,
      ),
      UserScript(
        groupName: 'otoban_scroll',
        source: kOtobanScrollScript,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        forMainFrameOnly: true,
      ),
      UserScript(
        groupName: 'otoban_fullscreen',
        source: otobanFullscreenScript(
          takeover: widget.host.preferences.fullscreenTakeover,
        ),
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
        forMainFrameOnly: false,
      ),
      UserScript(
        groupName: 'otoban_context_menu',
        source: kOtobanContextMenuScript,
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        forMainFrameOnly: true,
      ),
      otobanPageStyleUserScript(
        platform: defaultTargetPlatform,
        textZoom: widget.tab.textZoom,
        forceDark: widget.host.preferences.forceDark,
      ),
      for (final OtobanBrowserFeature f in widget.host.features)
        ...f.userScripts(),
    ];
    return UnmodifiableListView<UserScript>(
      mergeOtobanUserScripts(
        base: UnmodifiableListView<UserScript>(scripts),
        wiring: _adblock,
        initialUrl: initialUrl,
      ),
    );
  }

  InAppWebViewSettings _buildInitialSettings(Uri? initialUrl) {
    final InAppWebViewSettings settings = InAppWebViewSettings(
      isInspectable: kDebugMode,
      mediaPlaybackRequiresUserGesture: false,
      allowsInlineMediaPlayback: true,
      supportZoom: true,
      builtInZoomControls: true,
      displayZoomControls: false,
      useWideViewPort: true,
      javaScriptEnabled: true,
      javaScriptCanOpenWindowsAutomatically:
          otobanJavaScriptCanOpenWindowsAutomatically(defaultTargetPlatform),
      supportMultipleWindows: true,
      incognito: widget.tab.incognito,
      cacheEnabled: !widget.tab.incognito,
      contentBlockers: _adblock.initialContentBlockers(initialUrl: initialUrl),
    );
    applyOtobanPageSettings(
      settings,
      platform: defaultTargetPlatform,
      desktopMode: widget.tab.desktopMode,
      textZoom: widget.tab.textZoom,
      forceDark: widget.host.preferences.forceDark,
      defaultUserAgent: _defaultUserAgent,
    );
    return settings;
  }

  Future<void> _onWebViewCreated(InAppWebViewController controller) async {
    widget.tab.attachController(controller);
    final InAppWebViewSettings? resolved = await controller.getSettings();
    final String ua = resolved?.userAgent?.trim() ?? '';
    if (ua.isNotEmpty) {
      _defaultUserAgent ??= ua;
      _lastUserAgent = ua;
    }

    controller.addJavaScriptHandler(
      handlerName: kOtobanScrollHandler,
      callback: limitOtobanPayload(
        kOtobanScrollHandler,
        kOtobanPayloadTinyMaxChars,
        (List<dynamic> args) {
          if (args.length < 2) return null;
          final num? y = args[0] as num?;
          final num? dy = args[1] as num?;
          if (y != null && dy != null) {
            widget.host.onContentScrolled(
              widget.tab,
              y: y.round(),
              dy: dy.round(),
            );
          }
          return null;
        },
        onError: widget.onErrorLog,
      ),
    );

    controller.addJavaScriptHandler(
      handlerName: kOtobanFullscreenHandler,
      callback: limitOtobanPayload(
        kOtobanFullscreenHandler,
        kOtobanPayloadTinyMaxChars,
        (List<dynamic> args) {
          final OtobanPageFullscreenReport? report =
              OtobanPageFullscreenReport.fromArgs(args);
          if (report == null) return null;
          final OtobanFullscreenDocumentVerdict verdict = _fsGate.admit(report);
          if (verdict == OtobanFullscreenDocumentVerdict.ignore) return null;
          _applyFullscreen(report.fullscreen, fit: report.fit);
          return null;
        },
        onError: widget.onErrorLog,
      ),
    );

    controller.addJavaScriptHandler(
      handlerName: kOtobanContextMenuHandler,
      callback: limitOtobanPayload(
        kOtobanContextMenuHandler,
        kOtobanPayloadSmallMaxChars,
        (List<dynamic> args) {
          if (args.isEmpty || !mounted) return null;
          final OtobanHitTarget target = otobanHitTargetFromJs(
            args.first,
            base: widget.tab.url,
          );
          if (!target.isEmpty) {
            unawaited(_showContextMenu(target));
          }
          return null;
        },
        onError: widget.onErrorLog,
      ),
    );

    for (final OtobanBrowserFeature f in widget.host.features) {
      f.onWebViewCreated(widget.tab, controller);
    }
  }

  void _applyFullscreen(
    bool next, {
    OtobanFullscreenFit fit = OtobanFullscreenFit.unknown,
  }) {
    if (next) {
      _fsZoomGuard.onEnterFullscreen();
    } else {
      final double? correction = _fsZoomGuard.onExitFullscreen();
      if (correction != null) {
        unawaited(widget.tab.controller?.zoomBy(zoomFactor: correction));
      }
    }
    widget.tab.update(fullscreen: next, fullscreenFit: fit);
    widget.host.onFullscreenChanged(widget.tab, fullscreen: next);
  }

  Future<void> _exitFullscreen() async {
    _applyFullscreen(false);
    await widget.tab.controller?.evaluateJavascript(
      source: kOtobanExitFullscreenScript,
    );
  }

  Future<void> _handleLoadStart(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    final Uri? uri = url?.uriValue;
    _lastUrl = uri ?? _lastUrl;
    _navLog.onStart(uri);
    _pendingHttpErrorStatus = null;
    _pendingHttpErrorUrl = null;
    widget.tab.setError(null);
    widget.tab.update(url: uri, loading: true, progress: 0);
    _visits.onUrlChanged(uri);
    if (mounted) {
      for (final OtobanBrowserFeature f in widget.host.features) {
        f.onUrlChanged(context, widget.tab, controller, uri);
      }
    }
    await _adblock.applyOnLoadStart(controller, uri);
  }

  Future<void> _handleLoadStop(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    await _pullToRefresh?.endRefreshing();
    final Uri? uri = url?.uriValue ?? widget.tab.url;
    _lastUrl = uri ?? _lastUrl;
    final bool canBack = await controller.canGoBack();
    final bool canForward = await controller.canGoForward();
    final String title = (await controller.getTitle())?.trim() ?? '';
    final String? faviconRaw = await controller.evaluateJavascript(
      source: kOtobanFaviconScript,
    ) as String?;
    final Uri? favicon = faviconRaw == null ? null : Uri.tryParse(faviconRaw);

    widget.tab.update(
      url: uri,
      title: title,
      faviconUrl: favicon,
      loading: false,
      progress: 1,
      canGoBack: canBack,
      canGoForward: canForward,
    );
    _visits.onLoadStop(uri, title);

    if (_pendingHttpErrorStatus != null &&
        _pendingHttpErrorUrl == uri &&
        uri != null) {
      final Object? probeRaw = await controller.evaluateJavascript(
        source: kOtobanBlankPageProbeScript,
      );
      if (probeRaw is String) {
        final Object? parsed = jsonDecode(probeRaw);
        if (parsed is Map) {
          final int textLen = (parsed['text'] as num?)?.toInt() ?? 0;
          final int mediaCount = (parsed['media'] as num?)?.toInt() ?? 0;
          if (shouldShowOtobanHttpError(
            pendingStatusCode: _pendingHttpErrorStatus,
            visibleTextLength: textLen,
            mediaElementCount: mediaCount,
          )) {
            widget.tab.setError(
              OtobanLoadError(
                url: uri,
                description: 'HTTP $_pendingHttpErrorStatus',
                statusCode: _pendingHttpErrorStatus,
                kind: OtobanLoadErrorKind.badResponse,
              ),
            );
          }
        }
      }
    }

    for (final OtobanBrowserFeature f in widget.host.features) {
      await f.onLoadStop(widget.tab, controller, uri);
    }
  }

  Future<bool?> _handleCreateWindow(
    InAppWebViewController controller,
    CreateWindowAction action,
  ) async {
    final Uri? currentUrl = widget.tab.url;
    final String? origin = currentUrl == null ? null : otobanOriginOf(currentUrl);
    final OtobanPermissionDecision remembered = origin == null
        ? OtobanPermissionDecision.ask
        : widget.host.siteSettings.decision(origin, OtobanSitePermission.popups);
    final OtobanNewWindowVerdict verdict = otobanNewWindowVerdict(
      decision: remembered,
      hasGesture: action.hasGesture,
    );

    final Uri? targetUrl = action.request.url?.uriValue;
    if (verdict == OtobanNewWindowVerdict.open) {
      widget.host.openTab(
        targetUrl,
        openerId: widget.tab.id,
        windowId: action.windowId,
        incognito: widget.tab.incognito,
        activate: true,
      );
      return true;
    }

    if (verdict == OtobanNewWindowVerdict.declineAndNotify &&
        targetUrl != null &&
        isOtobanNavigableUrl(targetUrl)) {
      void allowAndOpen() {
        if (origin != null) {
          unawaited(
            widget.host.siteSettings.setDecision(
              origin,
              OtobanSitePermission.popups,
              OtobanPermissionDecision.allow,
            ),
          );
        }
        widget.host.openTab(
          targetUrl,
          openerId: widget.tab.id,
          incognito: widget.tab.incognito,
          activate: true,
        );
      }

      if (widget.onPopupBlocked != null) {
        widget.onPopupBlocked!(targetUrl, allowAndOpen);
      } else {
        widget.host.showNotice(
          '${widget.host.strings.popupBlocked}: ${targetUrl.host}',
          isWarning: true,
        );
      }
    }

    return declineOtobanNewWindow(
      controller,
      action,
      customDeclineHook: widget.customNewWindowDecline,
    );
  }

  Future<PermissionResponse?> _handlePermissionRequest(
    InAppWebViewController controller,
    PermissionRequest request,
  ) async {
    final List<OtobanSitePermission> mapped = request.resources
        .map(_mapResourcePermission)
        .whereType<OtobanSitePermission>()
        .toList();
    if (mapped.isEmpty) {
      return PermissionResponse(
        resources: request.resources,
        action: PermissionResponseAction.DENY,
      );
    }

    final Uri originUri = request.origin.uriValue;
    final String? origin = otobanOriginOf(originUri);

    bool allAllowed = true;
    bool anyBlocked = false;
    for (final OtobanSitePermission perm in mapped) {
      final OtobanPermissionDecision remembered = origin == null
          ? OtobanPermissionDecision.ask
          : widget.host.siteSettings.decision(origin, perm);
      final OtobanPermissionDecision eff = otobanEffectiveDecision(
        perm,
        remembered,
      );
      if (eff == OtobanPermissionDecision.block) anyBlocked = true;
      if (eff != OtobanPermissionDecision.allow) allAllowed = false;
    }

    if (anyBlocked) {
      return PermissionResponse(
        resources: request.resources,
        action: PermissionResponseAction.DENY,
      );
    }
    if (allAllowed) {
      return PermissionResponse(
        resources: request.resources,
        action: PermissionResponseAction.GRANT,
      );
    }
    if (!mounted) {
      return PermissionResponse(
        resources: request.resources,
        action: PermissionResponseAction.DENY,
      );
    }

    bool remember = true;
    final String siteLabel =
        originUri.host.isNotEmpty ? originUri.host : request.origin.toString();
    final String permLabel = mapped.map((p) => p.name).join(', ');
    final bool? granted = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDialogState) {
          final OtobanBrowserStrings strings = widget.host.strings;
          return AlertDialog(
            title: Text(strings.permissionRequestTitle(siteLabel, permLabel)),
            content: CheckboxListTile(
              value: remember,
              onChanged: (bool? v) =>
                  setDialogState(() => remember = v ?? true),
              title: Text(strings.permissionRemember),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(strings.permissionBlock),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: Text(strings.permissionAllow),
              ),
            ],
          );
        },
      ),
    );
    final bool allow = granted ?? false;
    if (remember && origin != null) {
      final OtobanPermissionDecision next = allow
          ? OtobanPermissionDecision.allow
          : OtobanPermissionDecision.block;
      for (final OtobanSitePermission perm in mapped) {
        await widget.host.siteSettings.setDecision(origin, perm, next);
      }
    }
    return PermissionResponse(
      resources: request.resources,
      action: allow
          ? PermissionResponseAction.GRANT
          : PermissionResponseAction.DENY,
    );
  }

  static OtobanSitePermission? _mapResourcePermission(
    PermissionResourceType resource,
  ) {
    if (resource == PermissionResourceType.CAMERA) {
      return OtobanSitePermission.camera;
    }
    if (resource == PermissionResourceType.MICROPHONE) {
      return OtobanSitePermission.microphone;
    }
    if (resource == PermissionResourceType.GEOLOCATION) {
      return OtobanSitePermission.geolocation;
    }
    if (resource == PermissionResourceType.NOTIFICATIONS) {
      return OtobanSitePermission.notifications;
    }
    if (resource == PermissionResourceType.PROTECTED_MEDIA_ID) {
      return OtobanSitePermission.protectedContent;
    }
    if (resource == PermissionResourceType.MIDI_SYSEX) {
      return OtobanSitePermission.clipboard;
    }
    return null;
  }

  Future<void> _showContextMenu(OtobanHitTarget target) async {
    final List<OtobanContextMenuItem> items = otobanContextMenuItems(
      target,
      incognitoAvailable: widget.incognitoAvailable,
      sendToReaderAvailable: widget.onSendImageToReader != null,
    );
    if (items.isEmpty || !mounted) return;
    final OtobanBrowserStrings strings = widget.host.strings;
    final OtobanContextMenuItem? picked = await showOtobanContextMenuSheet(
      context,
      target: target,
      items: items,
      strings: strings,
    );
    if (picked == null) return;
    switch (picked) {
      case OtobanContextMenuItem.openNewTab:
        if (target.link != null) {
          widget.host.openTab(
            target.link,
            openerId: widget.tab.id,
            incognito: widget.tab.incognito,
            activate: true,
          );
        }
      case OtobanContextMenuItem.openBackgroundTab:
        if (target.link != null) {
          widget.host.openTab(
            target.link,
            openerId: widget.tab.id,
            incognito: widget.tab.incognito,
            activate: false,
          );
        }
      case OtobanContextMenuItem.openIncognitoTab:
        if (target.link != null) {
          widget.host.openTab(
            target.link,
            openerId: widget.tab.id,
            incognito: true,
            activate: true,
          );
        }
      case OtobanContextMenuItem.copyLink:
        if (target.link != null) {
          await Clipboard.setData(ClipboardData(text: target.link.toString()));
          widget.host.showNotice(strings.copiedToClipboard);
        }
      case OtobanContextMenuItem.openImageNewTab:
        if (target.image != null) {
          widget.host.openTab(
            target.image,
            openerId: widget.tab.id,
            incognito: widget.tab.incognito,
            activate: true,
          );
        }
      case OtobanContextMenuItem.copyImageUrl:
        if (target.image != null) {
          await Clipboard.setData(ClipboardData(text: target.image.toString()));
          widget.host.showNotice(strings.copiedToClipboard);
        }
      case OtobanContextMenuItem.sendImageToReader:
        final Uri? imageUrl = target.image;
        final Uri? pageUri = widget.tab.url?.removeFragment();
        if (imageUrl != null && pageUri != null) {
          final String? cookie = widget.tab.incognito
              ? null
              : await (widget.cookieHeaderLookup ?? otobanWebViewCookieLookup)(
                  imageUrl,
                );
          final Map<String, String> headers = <String, String>{
            if (pageUri.scheme == 'http' || pageUri.scheme == 'https')
              'Referer': pageUri.toString(),
            if (_lastUserAgent.isNotEmpty) 'User-Agent': _lastUserAgent,
            if (cookie != null && cookie.isNotEmpty) 'Cookie': cookie,
          };
          widget.onSendImageToReader?.call(
            OtobanMediaItem(
              uri: imageUrl,
              type: OtobanMediaType.image,
              pageUri: pageUri,
              pageTitle: widget.tab.title,
              referer: pageUri,
              headers: headers,
            ),
          );
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final OtobanTabWebViewBuilder? customBuilder = widget.webViewBuilder;
    if (customBuilder != null) {
      return KeyedSubtree(
        key: _viewportKey,
        child: customBuilder(context, widget.tab, widget.host),
      );
    }

    if (_deathGuard.isRebuildBudgetExhausted) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(widget.host.strings.errorTitle),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                _fsZoomGuard.reset();
                setState(() {});
              },
              icon: OtobanBrowserIconTheme.buildIcon(
                context,
                OtobanBrowserIcon.refresh,
                size: 18,
              ),
              label: Text(widget.host.strings.retry),
            ),
          ],
        ),
      );
    }

    final Uri? initialUrl = widget.tab.url;
    return KeyedSubtree(
      key: _viewportKey,
      child: InAppWebView(
        key: _deathGuard.rebuildKey,
        webViewEnvironment: widget.tab.incognito
            ? widget.incognitoEnvironment
            : widget.regularEnvironment,
        windowId: widget.tab.windowId,
        initialUrlRequest: initialUrl == null || widget.tab.windowId != null
            ? null
            : URLRequest(url: WebUri.uri(initialUrl)),
        initialSettings: _buildInitialSettings(initialUrl),
        initialUserScripts: _buildInitialScripts(initialUrl),
        pullToRefreshController: _pullToRefresh,
        onWebViewCreated: _onWebViewCreated,
        onLoadStart: _handleLoadStart,
        onLoadStop: _handleLoadStop,
        onProgressChanged: (InAppWebViewController controller, int progress) {
          widget.tab.update(
            loading: progress < 100,
            progress: progress / 100.0,
          );
        },
        onTitleChanged: (InAppWebViewController controller, String? title) {
          final String next = title?.trim() ?? '';
          widget.tab.update(title: next);
          _visits.onTitleChanged(next);
        },
        onUpdateVisitedHistory: (
          InAppWebViewController controller,
          WebUri? url,
          bool? isReload,
        ) {
          final Uri? uri = url?.uriValue;
          if (uri != null) {
            _lastUrl = uri;
            widget.tab.update(url: uri);
            if (isReload == true) _visits.onReload();
            _visits.onUrlChanged(uri);
          }
          unawaited(
            controller.canGoBack().then(
              (bool back) => controller.canGoForward().then(
                (bool forward) =>
                    widget.tab.update(canGoBack: back, canGoForward: forward),
              ),
            ),
          );
        },
        onReceivedError: (
          InAppWebViewController controller,
          WebResourceRequest request,
          WebResourceError error,
        ) {
          unawaited(_pullToRefresh?.endRefreshing());
          final Uri url = request.url.uriValue;
          if (_navLog.isSuperseded(url)) return;
          final OtobanLoadError? loadError = classifyOtobanMainFrameError(
            url: url,
            isForMainFrame: request.isForMainFrame ?? false,
            type: error.type,
            description: error.description,
          );
          if (loadError != null) {
            widget.tab.setError(loadError);
            widget.tab.update(loading: false, progress: 1);
          }
        },
        onReceivedHttpError: (
          InAppWebViewController controller,
          WebResourceRequest request,
          WebResourceResponse errorResponse,
        ) {
          if (isOtobanHttpErrorCandidate(
            isForMainFrame: request.isForMainFrame ?? false,
            statusCode: errorResponse.statusCode,
          )) {
            _pendingHttpErrorStatus = errorResponse.statusCode;
            _pendingHttpErrorUrl = request.url.uriValue;
          }
        },
        shouldInterceptRequest: (
          InAppWebViewController controller,
          WebResourceRequest request,
        ) => _adblock.handleInterceptRequest(
          request,
          mainFrameUrl: widget.tab.url,
        ),
        shouldOverrideUrlLoading: (
          InAppWebViewController controller,
          NavigationAction action,
        ) async {
          final NavigationActionPolicy? adDecision = await _adblock
              .handleSubframeNavigation(action, mainFrameUrl: widget.tab.url);
          if (adDecision != null) return adDecision;
          return NavigationActionPolicy.ALLOW;
        },
        onCreateWindow: _handleCreateWindow,
        onCloseWindow: (InAppWebViewController controller) {
          widget.host.closeTab(widget.tab);
        },
        onPermissionRequest: _handlePermissionRequest,
        onEnterFullscreen: (InAppWebViewController controller) {
          _applyFullscreen(true);
        },
        onExitFullscreen: (InAppWebViewController controller) {
          _applyFullscreen(false);
        },
        onZoomScaleChanged: (
          InAppWebViewController controller,
          double oldScale,
          double newScale,
        ) {
          final double? correction = _fsZoomGuard.onScaleChanged(newScale);
          if (correction != null) {
            unawaited(controller.zoomBy(zoomFactor: correction));
          }
        },
        onLongPressHitTestResult: (
          InAppWebViewController controller,
          InAppWebViewHitTestResult hitTestResult,
        ) async {
          final OtobanHitTarget target = otobanHitTargetFromHitTest(
            hitTestResult,
          );
          if (!target.isEmpty) {
            await _showContextMenu(target);
          }
        },
        onDownloadStartRequest: (
          InAppWebViewController controller,
          DownloadStartRequest request,
        ) {
          final Uri url = request.url.uriValue;
          if (widget.onDownloadRequest != null) {
            widget.onDownloadRequest!(url, request);
          } else {
            widget.host.showNotice('Download requested: ${url.pathSegments.lastOrNull ?? url.host}');
          }
        },
        onRenderProcessGone: (
          InAppWebViewController controller,
          RenderProcessGoneDetail detail,
        ) {
          unawaited(
            _deathGuard.handleDeath(
              didCrash: detail.didCrash,
              rendererPriorityAtExit: detail.rendererPriorityAtExit,
            ),
          );
        },
        onWebContentProcessDidTerminate: (InAppWebViewController controller) {
          unawaited(_deathGuard.handleWebContentTerminated());
        },
      ),
    );
  }
}
