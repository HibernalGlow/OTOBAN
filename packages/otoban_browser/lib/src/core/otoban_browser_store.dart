import 'package:flutter/foundation.dart';

/// Host-neutral browser persistence contract (history, bookmarks, session,
/// recently closed tabs, and downloads), adapted from Fushi's WebBrowserStore.
abstract interface class OtobanBrowserStore implements Listenable {
  Future<void> recordVisit({required Uri url, required String title});

  Future<List<OtobanHistoryEntry>> history({
    String query = '',
    int limit = 200,
    int offset = 0,
  });

  Future<void> deleteHistory(Iterable<int> ids);
  Future<void> clearHistory({DateTime? since});

  Future<List<OtobanBookmark>> bookmarks({int? parentId});
  Future<List<OtobanBookmark>> allBookmarks();
  Future<OtobanBookmark?> bookmarkForUrl(Uri url);
  Future<int> addBookmark({
    required String title,
    required Uri url,
    int? parentId,
  });
  Future<int> addFolder({required String title, int? parentId});
  Future<void> updateBookmark(
    int id, {
    String? title,
    Uri? url,
    int? parentId,
    int? position,
    bool moveToRoot = false,
  });
  Future<void> deleteBookmark(int id);

  Future<void> saveSession(OtobanSession session);
  Future<OtobanSession?> loadSession();
  Future<void> pushClosedTab(OtobanClosedTab tab);
  Future<OtobanClosedTab?> popClosedTab();
  Future<List<OtobanClosedTab>> closedTabs();

  Future<int> addDownload(OtobanDownload download);
  Future<void> updateDownload(
    int id, {
    int? receivedBytes,
    int? totalBytes,
    OtobanDownloadState? state,
    String? savedPath,
  });
  Future<List<OtobanDownload>> downloads();
  Future<void> deleteDownload(int id);
}

@immutable
class OtobanHistoryEntry {
  const OtobanHistoryEntry({
    required this.id,
    required this.url,
    required this.title,
    required this.lastVisitedAt,
    required this.visitCount,
  });

  final int id;
  final Uri url;
  final String title;
  final DateTime lastVisitedAt;
  final int visitCount;
}

@immutable
class OtobanBookmark {
  const OtobanBookmark({
    required this.id,
    required this.title,
    required this.url,
    required this.parentId,
    required this.position,
    required this.createdAt,
  });

  final int id;
  final String title;
  final Uri? url;
  final int? parentId;
  final int position;
  final DateTime createdAt;

  bool get isFolder => url == null;
}

@immutable
class OtobanSessionTab {
  const OtobanSessionTab({
    required this.id,
    required this.url,
    required this.title,
  });

  final String id;
  final Uri url;
  final String title;
}

@immutable
class OtobanSession {
  const OtobanSession({required this.tabs, required this.activeTabId});

  final List<OtobanSessionTab> tabs;
  final String? activeTabId;
}

@immutable
class OtobanClosedTab {
  const OtobanClosedTab({
    required this.url,
    required this.title,
    required this.closedAt,
    required this.index,
  });

  final Uri url;
  final String title;
  final DateTime closedAt;
  final int index;
}

enum OtobanDownloadState { running, completed, failed, cancelled }

@immutable
class OtobanDownload {
  const OtobanDownload({
    required this.id,
    required this.url,
    required this.fileName,
    required this.startedAt,
    this.mimeType,
    this.totalBytes,
    this.receivedBytes = 0,
    this.state = OtobanDownloadState.running,
    this.savedPath,
  });

  final int id;
  final Uri url;
  final String fileName;
  final DateTime startedAt;
  final String? mimeType;
  final int? totalBytes;
  final int receivedBytes;
  final OtobanDownloadState state;
  final String? savedPath;
}
