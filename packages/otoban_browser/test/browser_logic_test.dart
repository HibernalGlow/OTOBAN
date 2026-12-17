import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otoban_browser/otoban_browser.dart';

void main() {
  group('OtobanTabsController & stores', () {
    test('opener insertion, close focus return, reopen closed tab, and LRU eviction', () async {
      final MemoryOtobanBrowserStore store = MemoryOtobanBrowserStore();
      final OtobanTabsController controller = OtobanTabsController(
        store: store,
        maxLiveTabs: 2,
      );

      final OtobanBrowserTab t1 = controller.openTab(Uri.parse('https://a.example'));
      final OtobanBrowserTab t2 = controller.openTab(
        Uri.parse('https://b.example'),
        openerId: t1.id,
        activate: false,
      );
      final OtobanBrowserTab t3 = controller.openTab(
        Uri.parse('https://c.example'),
        openerId: t1.id,
        activate: true,
      );

      // Opener child tabs group immediately after their opener.
      expect(controller.tabs, <OtobanBrowserTab>[t1, t2, t3]);
      expect(controller.isActive(t3), isTrue);
      // LRU limit = 2: t2 had been activated/touched earlier, wait — only 2 live.
      expect(controller.tabs.where(controller.isLive).length, 2);

      // Closing t3 returns activation to its opener t1, pushes onto closed stack.
      controller.closeTab(t3);
      expect(controller.isActive(t1), isTrue);

      final OtobanBrowserTab? reopened = await controller.reopenClosedTab();
      expect(reopened, isNotNull);
      expect(reopened!.url, Uri.parse('https://c.example'));
      expect(controller.isActive(reopened), isTrue);

      // Session roundtrip skips incognito tabs.
      final OtobanBrowserTab inc = controller.openTab(
        Uri.parse('https://secret.example'),
        incognito: true,
      );
      await controller.flushSession();
      final OtobanSession? saved = await store.loadSession();
      expect(saved, isNotNull);
      expect(
        saved!.tabs.any((OtobanSessionTab t) => t.id == inc.id),
        isFalse,
      );

      controller.dispose();
    });

    test('address resolution & search suggestions rank bookmarks over history', () async {
      final MemoryOtobanBrowserStore store = MemoryOtobanBrowserStore();
      await store.recordVisit(
        url: Uri.parse('https://docs.example.org/guide'),
        title: 'Docs Guide',
      );
      await store.addBookmark(
        title: 'Example Home',
        url: Uri.parse('https://example.org/'),
      );

      expect(
        parseOtobanBrowserAddress('example.org/abc'),
        Uri.parse('https://example.org/abc'),
      );
      expect(
        parseOtobanBrowserAddress('localhost:8080/test'),
        Uri.parse('http://localhost:8080/test'),
      );
      expect(
        resolveOtobanBrowserInput('flutter webview', OtobanSearchEngine.duckDuckGo),
        Uri.parse('https://duckduckgo.com/?q=flutter+webview'),
      );

      final OtobanSuggestionsController suggestions = OtobanSuggestionsController(
        store: store,
        provider: () => OtobanSearchEngine.google,
        onlineEnabled: () => false,
      );
      await suggestions.update('example');
      expect(suggestions.current.first.kind, OtobanSuggestionKind.bookmark);
      expect(suggestions.current.first.url, Uri.parse('https://example.org/'));
      suggestions.dispose();
    });
  });

  group('Load errors, layout, collapse, guards, and adblock', () {
    test('load error classification and HTTP error probe', () {
      expect(
        classifyOtobanMainFrameError(
          url: Uri.parse('https://missing.example'),
          isForMainFrame: true,
          type: WebResourceErrorType.CANCELLED,
          description: 'cancelled',
        ),
        isNull,
      );
      final OtobanLoadError? err = classifyOtobanMainFrameError(
        url: Uri.parse('https://missing.example'),
        isForMainFrame: true,
        type: WebResourceErrorType.HOST_LOOKUP,
        description: 'ERR_NAME_NOT_RESOLVED',
      );
      expect(err?.kind, OtobanLoadErrorKind.dnsFailed);
      expect(
        shouldShowOtobanHttpError(
          pendingStatusCode: 404,
          visibleTextLength: 0,
          mediaElementCount: 0,
        ),
        isTrue,
      );
      expect(
        shouldShowOtobanHttpError(
          pendingStatusCode: 404,
          visibleTextLength: 120,
          mediaElementCount: 0,
        ),
        isFalse,
      );
    });

    test('layout, collapse state, back arbitration, and address parts', () {
      final OtobanShellLayout compact = otobanLayoutFor(
        width: 400,
        style: OtobanTabStyle.sidebar,
        sidebarOpen: true,
        tabCount: 2,
      );
      expect(compact.compact, isTrue);
      expect(compact.showSidebar, isFalse);

      final OtobanShellLayout wideSidebar = otobanLayoutFor(
        width: 1000,
        style: OtobanTabStyle.sidebar,
        sidebarOpen: true,
        tabCount: 2,
      );
      expect(wideSidebar.showSidebar, isTrue);
      expect(wideSidebar.sidebarWidth, 220);

      expect(
        otobanNextCollapseState(
          current: OtobanCollapseState.expanded,
          enabled: true,
          canCollapse: true,
          y: 100,
          dy: 40,
        ),
        OtobanCollapseState.collapsed,
      );
      expect(
        otobanNextCollapseState(
          current: OtobanCollapseState.collapsed,
          enabled: true,
          canCollapse: true,
          y: 0,
          dy: -5,
        ),
        OtobanCollapseState.expanded,
      );

      expect(
        otobanBackStep(
          fullscreen: true,
          findOpen: true,
          gridOpen: true,
          addressFocused: true,
          canGoBack: true,
          isChildTab: true,
        ),
        OtobanBackStep.exitFullscreen,
      );
      expect(
        otobanAddressPartsOf(Uri.parse('https://www.example.org/watch?v=1#top')),
        const OtobanAddressParts(
          host: 'example.org',
          rest: '/watch?v=1#top',
          isSecure: true,
        ),
      );
    });

    test('adblock policy, context menu, payload limits, and new window verdicts', () async {
      final OtobanAdblockWiring wiring = OtobanAdblockWiring(
        _TestAdblockPolicy(),
      );
      final WebResourceResponse? blocked = await wiring.handleInterceptRequest(
        WebResourceRequest(
          url: WebUri('https://ads.example.org/banner.js'),
          isForMainFrame: false,
        ),
        mainFrameUrl: Uri.parse('https://example.org/'),
      );
      expect(blocked?.statusCode, 200);

      final OtobanHitTarget hit = otobanHitTargetFromJs(
        <String, Object?>{
          'link': '/next',
          'linkText': 'Next Page',
          'image': 'https://cdn.example.org/page1.png',
        },
        base: Uri.parse('https://example.org/ch/1'),
      );
      expect(hit.link, Uri.parse('https://example.org/next'));
      final List<OtobanContextMenuItem> menuItems = otobanContextMenuItems(
        hit,
        incognitoAvailable: true,
        sendToReaderAvailable: true,
      );
      expect(menuItems, contains(OtobanContextMenuItem.sendImageToReader));

      expect(
        otobanPayloadWithinLimit('x' * 500, maxChars: 600),
        isTrue,
      );
      expect(
        otobanPayloadWithinLimit('x' * 700, maxChars: 600),
        isFalse,
      );
      expect(
        otobanNewWindowVerdict(
          decision: OtobanPermissionDecision.ask,
          hasGesture: false,
          platform: TargetPlatform.android,
        ),
        OtobanNewWindowVerdict.declineAndNotify,
      );
    });

    test('responsive chrome layout: bottom on <600, overlay drawer on 600..839 or height<520', () {
      final OtobanShellLayout phone = otobanLayoutFor(
        width: 390,
        height: 844,
        style: OtobanTabStyle.sidebar,
        sidebarOpen: true,
        tabCount: 2,
      );
      expect(phone.compact, isTrue);
      expect(phone.bottomChrome, isTrue);
      expect(phone.canSidebar, isFalse);
      expect(phone.showSidebar, isFalse);

      final OtobanShellLayout medium = otobanLayoutFor(
        width: 720,
        height: 600,
        style: OtobanTabStyle.sidebar,
        sidebarOpen: true,
        tabCount: 2,
      );
      expect(medium.compact, isFalse);
      expect(medium.bottomChrome, isFalse);
      expect(medium.canSidebar, isTrue);
      expect(medium.sidebarOverlays, isTrue);
      expect(medium.showOverlaySidebar, isTrue);
      expect(medium.showPushSidebar, isFalse);

      final OtobanShellLayout shortDesktop = otobanLayoutFor(
        width: 1000,
        height: 480,
        style: OtobanTabStyle.sidebar,
        sidebarOpen: true,
        tabCount: 2,
      );
      expect(shortDesktop.sidebarOverlays, isTrue);
      expect(shortDesktop.showOverlaySidebar, isTrue);

      final OtobanShellLayout wideDesktop = otobanLayoutFor(
        width: 1000,
        height: 700,
        style: OtobanTabStyle.sidebar,
        sidebarOpen: true,
        tabCount: 2,
      );
      expect(wideDesktop.sidebarOverlays, isFalse);
      expect(wideDesktop.showPushSidebar, isTrue);
      expect(wideDesktop.showOverlaySidebar, isFalse);

      expect(
        otobanBackStep(
          fullscreen: false,
          findOpen: false,
          gridOpen: false,
          drawerOpen: true,
          addressFocused: false,
          canGoBack: true,
          isChildTab: false,
        ),
        OtobanBackStep.closeSidebarDrawer,
      );
    });
  });
}

class _TestAdblockPolicy extends OtobanAdblockPolicy {
  @override
  bool get isActive => true;

  @override
  OtobanAdblockDecision checkRequest({
    required Uri url,
    required Uri? mainFrameUrl,
    required String resourceType,
    bool isMainFrame = false,
  }) {
    if (url.host.startsWith('ads.')) {
      return OtobanAdblockDecision.block(filter: '||ads.*');
    }
    return OtobanAdblockDecision.allow;
  }

  @override
  String get genericCosmeticScript => otobanCosmeticHideScript(const <String>['.ad-banner']);
}
