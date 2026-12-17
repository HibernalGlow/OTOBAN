import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/otoban_browser_store.dart';
import '../core/otoban_browser_strings.dart';
import 'otoban_browser_icons.dart';

/// Displays stored bookmarks and navigates to the selected URL.
Future<void> showOtobanBookmarksDialog(
  BuildContext context, {
  required OtobanBrowserStore store,
  required OtobanBrowserStrings strings,
  required ValueChanged<Uri> onOpenUrl,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => _OtobanBookmarksDialog(
      store: store,
      strings: strings,
      onOpenUrl: (Uri uri) {
        Navigator.of(ctx).pop();
        onOpenUrl(uri);
      },
    ),
  );
}

class _OtobanBookmarksDialog extends StatefulWidget {
  const _OtobanBookmarksDialog({
    required this.store,
    required this.strings,
    required this.onOpenUrl,
  });

  final OtobanBrowserStore store;
  final OtobanBrowserStrings strings;
  final ValueChanged<Uri> onOpenUrl;

  @override
  State<_OtobanBookmarksDialog> createState() => _OtobanBookmarksDialogState();
}

class _OtobanBookmarksDialogState extends State<_OtobanBookmarksDialog> {
  List<OtobanBookmark> _items = const <OtobanBookmark>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Future<void> _reload() async {
    final List<OtobanBookmark> loaded = await widget.store.allBookmarks();
    if (!mounted) return;
    setState(() {
      _items = loaded.where((OtobanBookmark b) => b.url != null).toList();
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.strings.bookmarksTitle),
      content: SizedBox(
        width: 420,
        height: 360,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
            ? Center(child: Text(widget.strings.bookmarksEmpty))
            : ListView.builder(
                itemCount: _items.length,
                itemBuilder: (BuildContext ctx, int index) {
                  final OtobanBookmark b = _items[index];
                  return ListTile(
                    leading: OtobanBrowserIconTheme.buildIcon(
                      ctx,
                      OtobanBrowserIcon.bookmarkOutline,
                    ),
                    title: Text(
                      b.title.isEmpty ? b.url.toString() : b.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      b.url.toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      icon: OtobanBrowserIconTheme.buildIcon(
                        ctx,
                        OtobanBrowserIcon.delete,
                        size: 18,
                      ),
                      onPressed: () async {
                        await widget.store.deleteBookmark(b.id);
                        await _reload();
                      },
                    ),
                    onTap: () => widget.onOpenUrl(b.url!),
                  );
                },
              ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.strings.close),
        ),
      ],
    );
  }
}

/// Displays browsing history entries with clear/delete actions.
Future<void> showOtobanHistoryDialog(
  BuildContext context, {
  required OtobanBrowserStore store,
  required OtobanBrowserStrings strings,
  required ValueChanged<Uri> onOpenUrl,
}) {
  return showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => _OtobanHistoryDialog(
      store: store,
      strings: strings,
      onOpenUrl: (Uri uri) {
        Navigator.of(ctx).pop();
        onOpenUrl(uri);
      },
    ),
  );
}

class _OtobanHistoryDialog extends StatefulWidget {
  const _OtobanHistoryDialog({
    required this.store,
    required this.strings,
    required this.onOpenUrl,
  });

  final OtobanBrowserStore store;
  final OtobanBrowserStrings strings;
  final ValueChanged<Uri> onOpenUrl;

  @override
  State<_OtobanHistoryDialog> createState() => _OtobanHistoryDialogState();
}

class _OtobanHistoryDialogState extends State<_OtobanHistoryDialog> {
  List<OtobanHistoryEntry> _entries = const <OtobanHistoryEntry>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
  }

  Future<void> _reload() async {
    final List<OtobanHistoryEntry> loaded = await widget.store.history();
    if (!mounted) return;
    setState(() {
      _entries = loaded;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.strings.historyTitle),
      content: SizedBox(
        width: 420,
        height: 360,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _entries.isEmpty
            ? Center(child: Text(widget.strings.historyEmpty))
            : ListView.builder(
                itemCount: _entries.length,
                itemBuilder: (BuildContext ctx, int index) {
                  final OtobanHistoryEntry h = _entries[index];
                  return ListTile(
                    leading: OtobanBrowserIconTheme.buildIcon(
                      ctx,
                      OtobanBrowserIcon.history,
                    ),
                    title: Text(
                      h.title.isEmpty ? h.url.host : h.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      h.url.toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      icon: OtobanBrowserIconTheme.buildIcon(
                        ctx,
                        OtobanBrowserIcon.delete,
                        size: 18,
                      ),
                      onPressed: () async {
                        await widget.store.deleteHistory(<int>[h.id]);
                        await _reload();
                      },
                    ),
                    onTap: () => widget.onOpenUrl(h.url),
                  );
                },
              ),
      ),
      actions: <Widget>[
        if (_entries.isNotEmpty)
          TextButton(
            onPressed: () async {
              await widget.store.clearHistory();
              await _reload();
            },
            child: Text(widget.strings.historyClear),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.strings.close),
        ),
      ],
    );
  }
}
