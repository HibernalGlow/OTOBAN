import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'otoban_browser_sites.dart';
import 'otoban_browser_store.dart';
import 'otoban_memory_browser_store.dart';

enum OtobanSuggestionKind { bookmark, history, search }

@immutable
class OtobanSuggestion {
  const OtobanSuggestion.page({
    required this.kind,
    required this.title,
    required Uri this.url,
  }) : query = null;

  const OtobanSuggestion.search(String this.query)
    : kind = OtobanSuggestionKind.search,
      title = query,
      url = null;

  final OtobanSuggestionKind kind;
  final String title;
  final Uri? url;
  final String? query;

  @override
  bool operator ==(Object other) =>
      other is OtobanSuggestion &&
      other.kind == kind &&
      other.title == title &&
      other.url == url &&
      other.query == query;

  @override
  int get hashCode => Object.hash(kind, title, url, query);
}

String _normalizedUrlText(Uri url) {
  String text = url.toString();
  text = text.replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), '');
  text = text.replaceFirst(RegExp(r'^www\.', caseSensitive: false), '');
  return normalizeOtobanSearchText(text);
}

List<OtobanSuggestion> rankOtobanLocalSuggestions({
  required String input,
  required List<OtobanBookmark> bookmarks,
  required List<OtobanHistoryEntry> history,
  int limit = 6,
}) {
  final String needle = normalizeOtobanSearchText(
    input.trim().replaceFirst(RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://'), ''),
  ).replaceFirst(RegExp('^www'), '');
  if (needle.isEmpty || limit <= 0) return const <OtobanSuggestion>[];

  final Map<String, OtobanHistoryEntry> historyByUrl =
      <String, OtobanHistoryEntry>{
        for (final OtobanHistoryEntry e in history) e.url.toString(): e,
      };

  final Map<String, _Candidate> byUrl = <String, _Candidate>{};

  int? matchRank(String title, Uri url) {
    final String t = normalizeOtobanSearchText(title);
    final String u = _normalizedUrlText(url);
    if (t.startsWith(needle) || u.startsWith(needle)) return 0;
    if (t.contains(needle) || u.contains(needle)) return 1;
    return null;
  }

  for (final OtobanBookmark b in bookmarks) {
    final Uri? url = b.url;
    if (url == null) continue;
    final int? rank = matchRank(b.title, url);
    if (rank == null) continue;
    final OtobanHistoryEntry? h = historyByUrl[url.toString()];
    final _Candidate candidate = _Candidate(
      kind: OtobanSuggestionKind.bookmark,
      title: b.title.trim().isEmpty ? (h?.title ?? url.host) : b.title,
      url: url,
      matchRank: rank,
      visitCount: h?.visitCount ?? 0,
      lastVisitedAt: h?.lastVisitedAt,
    );
    final _Candidate? existing = byUrl[url.toString()];
    if (existing == null || candidate.compareTo(existing) < 0) {
      byUrl[url.toString()] = candidate;
    }
  }
  for (final OtobanHistoryEntry h in history) {
    final String key = h.url.toString();
    if (byUrl.containsKey(key)) continue;
    final int? rank = matchRank(h.title, h.url);
    if (rank == null) continue;
    byUrl[key] = _Candidate(
      kind: OtobanSuggestionKind.history,
      title: h.title.trim().isEmpty ? h.url.host : h.title,
      url: h.url,
      matchRank: rank,
      visitCount: h.visitCount,
      lastVisitedAt: h.lastVisitedAt,
    );
  }
  final List<_Candidate> sorted = byUrl.values.toList()..sort();
  return List<OtobanSuggestion>.unmodifiable(<OtobanSuggestion>[
    for (final _Candidate c in sorted.take(limit))
      OtobanSuggestion.page(kind: c.kind, title: c.title, url: c.url),
  ]);
}

class _Candidate implements Comparable<_Candidate> {
  _Candidate({
    required this.kind,
    required this.title,
    required this.url,
    required this.matchRank,
    required this.visitCount,
    required this.lastVisitedAt,
  });

  final OtobanSuggestionKind kind;
  final String title;
  final Uri url;
  final int matchRank;
  final int visitCount;
  final DateTime? lastVisitedAt;

  @override
  int compareTo(_Candidate other) {
    final int byKind =
        (kind == OtobanSuggestionKind.bookmark ? 0 : 1) -
        (other.kind == OtobanSuggestionKind.bookmark ? 0 : 1);
    if (byKind != 0) return byKind;
    final int byMatch = matchRank - other.matchRank;
    if (byMatch != 0) return byMatch;
    final int byVisits = other.visitCount - visitCount;
    if (byVisits != 0) return byVisits;
    final int a = lastVisitedAt?.millisecondsSinceEpoch ?? 0;
    final int b = other.lastVisitedAt?.millisecondsSinceEpoch ?? 0;
    if (a != b) return b.compareTo(a);
    return title.compareTo(other.title);
  }
}

List<String> parseOpenSearchSuggestions(String body) {
  final Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return const <String>[];
  }
  if (decoded is! List || decoded.length < 2 || decoded[1] is! List) {
    return const <String>[];
  }
  return List<String>.unmodifiable(<String>[
    for (final Object? item in decoded[1] as List<Object?>)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ]);
}

List<OtobanSuggestion> mergeOtobanSuggestions({
  required String input,
  required List<OtobanSuggestion> local,
  required List<String> remote,
  int remoteLimit = 6,
}) {
  final String typed = input.trim();
  final Set<String> seen = <String>{typed};
  final List<OtobanSuggestion> searches = <OtobanSuggestion>[];
  for (final String q in remote) {
    if (searches.length >= remoteLimit) break;
    if (seen.add(q)) searches.add(OtobanSuggestion.search(q));
  }
  return List<OtobanSuggestion>.unmodifiable(<OtobanSuggestion>[
    ...local,
    ...searches,
  ]);
}

typedef OtobanSuggestFetcher = Future<List<String>> Function(Uri url);

/// Address bar suggestion controller decoupled from Fushi's AppHttp client.
class OtobanSuggestionsController {
  OtobanSuggestionsController({
    required OtobanBrowserStore store,
    required OtobanSearchProvider Function() provider,
    bool Function()? onlineEnabled,
    OtobanSuggestFetcher? fetcher,
    HttpClient Function()? httpClientFactory,
    this.debounce = const Duration(milliseconds: 250),
    this.localLimit = 6,
    this.remoteLimit = 6,
  }) : _store = store,
       _provider = provider,
       _onlineEnabled = onlineEnabled ?? _always,
       _fetcher = fetcher,
       _httpClientFactory = httpClientFactory;

  static bool _always() => true;

  final OtobanBrowserStore _store;
  final OtobanSearchProvider Function() _provider;
  final bool Function() _onlineEnabled;
  final OtobanSuggestFetcher? _fetcher;
  final HttpClient Function()? _httpClientFactory;
  final Duration debounce;
  final int localLimit;
  final int remoteLimit;

  final StreamController<List<OtobanSuggestion>> _controller =
      StreamController<List<OtobanSuggestion>>.broadcast();
  Timer? _debounceTimer;
  HttpClient? _http;
  HttpClientRequest? _inflight;
  int _generation = 0;
  bool _disposed = false;
  List<OtobanSuggestion> _current = const <OtobanSuggestion>[];

  Stream<List<OtobanSuggestion>> get suggestions => _controller.stream;
  List<OtobanSuggestion> get current => _current;

  void _emit(int generation, List<OtobanSuggestion> value) {
    if (_disposed || generation != _generation) return;
    _current = value;
    _controller.add(value);
  }

  Future<void> update(String input) async {
    final int generation = ++_generation;
    _debounceTimer?.cancel();
    _abortInflight();
    final String text = input.trim();
    if (text.isEmpty) {
      _emit(generation, const <OtobanSuggestion>[]);
      return;
    }
    final List<OtobanSuggestion> local = await _local(text);
    _emit(generation, local);
    if (generation != _generation || !_onlineEnabled()) return;
    final Uri? url = _provider().suggestUrl(text);
    if (url == null) return;
    _debounceTimer = Timer(debounce, () async {
      if (generation != _generation) return;
      List<String> remote;
      try {
        remote = await (_fetcher ?? _fetchOpenSearch)(url);
      } on Object {
        return;
      }
      _emit(
        generation,
        mergeOtobanSuggestions(
          input: text,
          local: local,
          remote: remote,
          remoteLimit: remoteLimit,
        ),
      );
    });
  }

  Future<List<OtobanSuggestion>> _local(String text) async {
    try {
      final List<OtobanBookmark> bookmarks = await _store.allBookmarks();
      final List<OtobanHistoryEntry> history = await _store.history(
        query: text,
        limit: 100,
      );
      return rankOtobanLocalSuggestions(
        input: text,
        bookmarks: bookmarks,
        history: history,
        limit: localLimit,
      );
    } on Object {
      return const <OtobanSuggestion>[];
    }
  }

  Future<List<String>> _fetchOpenSearch(Uri url) async {
    final HttpClient http =
        _http ??=
            (_httpClientFactory?.call() ??
              (HttpClient()..connectionTimeout = const Duration(seconds: 5)));
    final HttpClientRequest request = await http.getUrl(url);
    _inflight = request;
    try {
      final HttpClientResponse response = await request.close().timeout(
        const Duration(seconds: 5),
      );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return const <String>[];
      }
      final String body = await response
          .transform(const Utf8Decoder(allowMalformed: true))
          .join()
          .timeout(const Duration(seconds: 5));
      return parseOpenSearchSuggestions(body);
    } finally {
      if (identical(_inflight, request)) _inflight = null;
    }
  }

  void _abortInflight() {
    final HttpClientRequest? request = _inflight;
    _inflight = null;
    request?.abort();
  }

  void dispose() {
    _disposed = true;
    _generation++;
    _debounceTimer?.cancel();
    _abortInflight();
    _http?.close(force: true);
    _http = null;
    unawaited(_controller.close());
  }
}
