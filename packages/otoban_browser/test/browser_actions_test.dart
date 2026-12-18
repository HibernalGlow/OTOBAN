import 'dart:async';
import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otoban_browser/otoban_browser.dart';
import 'package:otoban_web_core/otoban_web_core.dart';
import 'package:otoban_browser/src/core/otoban_reader_dom.dart';

const _strings = OtobanBrowserStrings();
final _url = Uri.parse('https://example.org/article');

const _article = WebArticle(
  url: 'https://example.org/article',
  title: 'Article',
  workKey: '',
  images: [],
  excerpt: '',
  paragraphs: 1,
  chars: 52,
  method: 'test',
  charset: 'utf-8',
  contentHash: '',
  xhtml: '<p>A long paragraph of text ready for the reader view.</p>',
);

class _WebView extends Fake implements InAppWebViewController {
  int reloads = 0;
  int snapshots = 0;
  final installs = <String>[];
  Object? installResult = true;
  Future<void> Function()? onReload;

  @override
  Future<WebUri?> getUrl() async => WebUri.uri(_url.resolve('/other'));

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    if (source == kOtobanPageHtmlScript) {
      snapshots++;
      return '<html><body><article>${_article.xhtml}</article></body></html>';
    }
    if (source == kOtobanReaderDomScript) {
      return jsonEncode({
        'title': 'Article',
        'blocks': [
          [
            'p',
            'An article that is long enough to be shown on this particular page.',
          ],
        ],
      });
    }
    installs.add(source);
    return installResult;
  }

  @override
  Future<void> reload() async {
    reloads++;
    await onReload?.call();
  }
}

Future<OtobanBrowserController> _mount(
  WidgetTester tester,
  _WebView view, {
  OtobanReaderModeExtractor? extractor,
  double width = 960,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 720);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final controller = OtobanBrowserController(readerModeExtractor: extractor);
  controller.openTab(_url).attachController(view);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: OtobanBrowser(
        initialUrl: _url,
        controller: controller,
        enableNetworkImages: false,
        onSendToReader: (result) => result.release(),
        webViewBuilder: (_, tab, host) => Text(tab.url.toString()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  for (final width in [360.0, 960.0]) {
    testWidgets('More opens, dismisses, and runs an action at width $width', (
      tester,
    ) async {
      final controller = await _mount(tester, _WebView(), width: width);
      final more = find.byType(OtobanOverflowMenuButton);
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final bookmark = find.text(_strings.bookmarkAdd);
      expect(bookmark.hitTestable(), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(bookmark, findsNothing);
      await tester.tap(more);
      await tester.pumpAndSettle();
      await tester.tap(bookmark);
      await tester.pumpAndSettle();
      expect(await controller.store.bookmarkForUrl(_url), isNotNull);
      expect(bookmark, findsNothing);
    });
  }
  testWidgets('Reader toggles immediately then reloads the original page', (
    tester,
  ) async {
    final view = _WebView();
    final controller = await _mount(
      tester,
      view,
      extractor: (_, _) async => _article,
    );
    await tester.tap(find.byTooltip(_strings.readerModeEnter));
    await tester.pumpAndSettle();
    expect(view.installs.single, contains('otoban-reader'));
    expect(controller.readerMode.isActive(controller.activeTab!), isTrue);
    await tester.tap(find.byTooltip(_strings.readerModeExit));
    await tester.pumpAndSettle();
    expect(view.reloads, 1);
    expect(controller.readerMode.isActive(controller.activeTab!), isFalse);
    expect(find.byTooltip(_strings.readerModeEnter), findsOneWidget);
  });
  testWidgets('Empty reader extraction shows a local notice', (tester) async {
    await _mount(
      tester,
      _WebView(),
      extractor: (_, _) async => throw const FormatException('no article'),
    );
    await tester.tap(find.byTooltip(_strings.readerModeEnter));
    await tester.pumpAndSettle();
    expect(find.text(_strings.readerModeEmpty), findsOneWidget);
  });
  testWidgets('Compact menu enters reader mode', (tester) async {
    final view = _WebView();
    final controller = await _mount(
      tester,
      view,
      width: 360,
      extractor: (_, _) async => _article,
    );
    await tester.tap(find.byType(OtobanOverflowMenuButton));
    await tester.pumpAndSettle();
    final reader = find.text(_strings.readerModeEnter);
    await tester.ensureVisible(reader);
    await tester.tap(reader);
    await tester.pumpAndSettle();
    expect(controller.readerMode.isActive(controller.activeTab!), isTrue);
    expect(find.text(_strings.readerModeEnter), findsNothing);
  });

  testWidgets(
    'Installation and reload failures preserve the last known state',
    (tester) async {
      final view = _WebView()..installResult = null;
      final controller = await _mount(
        tester,
        view,
        extractor: (_, _) async => _article,
      );
      final tab = controller.activeTab!;
      await tester.tap(find.byTooltip(_strings.readerModeEnter));
      await tester.pumpAndSettle();
      expect(controller.readerMode.isActive(tab), isFalse);
      expect(find.text(_strings.readerModeFailed), findsOneWidget);
      view.installResult = 1;
      await tester.tap(find.byTooltip(_strings.readerModeEnter));
      await tester.pumpAndSettle();
      expect(controller.readerMode.isActive(tab), isTrue);
      view.onReload = () async => throw StateError('reload failed');
      await tester.tap(find.byTooltip(_strings.readerModeExit));
      await tester.pumpAndSettle();
      expect(controller.readerMode.isActive(tab), isTrue);
      view.onReload = null;
      await tester.tap(find.byTooltip(_strings.readerModeExit));
      await tester.pumpAndSettle();
      expect(controller.readerMode.isActive(tab), isFalse);
    },
  );

  testWidgets(
    'Timeout clears busy state and permits retry without a late install',
    (tester) async {
      final view = _WebView();
      final pending = Completer<WebArticle>();
      var calls = 0;
      final controller = await _mount(
        tester,
        view,
        extractor: (_, _) async {
          if (++calls == 1) return pending.future;
          return _article;
        },
      );
      final tab = controller.activeTab!;
      await tester.tap(find.byTooltip(_strings.readerModeEnter));
      await tester.pump();
      expect(controller.readerMode.isBusy(tab), isTrue);
      expect(find.byType(LinearProgressIndicator), findsWidgets);
      await tester.tap(find.byTooltip(_strings.readerModeEnter));
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(controller.readerMode.isBusy(tab), isFalse);
      expect(find.text(_strings.readerModeTimeout), findsOneWidget);
      expect(calls, 1);
      await tester.tap(find.byTooltip(_strings.readerModeEnter));
      await tester.pumpAndSettle();
      pending.complete(_article);
      await tester.pumpAndSettle();
      expect(view.installs, hasLength(1));
      expect(controller.readerMode.isActive(tab), isTrue);
    },
  );

  for (final change in ['navigate', 'close', 'switch', 'replace', 'dispose']) {
    testWidgets('Late extraction after $change never overwrites another page', (
      tester,
    ) async {
      final pending = Completer<WebArticle>();
      final view = _WebView();
      final controller = await _mount(
        tester,
        view,
        extractor: (_, _) => pending.future,
      );
      final tab = controller.activeTab!;
      await tester.tap(find.byTooltip(_strings.readerModeEnter));
      await tester.pump();
      expect(controller.readerMode.isBusy(tab), isTrue);
      switch (change) {
        case 'navigate':
          tab.update(url: _url.resolve('/other'));
        case 'close':
          controller.closeTab(tab);
        case 'switch':
          controller.openTab(_url.resolve('/other'));
        case 'replace':
          tab.attachController(_WebView());
        case 'dispose':
          await tester.pumpWidget(const SizedBox());
      }
      pending.complete(_article);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(view.installs, isEmpty);
      expect(controller.readerMode.isBusy(tab), isFalse);
    });
  }

  testWidgets('Default reader handles hosts without native extraction', (
    tester,
  ) async {
    try {
      FushiWebCoreLibrary.instance;
      return; // Native extraction runs separately against Fushi fixtures.
    } on NativeLibraryUnavailableError {
      final view = _WebView();
      final controller = await _mount(tester, view);
      await tester.tap(find.byTooltip(_strings.readerModeEnter));
      await tester.pumpAndSettle();
      expect(view.installs.single, contains('An article that is long enough'));
      expect(controller.readerMode.isActive(controller.activeTab!), isTrue);
    }
  });

  test('Semantic fallback escapes page text and rejects non-web images', () {
    final result = otobanReaderDomArticle(
      jsonEncode({
        'title': 'Title',
        'blocks': [
          ['h2', 'A heading'],
          ['img', 'javascript:alert(1)'],
          ['img', 'https://user:pass@example.org/file.jpg'],
          ['img', 'https://example.org/photo.jpg'],
          ['script', '<script>write()</script>'],
          ['p', 'body text'],
        ],
      }),
      _url,
    );
    expect(result.images, ['https://example.org/photo.jpg']);
    expect(result.xhtml, contains('<h2>A heading</h2>'));
    expect(result.xhtml, isNot(contains('<script>')));
    expect(result.xhtml, contains('&lt;script&gt;'));
    expect(result.xhtml, contains('<p>body text</p>'));
    expect(() => otobanReaderDomArticle(null, _url), throwsFormatException);
  });
}
