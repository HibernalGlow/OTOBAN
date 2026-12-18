import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'otoban_media_models.dart';
import 'otoban_media_scanner_script.dart';

@immutable
class OtobanMediaScanOptions {
  const OtobanMediaScanOptions({
    this.minNaturalImageSide = 100,
    this.minDisplayImageSide = 48,
    this.allowDirectHls = true,
    this.includeReferer = true,
    this.includeUserAgent = true,
    this.includeCookies = true,
  });

  final int minNaturalImageSide;
  final int minDisplayImageSide;
  final bool allowDirectHls;
  final bool includeReferer;
  final bool includeUserAgent;
  final bool includeCookies;
}

typedef OtobanCookieHeaderLookup = Future<String?> Function(Uri mediaUri);

/// Verifies RFC 6265 domain/path/secure/expiry matching so cookies are only
/// attached for [mediaUri]'s own matching domain.
bool otobanCookieMatchesUri(
  Cookie cookie,
  Uri mediaUri, {
  DateTime? now,
}) {
  if (cookie.name.trim().isEmpty) return false;
  if (mediaUri.scheme != 'http' && mediaUri.scheme != 'https') return false;
  if (cookie.isSecure == true && mediaUri.scheme != 'https') return false;

  final int? expires = cookie.expiresDate;
  if (expires != null && expires > 0) {
    final int currentMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    if (expires <= currentMs) return false;
  }

  final String rawDomain = (cookie.domain ?? '').trim().toLowerCase();
  final String host = mediaUri.host.toLowerCase();
  if (host.isEmpty) return false;
  if (rawDomain.isNotEmpty) {
    final bool allowSubdomains = rawDomain.startsWith('.');
    final String cleanDomain =
        allowSubdomains ? rawDomain.substring(1) : rawDomain;
    if (cleanDomain.isEmpty) return false;
    final bool domainMatch =
        host == cleanDomain || (allowSubdomains && host.endsWith('.$cleanDomain'));
    if (!domainMatch) return false;
  }

  final String rawPath = (cookie.path ?? '/').trim();
  if (rawPath.isNotEmpty && rawPath != '/') {
    final String uriPath = mediaUri.path.isEmpty ? '/' : mediaUri.path;
    final bool pathMatch =
        uriPath == rawPath ||
        uriPath.startsWith(rawPath.endsWith('/') ? rawPath : '$rawPath/');
    if (!pathMatch) return false;
  }

  return true;
}

/// Reads in-memory cookies strictly for [mediaUri]'s domain via WebView's
/// [CookieManager]. Returns `null` for incognito tabs or non-web URLs.
Future<String?> otobanWebViewCookieLookup(
  Uri mediaUri, {
  bool incognito = false,
  CookieManager? cookieManager,
}) async {
  if (incognito) return null;
  if ((mediaUri.scheme != 'http' && mediaUri.scheme != 'https') ||
      mediaUri.host.isEmpty) {
    return null;
  }
  try {
    final CookieManager manager = cookieManager ?? CookieManager.instance();
    final List<Cookie> cookies = await manager.getCookies(
      url: WebUri.uri(mediaUri),
    );
    final DateTime now = DateTime.now();
    final List<String> pairs = <String>[];
    for (final Cookie cookie in cookies) {
      if (!otobanCookieMatchesUri(cookie, mediaUri, now: now)) continue;
      final String value = cookie.value?.toString() ?? '';
      pairs.add('${cookie.name}=$value');
    }
    if (pairs.isEmpty) return null;
    return pairs.join('; ');
  } on Object {
    return null;
  }
}

/// Inspects rendered DOM media and produces deliverable [OtobanMediaItem]s while
/// strictly excluding `blob:`, MSE, and DRM/EME video streams.
class OtobanMediaScanner {
  const OtobanMediaScanner({
    this.options = const OtobanMediaScanOptions(),
  });

  final OtobanMediaScanOptions options;

  Future<OtobanMediaScanResult> scanWebView(
    InAppWebViewController controller, {
    required Uri fallbackPageUri,
    String fallbackTitle = '',
    OtobanCookieHeaderLookup? cookieHeader,
  }) async {
    final Object? raw = await controller.evaluateJavascript(
      source: kOtobanDomMediaScanScript,
    );
    return normalizeRawScan(
      raw,
      fallbackPageUri: fallbackPageUri,
      fallbackTitle: fallbackTitle,
      cookieHeader: cookieHeader,
    );
  }

  Future<OtobanMediaScanResult> normalizeRawScan(
    Object? raw, {
    required Uri fallbackPageUri,
    String fallbackTitle = '',
    OtobanCookieHeaderLookup? cookieHeader,
  }) async {
    final OtobanMediaScanResult normalized = normalizeOtobanMediaScan(
      raw,
      fallbackPageUri: fallbackPageUri,
      fallbackTitle: fallbackTitle,
      options: options,
    );
    if (!options.includeCookies ||
        cookieHeader == null ||
        normalized.items.isEmpty) {
      return normalized;
    }

    // Look up cookies strictly per media item's own URI domain; never reuse
    // pageUri's cookies on cross-domain media URLs and never place Cookie on
    // collection-level headers.

    final List<OtobanMediaItem> withCookies = <OtobanMediaItem>[];
    for (final OtobanMediaItem item in normalized.items) {
      if (item.uri.scheme != 'http' && item.uri.scheme != 'https') {
        withCookies.add(item);
        continue;
      }
      // Two files on the same origin can have different Cookie paths.
      final String? itemCookie = await cookieHeader(item.uri);
      if (itemCookie == null || itemCookie.isEmpty) {
        withCookies.add(item);
      } else {
        withCookies.add(
          item.copyWith(
            headers: <String, String>{...item.headers, 'Cookie': itemCookie},
          ),
        );
      }
    }
    return OtobanMediaScanResult(
      pageUri: normalized.pageUri,
      pageTitle: normalized.pageTitle,
      referer: normalized.referer,
      headers: normalized.headers,
      items: List<OtobanMediaItem>.unmodifiable(withCookies),
      rejected: normalized.rejected,
      userAgent: normalized.userAgent,
    );
  }
}

/// Normalizes a raw DOM media probe payload synchronously.
///
/// Follows Fushi's host-spoofing protection (`normalizeWebComicScan`): if the
/// page reports a `pageUrl` on a different host, [fallbackPageUri] wins.
OtobanMediaScanResult normalizeOtobanMediaScan(
  Object? raw, {
  required Uri fallbackPageUri,
  String fallbackTitle = '',
  OtobanMediaScanOptions options = const OtobanMediaScanOptions(),
}) {
  Object? decoded = raw;
  if (raw is String) {
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      decoded = null;
    }
  }
  final Uri safeFallback = fallbackPageUri.removeFragment();
  if (decoded is! Map) {
    return _emptyScan(safeFallback, fallbackTitle);
  }

  final Uri? reported = _httpUri(decoded['pageUrl']?.toString());
  final Uri base =
      reported != null &&
          reported.host.toLowerCase() == safeFallback.host.toLowerCase()
      ? reported.removeFragment()
      : safeFallback;

  final String rawTitle = (decoded['title']?.toString() ?? '').trim();
  final String fallbackTrimmed = fallbackTitle.trim();
  final String pageTitle = rawTitle.isNotEmpty
      ? rawTitle
      : (fallbackTrimmed.isNotEmpty ? fallbackTrimmed : base.host);
  final String userAgent = (decoded['userAgent']?.toString() ?? '').trim();
  final Uri? referer = _httpUri(base.toString());
  final Map<String, String> headers = Map<String, String>.unmodifiable(<String, String>{
    if (options.includeReferer && referer != null) 'Referer': referer.toString(),
    if (options.includeUserAgent && userAgent.isNotEmpty)
      'User-Agent': userAgent,
  });

  final List<OtobanMediaItem> items = <OtobanMediaItem>[];
  final List<OtobanRejectedMedia> rejected = <OtobanRejectedMedia>[];
  final Set<String> seen = <String>{};

  // Legacy scans separate images and videos without recording their order.
  // New scans supply the DOM index so filtering never groups media by type.
  final rawImages = decoded['images'];
  final rawVideos = decoded['videos'];
  final candidates = [
    if (rawImages is List)
      for (final Object? entry in rawImages) (entry: entry, video: false),
    if (rawVideos is List)
      for (final Object? entry in rawVideos) (entry: entry, video: true),
  ];
  int? order(Object? entry) =>
      entry is Map && entry['order'] is int ? entry['order'] as int : null;
  if (candidates.every((c) => order(c.entry) != null)) {
    candidates.sort((a, b) => order(a.entry)!.compareTo(order(b.entry)!));
  }
  for (final candidate in candidates) {
    final collect = candidate.video ? _collectVideo : _collectImage;
    collect(
      candidate.entry,
      base: base,
      pageTitle: pageTitle,
      referer: referer,
      headers: headers,
      options: options,
      seen: seen,
      items: items,
      rejected: rejected,
    );
  }

  return OtobanMediaScanResult(
    pageUri: base,
    pageTitle: pageTitle,
    referer: referer,
    headers: headers,
    items: List<OtobanMediaItem>.unmodifiable(items),
    rejected: List<OtobanRejectedMedia>.unmodifiable(rejected),
    userAgent: userAgent,
  );
}

OtobanMediaScanResult _emptyScan(Uri pageUri, String fallbackTitle) {
  final String title = fallbackTitle.trim().isNotEmpty
      ? fallbackTitle.trim()
      : pageUri.host;
  final Map<String, String> headers = Map<String, String>.unmodifiable(<String, String>{
    if (_httpUri(pageUri.toString()) != null) 'Referer': pageUri.toString(),
  });
  return OtobanMediaScanResult(
    pageUri: pageUri,
    pageTitle: title,
    referer: _httpUri(pageUri.toString()),
    headers: headers,
    items: const <OtobanMediaItem>[],
  );
}

OtobanMediaRegion _region(Object? entry) => switch (entry) {
  {'region': 'article'} => OtobanMediaRegion.article,
  {'region': 'outside'} => OtobanMediaRegion.outside,
  _ => OtobanMediaRegion.unknown,
};

void _collectImage(
  Object? entry, {
  required Uri base,
  required String pageTitle,
  required Uri? referer,
  required Map<String, String> headers,
  required OtobanMediaScanOptions options,
  required Set<String> seen,
  required List<OtobanMediaItem> items,
  required List<OtobanRejectedMedia> rejected,
}) {
  final String rawUrl;
  final int? w;
  final int? h;
  final int? dw;
  final int? dh;
  final String? label;

  if (entry is String) {
    rawUrl = entry.trim();
    w = null;
    h = null;
    dw = null;
    dh = null;
    label = null;
  } else if (entry is Map) {
    rawUrl = (entry['url']?.toString() ?? '').trim();
    w = _positiveInt(entry['w'] ?? entry['width']);
    h = _positiveInt(entry['h'] ?? entry['height']);
    dw = _positiveInt(entry['dw']);
    dh = _positiveInt(entry['dh']);
    label = _nonEmpty(entry['label']);
  } else {
    return;
  }

  if (rawUrl.isEmpty) {
    rejected.add(
      OtobanRejectedMedia(
        type: OtobanMediaType.image,
        reason: OtobanRejectedMediaReason.missingUrl,
        label: label ?? '',
      ),
    );
    return;
  }

  final OtobanRejectedMediaReason? schemeFailure = _classifyUnplayableRawUrl(
    rawUrl,
  );
  if (schemeFailure != null) {
    rejected.add(
      OtobanRejectedMedia(
        type: OtobanMediaType.image,
        reason: schemeFailure,
        rawSource: rawUrl,
        label: label ?? '',
      ),
    );
    return;
  }

  final Uri? resolved = resolveOtobanWebMediaUrl(base, rawUrl);
  if (resolved == null) {
    rejected.add(
      OtobanRejectedMedia(
        type: OtobanMediaType.image,
        reason: OtobanRejectedMediaReason.nonWebScheme,
        rawSource: rawUrl,
        label: label ?? '',
      ),
    );
    return;
  }

  if (w != null && h != null) {
    if (math.max(w, h) < options.minNaturalImageSide) {
      rejected.add(
        OtobanRejectedMedia(
          type: OtobanMediaType.image,
          reason: OtobanRejectedMediaReason.tooSmall,
          rawSource: resolved.toString(),
          label: label ?? '',
        ),
      );
      return;
    }
  } else if (dw != null && dh != null) {
    if (math.max(dw, dh) < options.minDisplayImageSide) {
      rejected.add(
        OtobanRejectedMedia(
          type: OtobanMediaType.image,
          reason: OtobanRejectedMediaReason.tooSmall,
          rawSource: resolved.toString(),
          label: label ?? '',
        ),
      );
      return;
    }
  }

  final String dedupeKey = 'image:${resolved.toString()}';
  if (!seen.add(dedupeKey)) return;

  items.add(
    OtobanMediaItem(
      uri: resolved,
      type: OtobanMediaType.image,
      region: _region(entry),
      pageUri: base,
      pageTitle: pageTitle,
      referer: referer,
      headers: headers,
      width: w ?? dw,
      height: h ?? dh,
      label: label,
    ),
  );
}

void _collectVideo(
  Object? entry, {
  required Uri base,
  required String pageTitle,
  required Uri? referer,
  required Map<String, String> headers,
  required OtobanMediaScanOptions options,
  required Set<String> seen,
  required List<OtobanMediaItem> items,
  required List<OtobanRejectedMedia> rejected,
}) {
  if (entry is! Map) return;
  final String currentSrc = (entry['currentSrc']?.toString() ?? '').trim();
  final String srcAttr = (entry['src']?.toString() ?? '').trim();
  final String label = _nonEmpty(entry['label']) ?? '';
  final bool drm = entry['drm'] == true || entry['mediaKeys'] == true;
  final bool mse = entry['mse'] == true || entry['srcObject'] == true;
  final String primaryRaw = currentSrc.isNotEmpty ? currentSrc : srcAttr;

  if (drm) {
    rejected.add(
      OtobanRejectedMedia(
        type: OtobanMediaType.video,
        reason: OtobanRejectedMediaReason.drmEncrypted,
        rawSource: primaryRaw,
        label: label,
      ),
    );
    return;
  }

  if (mse) {
    rejected.add(
      OtobanRejectedMedia(
        type: OtobanMediaType.video,
        reason: OtobanRejectedMediaReason.mseStream,
        rawSource: primaryRaw,
        label: label,
      ),
    );
    return;
  }

  // If the <video> itself is actively bound to a blob: or mediastream: URL,
  // reject the whole <video> so an unrelated/fallback <source> is not mistaken
  // for a directly playable stream.
  final OtobanRejectedMediaReason? activeFailure = primaryRaw.isEmpty
      ? null
      : _classifyUnplayableRawUrl(primaryRaw);
  if (activeFailure == OtobanRejectedMediaReason.blobUrl ||
      activeFailure == OtobanRejectedMediaReason.mseStream) {
    rejected.add(
      OtobanRejectedMedia(
        type: OtobanMediaType.video,
        reason: activeFailure!,
        rawSource: primaryRaw,
        label: label,
      ),
    );
    return;
  }

  final List<({String url, String? mimeType})> candidates =
      <({String url, String? mimeType})>[];
  if (currentSrc.isNotEmpty) {
    candidates.add((url: currentSrc, mimeType: _nonEmpty(entry['mimeType'])));
  }
  if (srcAttr.isNotEmpty && srcAttr != currentSrc) {
    candidates.add((url: srcAttr, mimeType: _nonEmpty(entry['mimeType'])));
  }
  final Object? rawSources = entry['sources'];
  if (rawSources is List) {
    for (final Object? source in rawSources) {
      if (source is Map) {
        final String u = (source['src']?.toString() ?? '').trim();
        if (u.isNotEmpty) {
          candidates.add((url: u, mimeType: _nonEmpty(source['type'])));
        }
      } else if (source is String && source.trim().isNotEmpty) {
        candidates.add((url: source.trim(), mimeType: null));
      }
    }
  }

  if (candidates.isEmpty) {
    rejected.add(
      OtobanRejectedMedia(
        type: OtobanMediaType.video,
        reason: OtobanRejectedMediaReason.missingUrl,
        label: label,
      ),
    );
    return;
  }

  final Uri? poster = _resolvePoster(base, entry['poster']?.toString());
  final int? w = _positiveInt(entry['w'] ?? entry['width']);
  final int? h = _positiveInt(entry['h'] ?? entry['height']);
  final double? duration = _positiveDouble(entry['duration']);

  for (final ({String url, String? mimeType}) candidate in candidates) {
    final OtobanRejectedMediaReason? rawFailure = _classifyUnplayableRawUrl(
      candidate.url,
    );
    if (rawFailure != null) {
      rejected.add(
        OtobanRejectedMedia(
          type: OtobanMediaType.video,
          reason: rawFailure,
          rawSource: candidate.url,
          label: label,
        ),
      );
      continue;
    }
    final Uri? resolved = resolveOtobanWebMediaUrl(base, candidate.url);
    if (resolved == null) {
      rejected.add(
        OtobanRejectedMedia(
          type: OtobanMediaType.video,
          reason: OtobanRejectedMediaReason.nonWebScheme,
          rawSource: candidate.url,
          label: label,
        ),
      );
      continue;
    }
    if (_isMseManifest(resolved, candidate.mimeType, options: options)) {
      rejected.add(
        OtobanRejectedMedia(
          type: OtobanMediaType.video,
          reason: OtobanRejectedMediaReason.mseStream,
          rawSource: resolved.toString(),
          label: label,
        ),
      );
      continue;
    }

    final String dedupeKey = 'video:${resolved.toString()}';
    if (!seen.add(dedupeKey)) continue;

    items.add(
      OtobanMediaItem(
        uri: resolved,
        type: OtobanMediaType.video,
        region: _region(entry),
        pageUri: base,
        pageTitle: pageTitle,
        poster: poster,
        referer: referer,
        headers: headers,
        width: w,
        height: h,
        durationSeconds: duration,
        mimeType: candidate.mimeType,
        label: label.isEmpty ? null : label,
      ),
    );
  }
}

OtobanRejectedMediaReason? _classifyUnplayableRawUrl(String raw) {
  final String lower = raw.trim().toLowerCase();
  if (lower.startsWith('blob:')) return OtobanRejectedMediaReason.blobUrl;
  if (lower.startsWith('mediastream:')) {
    return OtobanRejectedMediaReason.mseStream;
  }
  if (RegExp(r'^[a-z][a-z0-9+.-]*:').hasMatch(lower) &&
      !lower.startsWith('http:') &&
      !lower.startsWith('https:')) {
    return OtobanRejectedMediaReason.nonWebScheme;
  }
  return null;
}

bool _isMseManifest(
  Uri uri,
  String? mimeType, {
  required OtobanMediaScanOptions options,
}) {
  final String path = uri.path.toLowerCase();
  final String mime = (mimeType ?? '').split(';').first.trim().toLowerCase();
  if (path.endsWith('.mpd') || mime == 'application/dash+xml') {
    return true;
  }
  if (!options.allowDirectHls &&
      (path.endsWith('.m3u8') ||
          mime == 'application/vnd.apple.mpegurl' ||
          mime == 'application/x-mpegurl')) {
    return true;
  }
  return false;
}

Uri? _resolvePoster(Uri base, String? rawPoster) {
  if (rawPoster == null || rawPoster.trim().isEmpty) return null;
  if (_classifyUnplayableRawUrl(rawPoster) != null) return null;
  return resolveOtobanWebMediaUrl(base, rawPoster);
}

Uri? resolveOtobanWebMediaUrl(Uri base, String value) {
  final String trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  final Uri? parsed = Uri.tryParse(trimmed);
  if (parsed == null) return null;
  final Uri resolved;
  try {
    resolved = base.resolveUri(parsed);
  } on FormatException {
    return null;
  }
  if (resolved.scheme != 'http' && resolved.scheme != 'https') return null;
  if (resolved.host.isEmpty) return null;
  return resolved.removeFragment();
}

Uri? _httpUri(String? value) {
  if (value == null || value.isEmpty) return null;
  final Uri? uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty) {
    return null;
  }
  return uri;
}

String? _nonEmpty(Object? value) {
  final String? text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}

int? _positiveInt(Object? value) {
  final int? parsed = value is num ? value.toInt() : int.tryParse('$value');
  return parsed == null || parsed <= 0 ? null : parsed;
}

double? _positiveDouble(Object? value) {
  final double? parsed = value is num
      ? value.toDouble()
      : double.tryParse('$value');
  return parsed == null || !parsed.isFinite || parsed <= 0 ? null : parsed;
}
