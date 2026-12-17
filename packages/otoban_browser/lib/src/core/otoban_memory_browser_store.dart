import 'package:flutter/foundation.dart';

import 'otoban_browser_store.dart';

String normalizeOtobanSearchText(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Pure in-memory implementation of [OtobanBrowserStore], adapted from Fushi's
/// MemoryWebBrowserStore.
class MemoryOtobanBrowserStore extends ChangeNotifier
    implements OtobanBrowserStore {
  MemoryOtobanBrowserStore({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const int closedTabsLimit = 25;

  final DateTime Function() _clock;
  final List<OtobanHistoryEntry> _history = <OtobanHistoryEntry>[];
  final Map<int, OtobanBookmark> _bookmarks = <int, OtobanBookmark>{};
  final List<OtobanClosedTab> _closedTabs = <OtobanClosedTab>[];
  final Map<int, OtobanDownload> _downloads = <int, OtobanDownload>{};
  OtobanSession? _session;

  int _nextHistoryId = 1;
  int _nextBookmarkId = 1;
  int _nextDownloadId = 1;

  @override
  Future<void> recordVisit({required Uri url, required String title}) async {
    final DateTime now = _clock();
    final int index = _history.indexWhere(
      (OtobanHistoryEntry e) => e.url.toString() == url.toString(),
    );
    if (index >= 0) {
      final OtobanHistoryEntry old = _history[index];
      _history[index] = OtobanHistoryEntry(
        id: old.id,
        url: url,
        title: title.trim().isEmpty ? old.title : title,
        lastVisitedAt: now,
        visitCount: old.visitCount + 1,
      );
    } else {
      _history.add(
        OtobanHistoryEntry(
          id: _nextHistoryId++,
          url: url,
          title: title,
          lastVisitedAt: now,
          visitCount: 1,
        ),
      );
    }
    notifyListeners();
  }

  @visibleForTesting
  void seedHistory({
    required Uri url,
    required String title,
    required DateTime lastVisitedAt,
    int visitCount = 1,
  }) {
    _history.removeWhere(
      (OtobanHistoryEntry e) => e.url.toString() == url.toString(),
    );
    _history.add(
      OtobanHistoryEntry(
        id: _nextHistoryId++,
        url: url,
        title: title,
        lastVisitedAt: lastVisitedAt,
        visitCount: visitCount,
      ),
    );
    notifyListeners();
  }

  @override
  Future<List<OtobanHistoryEntry>> history({
    String query = '',
    int limit = 200,
    int offset = 0,
  }) async {
    final List<OtobanHistoryEntry> sorted = <OtobanHistoryEntry>[..._history]
      ..sort((OtobanHistoryEntry a, OtobanHistoryEntry b) {
        final int byTime = b.lastVisitedAt.compareTo(a.lastVisitedAt);
        return byTime != 0 ? byTime : b.id.compareTo(a.id);
      });
    final String needle = normalizeOtobanSearchText(query);
    final Iterable<OtobanHistoryEntry> filtered = needle.isEmpty
        ? sorted
        : sorted.where((OtobanHistoryEntry e) {
            final String title = normalizeOtobanSearchText(e.title);
            final String url = normalizeOtobanSearchText(e.url.toString());
            return title.contains(needle) || url.contains(needle);
          });
    return filtered.skip(offset).take(limit).toList(growable: false);
  }

  @override
  Future<void> deleteHistory(Iterable<int> ids) async {
    final Set<int> drop = ids.toSet();
    _history.removeWhere((OtobanHistoryEntry e) => drop.contains(e.id));
    notifyListeners();
  }

  @override
  Future<void> clearHistory({DateTime? since}) async {
    if (since == null) {
      _history.clear();
    } else {
      _history.removeWhere(
        (OtobanHistoryEntry e) => !e.lastVisitedAt.isBefore(since),
      );
    }
    notifyListeners();
  }

  List<OtobanBookmark> _children(int? parentId) =>
      _bookmarks.values
          .where((OtobanBookmark b) => b.parentId == parentId)
          .toList()
        ..sort((OtobanBookmark a, OtobanBookmark b) {
          final int byPos = a.position.compareTo(b.position);
          return byPos != 0 ? byPos : a.id.compareTo(b.id);
        });

  int _nextPosition(int? parentId) {
    final List<OtobanBookmark> siblings = _children(parentId);
    return siblings.isEmpty ? 0 : siblings.last.position + 1;
  }

  @override
  Future<List<OtobanBookmark>> bookmarks({int? parentId}) async =>
      List<OtobanBookmark>.unmodifiable(_children(parentId));

  @override
  Future<List<OtobanBookmark>> allBookmarks() async =>
      List<OtobanBookmark>.unmodifiable(
        _bookmarks.values.where((OtobanBookmark b) => !b.isFolder).toList()
          ..sort((OtobanBookmark a, OtobanBookmark b) => a.id.compareTo(b.id)),
      );

  @override
  Future<OtobanBookmark?> bookmarkForUrl(Uri url) async {
    final String key = url.toString();
    for (final OtobanBookmark b in _bookmarks.values) {
      if (b.url?.toString() == key) return b;
    }
    return null;
  }

  @override
  Future<int> addBookmark({
    required String title,
    required Uri url,
    int? parentId,
  }) async {
    final int id = _nextBookmarkId++;
    _bookmarks[id] = OtobanBookmark(
      id: id,
      title: title,
      url: url,
      parentId: parentId,
      position: _nextPosition(parentId),
      createdAt: _clock(),
    );
    notifyListeners();
    return id;
  }

  @override
  Future<int> addFolder({required String title, int? parentId}) async {
    final int id = _nextBookmarkId++;
    _bookmarks[id] = OtobanBookmark(
      id: id,
      title: title,
      url: null,
      parentId: parentId,
      position: _nextPosition(parentId),
      createdAt: _clock(),
    );
    notifyListeners();
    return id;
  }

  @override
  Future<void> updateBookmark(
    int id, {
    String? title,
    Uri? url,
    int? parentId,
    int? position,
    bool moveToRoot = false,
  }) async {
    final OtobanBookmark? old = _bookmarks[id];
    if (old == null) return;
    final int? newParent = moveToRoot ? null : (parentId ?? old.parentId);
    if (newParent != null && _isSelfOrDescendant(newParent, id)) return;
    final bool parentChanged = newParent != old.parentId;
    _bookmarks[id] = OtobanBookmark(
      id: id,
      title: title ?? old.title,
      url: old.isFolder ? null : (url ?? old.url),
      parentId: newParent,
      position:
          position ?? (parentChanged ? _nextPosition(newParent) : old.position),
      createdAt: old.createdAt,
    );
    if (position != null) _renumber(newParent, pinned: id, at: position);
    notifyListeners();
  }

  bool _isSelfOrDescendant(int candidate, int id) {
    int? cursor = candidate;
    while (cursor != null) {
      if (cursor == id) return true;
      cursor = _bookmarks[cursor]?.parentId;
    }
    return false;
  }

  void _renumber(int? parentId, {required int pinned, required int at}) {
    final List<OtobanBookmark> others = _children(
      parentId,
    ).where((OtobanBookmark b) => b.id != pinned).toList();
    final OtobanBookmark? self = _bookmarks[pinned];
    if (self == null) return;
    others.insert(at.clamp(0, others.length), self);
    for (int i = 0; i < others.length; i++) {
      final OtobanBookmark b = others[i];
      _bookmarks[b.id] = OtobanBookmark(
        id: b.id,
        title: b.title,
        url: b.url,
        parentId: b.parentId,
        position: i,
        createdAt: b.createdAt,
      );
    }
  }

  @override
  Future<void> deleteBookmark(int id) async {
    final List<int> stack = <int>[id];
    while (stack.isNotEmpty) {
      final int current = stack.removeLast();
      if (_bookmarks.remove(current) == null) continue;
      stack.addAll(
        _bookmarks.values
            .where((OtobanBookmark b) => b.parentId == current)
            .map((OtobanBookmark b) => b.id),
      );
    }
    notifyListeners();
  }

  @override
  Future<void> saveSession(OtobanSession session) async {
    _session = OtobanSession(
      tabs: List<OtobanSessionTab>.unmodifiable(session.tabs),
      activeTabId: session.activeTabId,
    );
    notifyListeners();
  }

  @override
  Future<OtobanSession?> loadSession() async => _session;

  @override
  Future<void> pushClosedTab(OtobanClosedTab tab) async {
    _closedTabs.insert(0, tab);
    if (_closedTabs.length > closedTabsLimit) {
      _closedTabs.removeRange(closedTabsLimit, _closedTabs.length);
    }
    notifyListeners();
  }

  @override
  Future<OtobanClosedTab?> popClosedTab() async {
    if (_closedTabs.isEmpty) return null;
    final OtobanClosedTab tab = _closedTabs.removeAt(0);
    notifyListeners();
    return tab;
  }

  @override
  Future<List<OtobanClosedTab>> closedTabs() async =>
      List<OtobanClosedTab>.unmodifiable(_closedTabs);

  @override
  Future<int> addDownload(OtobanDownload download) async {
    final int id = _nextDownloadId++;
    _downloads[id] = OtobanDownload(
      id: id,
      url: download.url,
      fileName: download.fileName,
      startedAt: download.startedAt,
      mimeType: download.mimeType,
      totalBytes: download.totalBytes,
      receivedBytes: download.receivedBytes,
      state: download.state,
      savedPath: download.savedPath,
    );
    notifyListeners();
    return id;
  }

  @override
  Future<void> updateDownload(
    int id, {
    int? receivedBytes,
    int? totalBytes,
    OtobanDownloadState? state,
    String? savedPath,
  }) async {
    final OtobanDownload? old = _downloads[id];
    if (old == null) return;
    _downloads[id] = OtobanDownload(
      id: id,
      url: old.url,
      fileName: old.fileName,
      startedAt: old.startedAt,
      mimeType: old.mimeType,
      totalBytes: totalBytes ?? old.totalBytes,
      receivedBytes: receivedBytes ?? old.receivedBytes,
      state: state ?? old.state,
      savedPath: savedPath ?? old.savedPath,
    );
    notifyListeners();
  }

  @override
  Future<List<OtobanDownload>> downloads() async =>
      List<OtobanDownload>.unmodifiable(
        _downloads.values.toList()
          ..sort((OtobanDownload a, OtobanDownload b) {
            final int byTime = b.startedAt.compareTo(a.startedAt);
            return byTime != 0 ? byTime : b.id.compareTo(a.id);
          }),
      );

  @override
  Future<void> deleteDownload(int id) async {
    _downloads.remove(id);
    notifyListeners();
  }
}
