import 'package:flutter/foundation.dart';

/// Media kind deliverable to a downstream Reader / Player.
enum OtobanMediaType { image, video }

/// Evidence from the rendered DOM. Absence of article evidence is [unknown].
enum OtobanMediaRegion { article, outside, unknown }

/// Why a candidate DOM element was excluded instead of being sent to Reader.
enum OtobanRejectedMediaReason {
  blobUrl,
  mseStream,
  drmEncrypted,
  nonWebScheme,
  missingUrl,
  tooSmall;

  /// True for unsupported stream technologies whose exclusion reason should be
  /// surfaced directly to users in the UI.
  bool get isUnsupportedStream =>
      this == blobUrl || this == mseStream || this == drmEncrypted;
}

@immutable
class OtobanRejectedMedia {
  const OtobanRejectedMedia({
    required this.type,
    required this.reason,
    this.rawSource = '',
    this.label = '',
  });

  final OtobanMediaType type;
  final OtobanRejectedMediaReason reason;
  final String rawSource;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is OtobanRejectedMedia &&
      other.type == type &&
      other.reason == reason &&
      other.rawSource == rawSource &&
      other.label == label;

  @override
  int get hashCode => Object.hash(type, reason, rawSource, label);
}

/// Deliverable media item extracted from the current rendered DOM.
///
/// Request [headers] (such as `User-Agent`, `Referer`, and domain-scoped
/// `Cookie`) are held strictly in memory for the active Reader / detail session,
/// stripped from [toJson] / [toString], and released when [release] is called.
class OtobanMediaItem {
  OtobanMediaItem({
    required this.uri,
    required this.type,
    required this.pageUri,
    required this.pageTitle,
    this.region = OtobanMediaRegion.unknown,
    this.poster,
    this.referer,
    Map<String, String> headers = const <String, String>{},
    this.width,
    this.height,
    this.durationSeconds,
    this.mimeType,
    this.label,
  }) : _headers = headers.isEmpty
           ? null
           : Map<String, String>.from(headers);

  final Uri uri;
  final OtobanMediaType type;
  final Uri pageUri;
  final String pageTitle;
  final OtobanMediaRegion region;
  final Uri? poster;
  final Uri? referer;
  Map<String, String>? _headers;
  bool _released = false;
  final int? width;
  final int? height;
  final double? durationSeconds;
  final String? mimeType;
  final String? label;

  /// Whether volatile in-memory request headers (`Cookie`, `User-Agent`,
  /// `Referer`) have been released.
  bool get isReleased => _released;

  /// Active in-memory request headers for this media URI, or empty once
  /// [release] is called.
  Map<String, String> get headers {
    final Map<String, String>? map = _headers;
    if (_released || map == null || map.isEmpty) {
      return const <String, String>{};
    }
    return Map<String, String>.unmodifiable(map);
  }

  /// Releases volatile in-memory request headers (`User-Agent`, `Referer`,
  /// `Cookie`) when the Reader / detail session closes.
  void release() {
    _released = true;
    _headers?.clear();
    _headers = null;
  }

  OtobanMediaItem copyWith({
    Uri? uri,
    OtobanMediaType? type,
    Uri? pageUri,
    String? pageTitle,
    OtobanMediaRegion? region,
    Uri? poster,
    Uri? referer,
    Map<String, String>? headers,
    int? width,
    int? height,
    double? durationSeconds,
    String? mimeType,
    String? label,
  }) => OtobanMediaItem(
    uri: uri ?? this.uri,
    type: type ?? this.type,
    pageUri: pageUri ?? this.pageUri,
    pageTitle: pageTitle ?? this.pageTitle,
    region: region ?? this.region,
    poster: poster ?? this.poster,
    referer: referer ?? this.referer,
    headers: headers ?? this.headers,
    width: width ?? this.width,
    height: height ?? this.height,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    mimeType: mimeType ?? this.mimeType,
    label: label ?? this.label,
  );

  /// Serializes public media metadata only; `Cookie` and sensitive credentials
  /// are never persisted or serialized.
  Map<String, Object?> toJson() => <String, Object?>{
    'uri': uri.toString(),
    'type': type.name,
    'region': region.name,
    'pageUri': pageUri.toString(),
    'pageTitle': pageTitle,
    if (poster != null) 'poster': poster.toString(),
    if (referer != null) 'referer': referer.toString(),
    'headers': _sanitizedPublicHeaders(headers),
    if (width != null) 'width': width,
    if (height != null) 'height': height,
    if (durationSeconds != null) 'durationSeconds': durationSeconds,
    if (mimeType != null) 'mimeType': mimeType,
    if (label != null) 'label': label,
  };

  @override
  String toString() =>
      'OtobanMediaItem(type: ${type.name}, uri: $uri, released: $_released)';

  @override
  bool operator ==(Object other) =>
      other is OtobanMediaItem &&
      other.uri == uri &&
      other.type == type &&
      other.pageUri == pageUri &&
      other.pageTitle == pageTitle &&
      other.region == region &&
      other.poster == poster &&
      other.referer == referer &&
      mapEquals(other.headers, headers) &&
      other.width == width &&
      other.height == height &&
      other.durationSeconds == durationSeconds &&
      other.mimeType == mimeType &&
      other.label == label;

  @override
  int get hashCode => Object.hash(
    uri,
    type,
    pageUri,
    pageTitle,
    region,
    poster,
    referer,
    Object.hashAll(headers.entries.map((e) => Object.hash(e.key, e.value))),
    width,
    height,
    durationSeconds,
    mimeType,
    label,
  );
}

/// Collection sent via `onSendToReader` after user multi-selection.
///
/// The downstream Reader/detail host should call [release] when closing the
/// session so in-memory `User-Agent`, `Referer`, and domain `Cookie` headers
/// are freed immediately.
class OtobanMediaCollection {
  OtobanMediaCollection({
    required this.pageUri,
    required this.pageTitle,
    required List<OtobanMediaItem> items,
    this.downloadOnSend = false,
    this.referer,
    Map<String, String> headers = const <String, String>{},
  }) : items = List<OtobanMediaItem>.unmodifiable(items),
       _headers = headers.isEmpty
           ? null
           : Map<String, String>.from(
               _stripCookieHeaders(headers),
             );

  final Uri pageUri;
  final String pageTitle;
  final Uri? referer;
  Map<String, String>? _headers;
  bool _released = false;
  final List<OtobanMediaItem> items;

  /// One-shot request for this selection only. Do not serialize or restore it.
  final bool downloadOnSend;

  bool get isReleased => _released;
  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;
  int get length => items.length;

  /// Collection-level shared non-cookie headers (`Referer`, `User-Agent`), or
  /// empty once [release] is called.
  Map<String, String> get headers {
    final Map<String, String>? map = _headers;
    if (_released || map == null || map.isEmpty) {
      return const <String, String>{};
    }
    return Map<String, String>.unmodifiable(map);
  }

  /// Releases volatile in-memory request headers from this collection and all
  /// contained [items]. Call when closing the Reader or detail view.
  void release() {
    _released = true;
    _headers?.clear();
    _headers = null;
    for (final OtobanMediaItem item in items) {
      item.release();
    }
  }

  List<OtobanMediaItem> get images => items
      .where((OtobanMediaItem item) => item.type == OtobanMediaType.image)
      .toList(growable: false);

  List<OtobanMediaItem> get videos => items
      .where((OtobanMediaItem item) => item.type == OtobanMediaType.video)
      .toList(growable: false);

  /// Serializes public media metadata only; `Cookie` headers are omitted.
  Map<String, Object?> toJson() => <String, Object?>{
    'pageUri': pageUri.toString(),
    'pageTitle': pageTitle,
    if (referer != null) 'referer': referer.toString(),
    'headers': _sanitizedPublicHeaders(headers),
    'items': <Map<String, Object?>>[
      for (final OtobanMediaItem item in items) item.toJson(),
    ],
  };

  @override
  String toString() =>
      'OtobanMediaCollection(pageUri: $pageUri, count: ${items.length}, '
      'released: $_released)';

  @override
  bool operator ==(Object other) =>
      other is OtobanMediaCollection &&
      other.pageUri == pageUri &&
      other.pageTitle == pageTitle &&
      other.referer == referer &&
      mapEquals(other.headers, headers) &&
      other.downloadOnSend == downloadOnSend &&
      listEquals(other.items, items);

  @override
  int get hashCode => Object.hash(
    pageUri,
    pageTitle,
    referer,
    Object.hashAll(headers.entries.map((e) => Object.hash(e.key, e.value))),
    downloadOnSend,
    Object.hashAll(items),
  );
}

/// Raw + filtered scan outcome before user selection.
class OtobanMediaScanResult {
  OtobanMediaScanResult({
    required this.pageUri,
    required this.pageTitle,
    required this.items,
    this.rejected = const <OtobanRejectedMedia>[],
    this.referer,
    Map<String, String> headers = const <String, String>{},
    this.userAgent = '',
  }) : _headers = headers.isEmpty
           ? null
           : Map<String, String>.from(
               _stripCookieHeaders(headers),
             );

  final Uri pageUri;
  final String pageTitle;
  final Uri? referer;
  Map<String, String>? _headers;
  final List<OtobanMediaItem> items;
  final List<OtobanRejectedMedia> rejected;
  final String userAgent;

  Map<String, String> get headers {
    final Map<String, String>? map = _headers;
    if (map == null || map.isEmpty) return const <String, String>{};
    return Map<String, String>.unmodifiable(map);
  }

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;

  List<OtobanRejectedMedia> get rejectedUnsupportedMedia => rejected
      .where((OtobanRejectedMedia r) => r.reason.isUnsupportedStream)
      .toList(growable: false);

  int get rejectedVideoCount => rejected
      .where((OtobanRejectedMedia r) => r.type == OtobanMediaType.video)
      .length;

  /// Releases all volatile in-memory headers from this scan result and items.
  void release() {
    _headers?.clear();
    _headers = null;
    for (final OtobanMediaItem item in items) {
      item.release();
    }
  }

  /// Releases volatile headers on every scanned item NOT in [kept].
  void releaseExcept(Iterable<OtobanMediaItem> kept) {
    final Set<OtobanMediaItem> retained = Set<OtobanMediaItem>.identity()
      ..addAll(kept);
    _headers?.clear();
    _headers = null;
    for (final OtobanMediaItem item in items) {
      if (!retained.contains(item)) {
        item.release();
      }
    }
  }
}

Map<String, String> _stripCookieHeaders(Map<String, String> headers) {
  final Map<String, String> out = <String, String>{};
  for (final MapEntry<String, String> entry in headers.entries) {
    final String lower = entry.key.toLowerCase();
    if (lower == 'cookie' || lower == 'set-cookie') continue;
    out[entry.key] = entry.value;
  }
  return out;
}

Map<String, String> _sanitizedPublicHeaders(Map<String, String> headers) {
  final Map<String, String> out = <String, String>{};
  for (final MapEntry<String, String> entry in headers.entries) {
    final String lower = entry.key.toLowerCase();
    if (lower == 'cookie' ||
        lower == 'set-cookie' ||
        lower == 'authorization' ||
        lower == 'proxy-authorization') {
      continue;
    }
    out[entry.key] = entry.value;
  }
  return out;
}
