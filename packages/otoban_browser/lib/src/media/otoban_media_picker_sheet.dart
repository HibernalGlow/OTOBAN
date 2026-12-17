// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/otoban_browser_strings.dart';
import '../ui/otoban_browser_icons.dart';
import 'otoban_media_models.dart';

enum OtobanMediaFilter { all, images, videos }

/// Presents a modal multi-select media picker for scanned DOM images/videos and
/// returns the chosen [OtobanMediaCollection], or `null` if dismissed.
Future<OtobanMediaCollection?> showOtobanMediaPickerSheet(
  BuildContext context, {
  required OtobanMediaScanResult scanResult,
  required OtobanBrowserStrings strings,
  bool initialSelectAll = true,
  bool loadNetworkThumbnails = true,
}) {
  return showModalBottomSheet<OtobanMediaCollection>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (BuildContext ctx) => FractionallySizedBox(
      heightFactor: 0.85,
      child: OtobanMediaPickerSheet(
        scanResult: scanResult,
        strings: strings,
        initialSelectAll: initialSelectAll,
        loadNetworkThumbnails: loadNetworkThumbnails,
        onConfirm: (OtobanMediaCollection collection) =>
            Navigator.of(ctx).pop(collection),
        onCancel: () => Navigator.of(ctx).pop(),
      ),
    ),
  );
}

/// Multi-select DOM media picker allowing users to inspect deliverable images
/// and directly playable videos, filter by type, and send to Reader.
class OtobanMediaPickerSheet extends StatefulWidget {
  const OtobanMediaPickerSheet({
    super.key,
    required this.scanResult,
    required this.strings,
    required this.onConfirm,
    this.onCancel,
    this.initialSelectAll = true,
    this.loadNetworkThumbnails = true,
  });

  final OtobanMediaScanResult scanResult;
  final OtobanBrowserStrings strings;
  final ValueChanged<OtobanMediaCollection> onConfirm;
  final VoidCallback? onCancel;
  final bool initialSelectAll;
  final bool loadNetworkThumbnails;

  @override
  State<OtobanMediaPickerSheet> createState() => _OtobanMediaPickerSheetState();
}

class _OtobanMediaPickerSheetState extends State<OtobanMediaPickerSheet> {
  OtobanMediaFilter _filter = OtobanMediaFilter.all;
  late final Set<int> _selectedIndices;

  @override
  void initState() {
    super.initState();
    _selectedIndices = widget.initialSelectAll
        ? Set<int>.of(
            Iterable<int>.generate(widget.scanResult.items.length),
          )
        : <int>{};
  }

  List<int> _visibleIndices() {
    final List<OtobanMediaItem> items = widget.scanResult.items;
    final List<int> indices = <int>[];
    for (int i = 0; i < items.length; i++) {
      final OtobanMediaType type = items[i].type;
      final bool matches = switch (_filter) {
        OtobanMediaFilter.all => true,
        OtobanMediaFilter.images => type == OtobanMediaType.image,
        OtobanMediaFilter.videos => type == OtobanMediaType.video,
      };
      if (matches) indices.add(i);
    }
    return indices;
  }

  void _selectVisible() {
    setState(() {
      _selectedIndices.addAll(_visibleIndices());
    });
  }

  void _clearVisible() {
    setState(() {
      _selectedIndices.removeAll(_visibleIndices());
    });
  }

  void _toggleIndex(int index) {
    setState(() {
      if (!_selectedIndices.remove(index)) {
        _selectedIndices.add(index);
      }
    });
  }

  void _confirmSelection() {
    final List<OtobanMediaItem> chosen = <OtobanMediaItem>[];
    final List<OtobanMediaItem> all = widget.scanResult.items;
    for (int i = 0; i < all.length; i++) {
      if (_selectedIndices.contains(i)) {
        chosen.add(all[i]);
      }
    }
    if (chosen.isEmpty) return;
    widget.onConfirm(
      OtobanMediaCollection(
        pageUri: widget.scanResult.pageUri,
        pageTitle: widget.scanResult.pageTitle,
        referer: widget.scanResult.referer,
        headers: widget.scanResult.headers,
        items: chosen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final OtobanBrowserStrings s = widget.strings;
    final OtobanMediaScanResult res = widget.scanResult;
    final List<int> visible = _visibleIndices();
    final int imageCount = res.items
        .where((OtobanMediaItem i) => i.type == OtobanMediaType.image)
        .length;
    final int videoCount = res.items
        .where((OtobanMediaItem i) => i.type == OtobanMediaType.video)
        .length;

    final List<OtobanRejectedMedia> unsupported = res.rejectedUnsupportedMedia;

    return Material(
      color: scheme.surface,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        s.scanMediaTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        res.pageTitle.isNotEmpty
                            ? res.pageTitle
                            : res.pageUri.toString(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.onCancel != null)
                  IconButton(
                    tooltip: s.close,
                    onPressed: widget.onCancel,
                    icon: OtobanBrowserIconTheme.buildIcon(
                      context,
                      OtobanBrowserIcon.close,
                    ),
                  ),
              ],
            ),
          ),
          if (unsupported.isNotEmpty)
            Container(
              key: const ValueKey<String>('otoban_rejected_media_notice'),
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.errorContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: scheme.error.withValues(alpha: 0.3),
                ),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 132),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          OtobanBrowserIconTheme.buildIcon(
                            context,
                            OtobanBrowserIcon.block,
                            size: 18,
                            color: scheme.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.skippedUnsupportedWithCount(unsupported.length),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      for (final OtobanRejectedMedia r in unsupported)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• ${_rejectedLabel(r)}: '
                            '${s.rejectedMediaReasonLabel(r.reason.name)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                ChoiceChip(
                  label: Text('${s.scanMediaAllFilter} (${res.items.length})'),
                  selected: _filter == OtobanMediaFilter.all,
                  onSelected: (_) =>
                      setState(() => _filter = OtobanMediaFilter.all),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('${s.scanMediaImagesFilter} ($imageCount)'),
                  selected: _filter == OtobanMediaFilter.images,
                  onSelected: (_) =>
                      setState(() => _filter = OtobanMediaFilter.images),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('${s.scanMediaVideosFilter} ($videoCount)'),
                  selected: _filter == OtobanMediaFilter.videos,
                  onSelected: (_) =>
                      setState(() => _filter = OtobanMediaFilter.videos),
                ),
                const SizedBox(width: 12),
                TextButton(
                  onPressed: visible.isEmpty ? null : _selectVisible,
                  child: Text(s.scanMediaSelectAll),
                ),
                TextButton(
                  onPressed: visible.isEmpty ? null : _clearVisible,
                  child: Text(s.scanMediaClearSelection),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        s.scanMediaEmpty,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    itemCount: visible.length,
                    separatorBuilder: (BuildContext _, int _) =>
                        const Divider(height: 1, indent: 72),
                    itemBuilder: (BuildContext ctx, int pos) {
                      final int index = visible[pos];
                      final OtobanMediaItem item = res.items[index];
                      final bool selected = _selectedIndices.contains(index);
                      return CheckboxListTile(
                        value: selected,
                        onChanged: (_) => _toggleIndex(index),
                        controlAffinity: ListTileControlAffinity.trailing,
                        secondary: _MediaPreviewThumb(
                          item: item,
                          loadNetworkThumbnails: widget.loadNetworkThumbnails,
                        ),
                        title: Text(
                          _itemTitle(item),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          _itemSubtitle(item),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    },
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed:
                        _selectedIndices.isEmpty ? null : _confirmSelection,
                    icon: OtobanBrowserIconTheme.buildIcon(
                      context,
                      OtobanBrowserIcon.send,
                      size: 18,
                    ),
                    label: Text(
                      s.sendToReaderWithCount(_selectedIndices.length),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _rejectedLabel(OtobanRejectedMedia r) {
    if (r.label.trim().isNotEmpty) return r.label.trim();
    if (r.rawSource.trim().isNotEmpty) return r.rawSource.trim();
    return r.type.name.toUpperCase();
  }

  static String _itemTitle(OtobanMediaItem item) {
    final String? label = item.label?.trim();
    if (label != null && label.isNotEmpty) return label;
    final List<String> segments = item.uri.pathSegments
        .where((String s) => s.isNotEmpty)
        .toList();
    if (segments.isNotEmpty) return segments.last;
    return item.uri.toString();
  }

  static String _itemSubtitle(OtobanMediaItem item) {
    final List<String> parts = <String>[
      item.type == OtobanMediaType.video ? 'VIDEO' : 'IMAGE',
      if (item.width != null && item.height != null && item.width! > 0)
        '${item.width}x${item.height}',
      if (item.durationSeconds != null && item.durationSeconds! > 0)
        '${item.durationSeconds!.round()}s',
      if (item.mimeType != null && item.mimeType!.isNotEmpty) item.mimeType!,
      item.uri.host,
    ];
    return parts.join(' • ');
  }
}

class _MediaPreviewThumb extends StatelessWidget {
  const _MediaPreviewThumb({
    required this.item,
    required this.loadNetworkThumbnails,
  });

  final OtobanMediaItem item;
  final bool loadNetworkThumbnails;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Uri? thumbUri = item.type == OtobanMediaType.image
        ? item.uri
        : item.poster;
    final OtobanBrowserIcon fallbackIcon = item.type == OtobanMediaType.video
        ? OtobanBrowserIcon.video
        : OtobanBrowserIcon.image;

    Widget fallback() => OtobanBrowserIconTheme.buildIcon(
      context,
      fallbackIcon,
      color: scheme.onSurfaceVariant,
    );

    return Container(
      width: 48,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: loadNetworkThumbnails &&
              thumbUri != null &&
              (thumbUri.scheme == 'http' || thumbUri.scheme == 'https')
          ? Image.network(
              thumbUri.toString(),
              headers: item.headers.isEmpty ? null : item.headers,
              fit: BoxFit.cover,
              errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                  fallback(),
            )
          : fallback(),
    );
  }
}
