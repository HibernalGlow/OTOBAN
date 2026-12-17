import 'dart:convert';

import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otoban_browser/otoban_browser.dart';

void main() {
  group('normalizeOtobanMediaScan & OtobanMediaScanner', () {
    final Uri pageUri = Uri.parse('https://example.org/watch/ep1#player');

    test('collects valid DOM images and directly playable videos with headers', () {
      final OtobanMediaScanResult result = normalizeOtobanMediaScan(
        <String, Object?>{
          'pageUrl': 'https://example.org/watch/ep1',
          'title': 'Episode 1',
          'userAgent': 'OtobanTest/1.0',
          'images': <Object?>[
            <String, Object?>{
              'url': '/covers/01.jpg',
              'w': 1200,
              'h': 800,
              'label': 'Cover Page',
            },
            <String, Object?>{
              'url': '/icons/tiny.png',
              'w': 24,
              'h': 24,
            },
          ],
          'videos': <Object?>[
            <String, Object?>{
              'currentSrc': 'https://cdn.example.org/video/ep1.mp4',
              'poster': '/posters/ep1.jpg',
              'mimeType': 'video/mp4',
              'w': 1920,
              'h': 1080,
              'duration': 95.5,
              'label': 'Main MP4',
            },
            <String, Object?>{
              'src': 'https://cdn.example.org/hls/ep1.m3u8',
              'mimeType': 'application/vnd.apple.mpegurl',
              'label': 'Direct HLS',
            },
          ],
        },
        fallbackPageUri: pageUri,
        fallbackTitle: 'Fallback Title',
      );

      expect(result.pageUri, Uri.parse('https://example.org/watch/ep1'));
      expect(result.pageTitle, 'Episode 1');
      expect(result.referer, Uri.parse('https://example.org/watch/ep1'));
      expect(result.headers['Referer'], 'https://example.org/watch/ep1');
      expect(result.headers['User-Agent'], 'OtobanTest/1.0');
      expect(result.headers.containsKey('Cookie'), isFalse);

      expect(result.items, hasLength(3));
      final OtobanMediaItem cover = result.items[0];
      expect(cover.type, OtobanMediaType.image);
      expect(cover.uri, Uri.parse('https://example.org/covers/01.jpg'));
      expect(cover.label, 'Cover Page');
      expect(cover.referer, Uri.parse('https://example.org/watch/ep1'));
      expect(cover.headers['Referer'], 'https://example.org/watch/ep1');
      expect(cover.headers['User-Agent'], 'OtobanTest/1.0');

      final OtobanMediaItem mp4 = result.items[1];
      expect(mp4.type, OtobanMediaType.video);
      expect(mp4.uri, Uri.parse('https://cdn.example.org/video/ep1.mp4'));
      expect(mp4.poster, Uri.parse('https://example.org/posters/ep1.jpg'));
      expect(mp4.durationSeconds, 95.5);
      expect(mp4.mimeType, 'video/mp4');

      expect(result.rejected, hasLength(1));
      expect(result.rejected.single.reason, OtobanRejectedMediaReason.tooSmall);
    });

    test('strictly rejects blob:, mediastream:, MSE, and DRM/EME videos', () {
      final OtobanMediaScanResult result = normalizeOtobanMediaScan(
        <String, Object?>{
          'pageUrl': 'https://video.example.org/v/1',
          'title': 'Streams',
          'images': <Object?>[
            <String, Object?>{
              'url': 'blob:https://video.example.org/img-blob',
              'label': 'Canvas blob image',
            },
          ],
          'videos': <Object?>[
            <String, Object?>{
              'currentSrc': 'blob:https://video.example.org/abc-123',
              'sources': <Object?>[
                <String, Object?>{
                  'src': 'https://cdn.example.org/fallback.mp4',
                  'type': 'video/mp4',
                },
              ],
              'label': 'Blob masked fallback',
            },
            <String, Object?>{
              'currentSrc': 'blob:https://video.example.org/mse-999',
              'mse': true,
              'label': 'MSE Video',
            },
            <String, Object?>{
              'currentSrc': 'https://cdn.example.org/live/stream',
              'srcObject': true,
              'label': 'SrcObject Video',
            },
            <String, Object?>{
              'currentSrc': 'https://cdn.example.org/dash/manifest.mpd',
              'mimeType': 'application/dash+xml',
              'label': 'DASH MPD',
            },
            <String, Object?>{
              'currentSrc': 'https://cdn.example.org/drm/movie.mp4',
              'drm': true,
              'mediaKeys': true,
              'label': 'DRM Protected',
            },
          ],
        },
        fallbackPageUri: Uri.parse('https://video.example.org/v/1'),
      );

      expect(result.items, isEmpty);
      expect(result.rejectedVideoCount, 5);
      expect(result.rejectedUnsupportedMedia, hasLength(6));
      expect(
        result.rejected.map((OtobanRejectedMedia r) => r.reason).toList(),
        <OtobanRejectedMediaReason>[
          OtobanRejectedMediaReason.blobUrl,
          OtobanRejectedMediaReason.blobUrl,
          OtobanRejectedMediaReason.mseStream,
          OtobanRejectedMediaReason.mseStream,
          OtobanRejectedMediaReason.mseStream,
          OtobanRejectedMediaReason.drmEncrypted,
        ],
      );
    });

    test('host spoofing guard prevents untrusted cross-host pageUrl', () {
      final OtobanMediaScanResult result = normalizeOtobanMediaScan(
        <String, Object?>{
          'pageUrl': 'https://evil.attacker.invalid/spoof',
          'images': <Object?>[
            <String, Object?>{'url': '/p1.jpg', 'w': 600, 'h': 900},
          ],
        },
        fallbackPageUri: Uri.parse('https://trusted.example.org/chapter/1'),
      );

      expect(result.pageUri, Uri.parse('https://trusted.example.org/chapter/1'));
      expect(
        result.items.single.uri,
        Uri.parse('https://trusted.example.org/p1.jpg'),
      );
      expect(
        result.items.single.referer,
        Uri.parse('https://trusted.example.org/chapter/1'),
      );
    });

    test(
      'Cookie is domain-scoped per media URI, omitted from collection/JSON/logs, '
      'and wiped when release() is called',
      () async {
        const OtobanMediaScanner scanner = OtobanMediaScanner();
        final List<Uri> requestedCookieUris = <Uri>[];
        final OtobanMediaScanResult scanResult = await scanner.normalizeRawScan(
          <String, Object?>{
            'pageUrl': 'https://member.example.org/post/9',
            'title': 'Protected Post',
            'userAgent': 'OtobanUA/2.0',
            'images': <Object?>[
              <String, Object?>{
                'url': 'https://member.example.org/media/a.jpg',
                'w': 800,
                'h': 600,
              },
              <String, Object?>{
                'url': 'https://public-cdn.other.net/media/b.jpg',
                'w': 800,
                'h': 600,
              },
            ],
          },
          fallbackPageUri: Uri.parse('https://member.example.org/post/9'),
          cookieHeader: (Uri mediaUri) async {
            requestedCookieUris.add(mediaUri);
            if (mediaUri.host == 'member.example.org') {
              return 'sid=secret-member-cookie';
            }
            return null;
          },
        );

        // Must never query or copy pageUri cookie onto foreign CDN media.
        expect(
          requestedCookieUris,
          <Uri>[
            Uri.parse('https://member.example.org/media/a.jpg'),
            Uri.parse('https://public-cdn.other.net/media/b.jpg'),
          ],
        );
        expect(scanResult.headers.containsKey('Cookie'), isFalse);

        final OtobanMediaItem firstParty = scanResult.items[0];
        final OtobanMediaItem thirdParty = scanResult.items[1];
        expect(firstParty.headers['Cookie'], 'sid=secret-member-cookie');
        expect(firstParty.headers['Referer'], 'https://member.example.org/post/9');
        expect(firstParty.headers['User-Agent'], 'OtobanUA/2.0');
        expect(thirdParty.headers.containsKey('Cookie'), isFalse);

        // Ensure JSON serialization and logs never expose Cookie.
        final String encoded = jsonEncode(firstParty.toJson());
        expect(encoded, isNot(contains('secret-member-cookie')));
        expect(encoded, isNot(contains('"Cookie"')));
        expect(firstParty.toString(), isNot(contains('secret-member-cookie')));

        final OtobanMediaCollection collection = OtobanMediaCollection(
          pageUri: scanResult.pageUri,
          pageTitle: scanResult.pageTitle,
          referer: scanResult.referer,
          headers: <String, String>{
            ...scanResult.headers,
            'Cookie': 'must-be-stripped',
          },
          items: <OtobanMediaItem>[firstParty],
        );
        expect(collection.headers.containsKey('Cookie'), isFalse);
        expect(
          jsonEncode(collection.toJson()),
          isNot(contains('secret-member-cookie')),
        );
        expect(collection.toString(), isNot(contains('secret-member-cookie')));

        // Selective release of rejected/unpicked items frees unused headers immediately.
        scanResult.releaseExcept(collection.items);
        expect(thirdParty.isReleased, isTrue);
        expect(thirdParty.headers, isEmpty);
        expect(firstParty.isReleased, isFalse);

        // Closing detail/Reader releases the active collection's memory headers.
        collection.release();
        expect(collection.isReleased, isTrue);
        expect(collection.headers, isEmpty);
        expect(firstParty.isReleased, isTrue);
        expect(firstParty.headers, isEmpty);
      },
    );

    test('otobanCookieMatchesUri enforces domain, path, secure, and expiry', () {
      final DateTime now = DateTime.utc(2026, 12, 17);
      final Cookie exactCookie = Cookie(
        name: 'auth',
        value: '1',
        domain: 'media.example.org',
        path: '/private',
        isSecure: true,
        expiresDate: now.add(const Duration(hours: 1)).millisecondsSinceEpoch,
      );
      final Cookie subCookie = Cookie(
        name: 'sub',
        value: '2',
        domain: '.example.org',
        path: '/',
        isSecure: true,
      );
      final Cookie expiredCookie = Cookie(
        name: 'old',
        value: '0',
        domain: '.example.org',
        expiresDate: now.subtract(const Duration(seconds: 1)).millisecondsSinceEpoch,
      );

      expect(
        otobanCookieMatchesUri(
          exactCookie,
          Uri.parse('https://media.example.org/private/1.jpg'),
          now: now,
        ),
        isTrue,
      );
      expect(
        otobanCookieMatchesUri(
          exactCookie,
          Uri.parse('https://cdn.media.example.org/private/1.jpg'),
          now: now,
        ),
        isFalse,
      );
      expect(
        otobanCookieMatchesUri(
          exactCookie,
          Uri.parse('https://media.example.org/public/1.jpg'),
          now: now,
        ),
        isFalse,
      );
      expect(
        otobanCookieMatchesUri(
          exactCookie,
          Uri.parse('http://media.example.org/private/1.jpg'),
          now: now,
        ),
        isFalse,
      );
      expect(
        otobanCookieMatchesUri(
          subCookie,
          Uri.parse('https://cdn.example.org/video.mp4'),
          now: now,
        ),
        isTrue,
      );
      expect(
        otobanCookieMatchesUri(
          expiredCookie,
          Uri.parse('https://cdn.example.org/video.mp4'),
          now: now,
        ),
        isFalse,
      );
    });
  });
}
