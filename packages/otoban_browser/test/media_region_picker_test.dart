import 'dart:convert';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otoban_browser/otoban_browser.dart';

const strings = OtobanBrowserStrings();

OtobanMediaScanResult _sample() => normalizeOtobanMediaScan({
  'images': [
    {'url': '/a.jpg', 'order': 0, 'region': 'article'},
    {'url': '/b.jpg', 'order': 2, 'region': 'outside'},
    {'url': '/c.jpg', 'order': 3},
    {'url': '/d.jpg', 'order': 4, 'region': 'article'},
  ],
  'videos': [
    {'src': '/clip.mp4', 'order': 1, 'region': 'outside'},
  ],
}, fallbackPageUri: Uri.parse('https://media.example/gallery'));

Future<void> _mount(
  WidgetTester tester,
  List<OtobanMediaCollection> sent, {
  bool initialSelectAll = true,
  Size size = const Size(360, 720),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: OtobanMediaPickerSheet(
          scanResult: _sample(),
          strings: strings,
          onConfirm: sent.add,
          loadNetworkThumbnails: false,
          initialSelectAll: initialSelectAll,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey('otoban_$key'));

void main() {
  test(
    'normalizes DOM order, preserves unknowns and supports legacy scans',
    () {
      final sample = _sample();
      expect(sample.items.map((i) => i.uri.path), [
        '/a.jpg',
        '/clip.mp4',
        '/b.jpg',
        '/c.jpg',
        '/d.jpg',
      ]);
      expect(sample.items.map((i) => i.region), [
        OtobanMediaRegion.article,
        OtobanMediaRegion.outside,
        OtobanMediaRegion.outside,
        OtobanMediaRegion.unknown,
        OtobanMediaRegion.article,
      ]);
      final legacy = normalizeOtobanMediaScan({
        'images': [
          '/legacy.jpg',
          {'url': '/bad.jpg', 'region': 'ad'},
        ],
        'videos': [
          {'src': '/legacy.mp4'},
        ],
      }, fallbackPageUri: sample.pageUri);
      expect(
        legacy.items.map((i) => i.region),
        everyElement(OtobanMediaRegion.unknown),
      );
      expect(legacy.items.last.type, OtobanMediaType.video);
      expect(
        sample.items.first.copyWith(headers: {'Cookie': 'private'}).region,
        OtobanMediaRegion.article,
      );
    },
  );

  testWidgets('360dp combined filters, bulk actions and one-shot download', (
    tester,
  ) async {
    final sent = <OtobanMediaCollection>[];
    await _mount(tester, sent);
    expect(
      tester.widget<CheckboxListTile>(_key('download_on_send')).value,
      false,
    );
    await _tap(tester, _key('type_images'));
    await _tap(tester, _key('region_outside'));
    expect(find.text('b.jpg'), findsOneWidget);
    expect(find.text('clip.mp4'), findsNothing);
    await _tap(tester, find.text(strings.scanMediaClearSelection));
    expect(find.text(strings.sendToReaderWithCount(4)), findsOneWidget);
    await _tap(tester, _key('region_outside'));
    await _tap(tester, _key('type_all'));
    await _tap(tester, _key('region_article'));
    await _tap(tester, find.text(strings.scanMediaInvertSelection));
    expect(find.text(strings.sendToReaderWithCount(2)), findsOneWidget);
    await _tap(tester, find.text(strings.scanMediaSelectAll));
    await _tap(tester, find.text(strings.downloadOnSend));
    await _tap(tester, find.text(strings.sendToReaderWithCount(4)));
    await _tap(tester, find.text(strings.sendToReaderWithCount(4)));
    expect(sent.single.items.map((i) => i.uri.path), [
      '/a.jpg',
      '/clip.mp4',
      '/c.jpg',
      '/d.jpg',
    ]);
    expect(sent.single.downloadOnSend, isTrue);
    expect(jsonEncode(sent.single.toJson()), isNot(contains('downloadOnSend')));
    // Reusing the widget for a new scan must not repeat the previous download.
    await _mount(tester, sent);
    await _tap(tester, find.text(strings.sendToReaderWithCount(5)));
    expect(sent.last.downloadOnSend, isFalse);
    expect(sent, hasLength(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'touch range clears only filtered images and leaves video alone',
    (tester) async {
      final sent = <OtobanMediaCollection>[];
      await _mount(tester, sent, size: const Size(400, 890));
      await _tap(tester, _key('type_images'));
      await _tap(tester, find.text('a.jpg'));
      await tester.longPress(find.text('d.jpg'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text(strings.sendToReaderWithCount(1)));
      expect(sent.single.items.single.uri.path, '/clip.mp4');
      expect(sent.single.downloadOnSend, false);
    },
  );

  testWidgets(
    'desktop Shift range works backwards and resets on filter change',
    (tester) async {
      final sent = <OtobanMediaCollection>[];
      await _mount(
        tester,
        sent,
        size: const Size(820, 800),
        initialSelectAll: false,
      );
      await _tap(tester, find.text('d.jpg'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await _tap(tester, find.text('b.jpg'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(find.text(strings.sendToReaderWithCount(3)), findsOneWidget);
      await _tap(tester, _key('region_article'));
      await tester.longPress(find.text('a.jpg'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text(strings.sendToReaderWithCount(4)));
      expect(sent.single.items.map((i) => i.uri.path), [
        '/a.jpg',
        '/b.jpg',
        '/c.jpg',
        '/d.jpg',
      ]);
    },
  );

  testWidgets('filters and selection work with larger system text', (
    tester,
  ) async {
    final sent = <OtobanMediaCollection>[];
    await _mount(tester, sent, size: const Size(360, 760), scale: 1.6);
    await _tap(tester, _key('type_videos'));
    await _tap(tester, _key('region_outside'));
    await _tap(tester, find.text(strings.scanMediaClearSelection));
    await _tap(tester, find.text(strings.sendToReaderWithCount(4)));
    expect(
      sent.single.items.every((item) => item.type == OtobanMediaType.image),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a poster preview never receives video credentials', (
    tester,
  ) async {
    final scan = await const OtobanMediaScanner().normalizeRawScan(
      {
        'videos': [
          {
            'src': '/private/clip.mp4',
            'poster': 'https://other.example/cover.jpg',
          },
          {'src': '/public/clip.mp4', 'poster': '/cover.jpg'},
        ],
      },
      fallbackPageUri: Uri.parse('https://media.example/gallery'),
      cookieHeader: (uri) async =>
          uri.path.startsWith('/private/') ? 'private=1' : null,
    );
    expect(scan.items.first.headers['Cookie'], 'private=1');
    expect(scan.items.last.headers.containsKey('Cookie'), isFalse);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OtobanMediaPickerSheet(
            scanResult: scan,
            strings: strings,
            onConfirm: (_) {},
          ),
        ),
      ),
    );
    final previews = tester.widgetList<Image>(find.byType(Image));
    expect(previews, hasLength(2));
    for (final preview in previews) {
      expect((preview.image as NetworkImage).headers, isNull);
    }
    await tester.pumpAndSettle();
    scan.release();
  });

  final chrome = [
    ?Platform.environment['CHROME_EXECUTABLE'],
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    '/usr/bin/google-chrome',
    '/usr/bin/chromium',
  ].where((path) => File(path).existsSync()).firstOrNull;
  test(
    'runs scan script against a rendered mixed DOM, including nested and footer recommendations',
    () async {
      final dir = await Directory.systemTemp.createTemp('otoban-media-dom-');
      addTearDown(() => dir.delete(recursive: true));
      final page = File('${dir.path}/dom.html');
      await page.writeAsString('''
<!doctype html>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'">
<style>img,video {width: 320px; height: 180px}</style>
<nav><img src="nav.jpg"></nav>
<div class="layout-with-sidebar">
<article>
  <header><img src="cover.jpg"></header>
  <video src="clip.mp4" preload="none"></video>
  <section class="relatedPosts"><article><img src="card.jpg"></article></section>
  <figure><img data-src="content.jpg"></figure>
  <aside><img src="sidebar.jpg"></aside>
  <div><h2>推荐阅读</h2><img src="recommend.jpg"></div>
  <div><h2>How to design a sidebar</h2><img src="lesson.jpg"></div>
  <footer><img src="end.jpg"></footer>
</article>
</div>
<div><img src="gallery.jpg"></div>
<div itemprop="articleBody"><img src="microdata.jpg"></div>
<div class="post-content"><img src="post.jpg"></div>
<script>
const result = $kOtobanDomMediaScanScript
document.body.innerHTML = '<pre>' + encodeURIComponent(result) + '</pre>';
</script>''');
      final process = await Process.run(chrome!, [
        '--headless',
        '--disable-background-networking',
        '--no-first-run',
        '--user-data-dir=${dir.path}/chrome',
        '--dump-dom',
        page.uri.toString(),
      ]).timeout(const Duration(seconds: 30));
      expect(process.exitCode, 0, reason: process.stderr.toString());
      final payload = RegExp(
        r'<pre>([^<]+)</pre>',
      ).firstMatch(process.stdout.toString());
      expect(payload, isNotNull, reason: process.stdout.toString());
      final scan = normalizeOtobanMediaScan(
        Uri.decodeComponent(payload![1]!),
        fallbackPageUri: Uri.parse('https://media.example/'),
      );
      expect(scan.items.map((i) => '${i.uri.path} ${i.region.name}'), [
        '/nav.jpg outside',
        '/cover.jpg article',
        '/clip.mp4 article',
        '/card.jpg outside',
        '/content.jpg article',
        '/sidebar.jpg outside',
        '/recommend.jpg outside',
        '/lesson.jpg article',
        '/end.jpg outside',
        '/gallery.jpg unknown',
        '/microdata.jpg article',
        '/post.jpg article',
      ]);
    },
    skip: chrome == null ? 'No installed headless Chrome' : false,
  );
}
