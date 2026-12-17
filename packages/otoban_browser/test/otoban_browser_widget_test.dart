// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otoban_browser/otoban_browser.dart';

class _FakeTabCommandDelegate implements OtobanTabCommandDelegate {
  final List<Uri> loadedUrls = <Uri>[];
  int goBackCalls = 0;
  int goForwardCalls = 0;
  int reloadCalls = 0;

  @override
  Future<void> loadUrl(OtobanBrowserTab tab, Uri url) async {
    loadedUrls.add(url);
    tab.update(
      url: url,
      title: 'Page ${url.path}',
      loading: false,
      progress: 1,
      canGoBack: loadedUrls.isNotEmpty,
    );
  }

  @override
  Future<bool> goBack(OtobanBrowserTab tab) async {
    goBackCalls += 1;
    tab.update(canGoBack: false, canGoForward: true);
    return true;
  }

  @override
  Future<bool> goForward(OtobanBrowserTab tab) async {
    goForwardCalls += 1;
    tab.update(canGoBack: true, canGoForward: false);
    return true;
  }

  @override
  Future<void> reload(OtobanBrowserTab tab) async {
    reloadCalls += 1;
    tab.update(loading: false, progress: 1);
  }

  @override
  Future<void> stopLoading(OtobanBrowserTab tab) async {
    tab.update(loading: false, progress: 1);
  }
}

OtobanMediaScanResult _buildMockScanResult(Uri pageUri) {
  final OtobanMediaItem img = OtobanMediaItem(
    uri: Uri.parse('https://example.org/assets/page1.png'),
    type: OtobanMediaType.image,
    pageUri: pageUri,
    pageTitle: 'Chapter 1 Gallery',
    referer: pageUri,
    headers: <String, String>{
      'Referer': pageUri.toString(),
      'User-Agent': 'OtobanWidgetTest/1.0',
      'Cookie': 'session=member-token',
    },
    width: 1200,
    height: 1600,
    label: 'Page 1 Image',
  );
  final OtobanMediaItem video = OtobanMediaItem(
    uri: Uri.parse('https://cdn.other.net/stream/clip.mp4'),
    type: OtobanMediaType.video,
    pageUri: pageUri,
    pageTitle: 'Chapter 1 Gallery',
    poster: Uri.parse('https://example.org/assets/poster.jpg'),
    referer: pageUri,
    headers: <String, String>{
      'Referer': pageUri.toString(),
      'User-Agent': 'OtobanWidgetTest/1.0',
    },
    width: 1280,
    height: 720,
    durationSeconds: 42,
    mimeType: 'video/mp4',
    label: 'Bonus Clip',
  );
  return OtobanMediaScanResult(
    pageUri: pageUri,
    pageTitle: 'Chapter 1 Gallery',
    referer: pageUri,
    headers: <String, String>{
      'Referer': pageUri.toString(),
      'User-Agent': 'OtobanWidgetTest/1.0',
    },
    userAgent: 'OtobanWidgetTest/1.0',
    items: <OtobanMediaItem>[img, video],
    rejected: const <OtobanRejectedMedia>[
      OtobanRejectedMedia(
        type: OtobanMediaType.video,
        reason: OtobanRejectedMediaReason.blobUrl,
        rawSource: 'blob:https://example.org/hidden-stream',
        label: 'Blob Player',
      ),
      OtobanRejectedMedia(
        type: OtobanMediaType.video,
        reason: OtobanRejectedMediaReason.mseStream,
        rawSource: 'https://cdn.other.net/dash/manifest.mpd',
        label: 'DASH Stream',
      ),
      OtobanRejectedMedia(
        type: OtobanMediaType.video,
        reason: OtobanRejectedMediaReason.drmEncrypted,
        rawSource: 'https://cdn.other.net/drm/protected.mp4',
        label: 'DRM Feature',
      ),
    ],
  );
}

void main() {
  testWidgets(
    'OtobanBrowser navigation, tabs, DOM scan, rejection reasons, multi-select, '
    'and session header release',
    (WidgetTester tester) async {
      final _FakeTabCommandDelegate commands = _FakeTabCommandDelegate();
      final List<OtobanMediaCollection> sentCollections =
          <OtobanMediaCollection>[];
      late OtobanMediaScanResult latestScanResult;

      final OtobanBrowserController controller = OtobanBrowserController(
        commandDelegate: commands,
        mediaScanRunner: (OtobanBrowserTab tab) async {
          latestScanResult = _buildMockScanResult(tab.url!);
          return latestScanResult;
        },
      );

      final Uri initial = Uri.parse('https://example.org/chapter/1');
      await tester.pumpWidget(
        MaterialApp(
          home: OtobanBrowser(
            initialUrl: initial,
            controller: controller,
            enableNetworkImages: false,
            onSendToReader: sentCollections.add,
            webViewBuilder: (BuildContext _, OtobanBrowserTab tab, OtobanBrowserTabHost _) =>
                Center(
                  child: Text('WEBVIEW:${tab.url}'),
                ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initial URL opens in active tab and displays formatted address.
      expect(find.text('WEBVIEW:https://example.org/chapter/1'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);

      // Navigate via address bar to a second page, triggering Back enablement.
      await tester.tap(find.byKey(const ValueKey<String>('otoban_address_display')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('otoban_address_input')),
        'https://example.org/chapter/2',
      );
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();

      expect(commands.loadedUrls, <Uri>[Uri.parse('https://example.org/chapter/2')]);
      expect(controller.activeTab?.canGoBack, isTrue);

      // Verify Back, Forward, and Reload toolbar controls work.
      await tester.tap(find.byKey(const ValueKey<String>('otoban_back_button')));
      await tester.pumpAndSettle();
      expect(commands.goBackCalls, 1);
      expect(controller.activeTab?.canGoForward, isTrue);

      await tester.tap(find.byKey(const ValueKey<String>('otoban_forward_button')));
      await tester.pumpAndSettle();
      expect(commands.goForwardCalls, 1);

      await tester.tap(find.byKey(const ValueKey<String>('otoban_reload_button')));
      await tester.pumpAndSettle();
      expect(commands.reloadCalls, 1);

      // Open a second tab and switch via controller/tab switcher.
      final OtobanBrowserTab secondTab = controller.openTab(
        Uri.parse('https://example.org/gallery'),
      );
      await tester.pumpAndSettle();
      expect(controller.tabs.length, 2);
      expect(find.text('2'), findsOneWidget);

      // Trigger built-in media scan button in toolbar.
      await tester.tap(find.byKey(const ValueKey<String>('otoban_scan_media_button')));
      await tester.pumpAndSettle();

      // Explicit rejection banner displays specific reasons for blob:/MSE/DRM.
      const OtobanBrowserStrings defaultStrings = OtobanBrowserStrings();
      expect(
        find.byKey(const ValueKey<String>('otoban_rejected_media_notice')),
        findsOneWidget,
      );
      expect(find.textContaining('Blob Player'), findsOneWidget);
      expect(find.textContaining('DASH Stream'), findsOneWidget);
      expect(find.textContaining('DRM Feature'), findsOneWidget);
      expect(
        find.textContaining(defaultStrings.rejectedReasonBlob),
        findsOneWidget,
      );
      expect(
        find.textContaining(defaultStrings.rejectedReasonMse),
        findsOneWidget,
      );
      expect(
        find.textContaining(defaultStrings.rejectedReasonDrm),
        findsOneWidget,
      );

      // Both deliverable media items appear; toggle off the video item so only
      // Page 1 Image is sent via multi-select.
      expect(find.text('Page 1 Image'), findsOneWidget);
      expect(find.text('Bonus Clip'), findsOneWidget);
      await tester.tap(find.text('Bonus Clip'));
      await tester.pumpAndSettle();

      await tester.tap(find.text(defaultStrings.sendToReaderWithCount(1)));
      await tester.pumpAndSettle();

      expect(sentCollections, hasLength(1));
      final OtobanMediaCollection dto = sentCollections.single;
      expect(dto.pageUri, secondTab.url);
      expect(dto.pageTitle, 'Chapter 1 Gallery');
      expect(dto.referer, secondTab.url);
      expect(dto.headers.containsKey('Cookie'), isFalse);
      expect(dto.items, hasLength(1));
      expect(dto.items.single.type, OtobanMediaType.image);
      expect(dto.items.single.headers['Cookie'], 'session=member-token');
      expect(dto.items.single.headers['Referer'], secondTab.url.toString());
      expect(dto.items.single.headers['User-Agent'], 'OtobanWidgetTest/1.0');

      // Unselected scanned item had its volatile headers released immediately.
      expect(latestScanResult.items[1].isReleased, isTrue);
      expect(latestScanResult.items[1].headers, isEmpty);

      // Closing detail/Reader clears volatile headers.
      dto.release();
      expect(dto.isReleased, isTrue);
      expect(dto.headers, isEmpty);
      expect(dto.items.single.isReleased, isTrue);
      expect(dto.items.single.headers, isEmpty);

      // Verify store (history, bookmarks, downloads, session) holds zero cookies/UA.
      final List<OtobanHistoryEntry> history = await controller.store.history();
      final List<OtobanBookmark> bookmarks = await controller.store.allBookmarks();
      final List<OtobanDownload> downloads = await controller.store.downloads();
      expect(history, isEmpty);
      expect(bookmarks, isEmpty);
      expect(downloads, isEmpty);

      controller.dispose();
    },
  );

  testWidgets(
    'Dismissing media picker without sending releases all in-memory headers',
    (WidgetTester tester) async {
      final OtobanBrowserController controller = OtobanBrowserController(
        mediaScanRunner: (OtobanBrowserTab tab) async =>
            _buildMockScanResult(tab.url!),
      );
      late OtobanMediaScanResult captured;
      final OtobanBrowserController spyController = OtobanBrowserController(
        mediaScanRunner: (OtobanBrowserTab tab) async {
          captured = _buildMockScanResult(tab.url!);
          return captured;
        },
      );
      controller.dispose();

      final List<OtobanMediaCollection> sent = <OtobanMediaCollection>[];
      await tester.pumpWidget(
        MaterialApp(
          home: OtobanBrowser(
            initialUrl: Uri.parse('https://example.org/chapter/9'),
            controller: spyController,
            enableNetworkImages: false,
            onSendToReader: sent.add,
            webViewBuilder: (BuildContext _, OtobanBrowserTab tab, OtobanBrowserTabHost _) =>
                Text('TAB:${tab.url}'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('otoban_scan_media_button')));
      await tester.pumpAndSettle();

      // Dismiss via Close icon without confirming Send to Reader.
      await tester.tap(find.byTooltip(const OtobanBrowserStrings().close));
      await tester.pumpAndSettle();

      expect(sent, isEmpty);
      expect(captured.items.every((OtobanMediaItem i) => i.isReleased), isTrue);
      expect(captured.items.every((OtobanMediaItem i) => i.headers.isEmpty), isTrue);

      spyController.dispose();
    },
  );

  testWidgets(
    'Shows rejection reasons even when all detected streams are blob/MSE/DRM '
    'and supports compact tab grid switching and reopening',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(420, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final _FakeTabCommandDelegate commands = _FakeTabCommandDelegate();
      final OtobanBrowserController controller = OtobanBrowserController(
        commandDelegate: commands,
        mediaScanRunner: (OtobanBrowserTab tab) async => OtobanMediaScanResult(
          pageUri: tab.url!,
          pageTitle: 'DRM Only Stream',
          items: const <OtobanMediaItem>[],
          rejected: const <OtobanRejectedMedia>[
            OtobanRejectedMedia(
              type: OtobanMediaType.video,
              reason: OtobanRejectedMediaReason.drmEncrypted,
              rawSource: 'https://drm.example.org/enc.mp4',
              label: 'Widevine Video',
            ),
          ],
        ),
      );

      final List<OtobanMediaCollection> sent = <OtobanMediaCollection>[];
      await tester.pumpWidget(
        MaterialApp(
          home: OtobanBrowser(
            initialUrl: Uri.parse('https://example.org/tab-a'),
            controller: controller,
            enableNetworkImages: false,
            onSendToReader: sent.add,
            webViewBuilder: (BuildContext _, OtobanBrowserTab tab, OtobanBrowserTabHost _) =>
                Text('BODY:${tab.url}'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open compact tab switcher grid via tab-count button, open second tab, switch back.
      await tester.tap(find.byKey(const ValueKey<String>('otoban_tab_count_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(const OtobanBrowserStrings().newTab));
      await tester.pumpAndSettle();
      expect(controller.tabs.length, 2);

      controller.navigateTo(Uri.parse('https://drm.example.org/watch'));
      await tester.pumpAndSettle();

      // Scan when only DRM video exists -> still opens sheet showing rejection reason,
      // with Send to Reader (0) disabled.
      await tester.tap(find.byKey(const ValueKey<String>('otoban_scan_media_button')));
      await tester.pumpAndSettle();

      const OtobanBrowserStrings strings = OtobanBrowserStrings();
      expect(find.textContaining('Widevine Video'), findsOneWidget);
      expect(find.textContaining(strings.rejectedReasonDrm), findsOneWidget);
      final FilledButton sendBtn = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text(strings.sendToReaderWithCount(0)),
          matching: find.byType(FilledButton),
        ),
      );
      expect(sendBtn.onPressed, isNull);
      expect(sent, isEmpty);

      await tester.tap(find.byTooltip(strings.close));
      await tester.pumpAndSettle();
      controller.dispose();
    },
  );

  testWidgets(
    'compact (<600px) uses bottom toolbar, folds forward, keeps reload inline, and exits on back',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool exited = false;
      final OtobanBrowserController controller = OtobanBrowserController();
      await tester.pumpWidget(
        MaterialApp(
          home: OtobanBrowser(
            initialUrl: Uri.parse('https://mobile.example.test/page'),
            controller: controller,
            onSendToReader: (_) {},
            onRequestExitBrowser: () => exited = true,
            webViewBuilder: (_, OtobanBrowserTab tab, __) =>
                Center(child: Text('mobile:${tab.url}')),
            enableNetworkImages: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Toolbar sits at the bottom of the screen.
      final Rect toolbarRect = tester.getRect(
        find.byKey(const ValueKey<String>('otoban_toolbar')),
      );
      final Rect contentRect = tester.getRect(
        find.byKey(const ValueKey<String>('otoban_browser_content')),
      );
      expect(toolbarRect.top, greaterThanOrEqualTo(contentRect.bottom - 1));

      // Forward button is folded out of the toolbar; reload stays inline in address bar.
      expect(
        find.byKey(const ValueKey<String>('otoban_forward_button')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('otoban_reload_button')),
        findsOneWidget,
      );

      // Tapping Back when there is no web history invokes onRequestExitBrowser.
      await tester.tap(find.byKey(const ValueKey<String>('otoban_back_button')));
      await tester.pumpAndSettle();
      expect(exited, isTrue);

      controller.dispose();
    },
  );

  testWidgets(
    'medium width (720px) opens overlay sidebar drawer and dismisses on scrim tap',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(720, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final OtobanBrowserController controller = OtobanBrowserController();
      await tester.pumpWidget(
        MaterialApp(
          home: OtobanBrowser(
            initialUrl: Uri.parse('https://tablet.example.test/home'),
            controller: controller,
            onSendToReader: (_) {},
            webViewBuilder: (_, OtobanBrowserTab tab, __) =>
                Center(child: Text('tablet:${tab.url}')),
            enableNetworkImages: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('otoban_overlay_sidebar')),
        findsNothing,
      );

      // Tap sidebar toggle button to open overlay drawer in sidebar mode.
      expect(
        find.byKey(const ValueKey<String>('otoban_sidebar_toggle_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('otoban_tab_style_toggle_button')),
        findsOneWidget,
      );
      final Size backSize = tester.getSize(
        find.byKey(const ValueKey<String>('otoban_back_button')),
      );
      expect(backSize, const Size(40, 40));

      await tester.tap(
        find.byKey(const ValueKey<String>('otoban_sidebar_toggle_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('otoban_overlay_sidebar')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('otoban_sidebar_scrim')),
        findsOneWidget,
      );
      final double drawerWidth = tester
          .getSize(find.byKey(const ValueKey<String>('otoban_overlay_sidebar')))
          .width;
      expect(drawerWidth, greaterThanOrEqualTo(240));

      // Switch to top tabs in 1 tap from inside the overlay sidebar header.
      await tester.tap(
        find.byKey(const ValueKey<String>('otoban_sidebar_switch_to_top_tabs')),
      );
      await tester.pumpAndSettle();
      expect(controller.preferences.tabStyle, OtobanTabStyle.topStrip);
      expect(
        find.byKey(const ValueKey<String>('otoban_overlay_sidebar')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('otoban_topstrip_switch_to_sidebar')),
        findsOneWidget,
      );

      // Switch back to sidebar in 1 tap from the top tab strip trailing button.
      await tester.tap(
        find.byKey(const ValueKey<String>('otoban_topstrip_switch_to_sidebar')),
      );
      await tester.pumpAndSettle();
      expect(controller.preferences.tabStyle, OtobanTabStyle.sidebar);
      expect(
        find.byKey(const ValueKey<String>('otoban_overlay_sidebar')),
        findsOneWidget,
      );

      // Tapping the scrim dismisses the overlay drawer.
      await tester.tapAt(const Offset(600, 300));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('otoban_overlay_sidebar')),
        findsNothing,
      );

      controller.dispose();
    },
  );

  testWidgets(
    'iconBuilder overrides all toolbar icons via OtobanBrowserIconTheme',
    (WidgetTester tester) async {
      final Set<OtobanBrowserIcon> renderedIcons = <OtobanBrowserIcon>{};
      final OtobanBrowserController controller = OtobanBrowserController();
      await tester.pumpWidget(
        MaterialApp(
          home: OtobanBrowser(
            initialUrl: Uri.parse('https://glyph.example.test/page'),
            controller: controller,
            onSendToReader: (_) {},
            iconBuilder: (
              BuildContext _,
              OtobanBrowserIcon icon, {
              double? size,
              Color? color,
              bool filled = false,
            }) {
              renderedIcons.add(icon);
              return SizedBox(
                key: ValueKey<String>('custom_icon_${icon.name}'),
                width: size ?? 20,
                height: size ?? 20,
              );
            },
            webViewBuilder: (_, OtobanBrowserTab tab, __) =>
                Center(child: Text('glyph:${tab.url}')),
            enableNetworkImages: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        renderedIcons,
        containsAll(<OtobanBrowserIcon>[
          OtobanBrowserIcon.back,
          OtobanBrowserIcon.forward,
          OtobanBrowserIcon.refresh,
          OtobanBrowserIcon.scanMedia,
          OtobanBrowserIcon.more,
        ]),
      );
      expect(
        find.byKey(const ValueKey<String>('custom_icon_back')),
        findsOneWidget,
      );
      controller.dispose();
    },
  );
}
