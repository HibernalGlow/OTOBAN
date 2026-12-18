// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HardwareKeyboard;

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
      heightFactor: 0.9,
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
  OtobanMediaRegion? _region;
  final Set<int> _selectedIndices = <int>{};
  int? _anchor;
  bool _downloadOnSend = false;
  bool _sent = false;
  final _hint = GlobalKey<TooltipState>();

  @override
  void initState() {
    super.initState();
    _resetSelection();
  }

  @override
  void didUpdateWidget(OtobanMediaPickerSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scanResult != widget.scanResult) _resetSelection();
  }

  void _resetSelection() {
    _selectedIndices.clear();
    if (widget.initialSelectAll) {
      _selectedIndices.addAll(
        Iterable<int>.generate(widget.scanResult.items.length),
      );
    }
    _anchor = null;
    _filter = OtobanMediaFilter.all;
    _region = null;
    _downloadOnSend = false;
    _sent = false;
  }

  bool _matchesType(OtobanMediaItem item) => switch (_filter) {
    OtobanMediaFilter.all => true,
    OtobanMediaFilter.images => item.type == OtobanMediaType.image,
    OtobanMediaFilter.videos => item.type == OtobanMediaType.video,
  };

  void _changeFilter(OtobanMediaFilter type, OtobanMediaRegion? region) {
    setState(() {
      _filter = type;
      _region = region;
      _anchor = null;
    });
  }

  void _applySelection(Iterable<int> indices, bool? value) {
    setState(() {
      _anchor = null;
      for (final index in indices) {
        if (value ?? !_selectedIndices.contains(index)) {
          _selectedIndices.add(index);
        } else {
          _selectedIndices.remove(index);
        }
      }
    });
  }

  void _toggle(List<int> visible, int position, {bool extend = false}) {
    final index = visible[position];
    final anchor = _anchor;
    if (extend && anchor != null) {
      final start = visible.indexOf(anchor);
      if (start >= 0) {
        final range = start <= position
            ? visible.getRange(start, position + 1)
            : visible.getRange(position, start + 1);
        _applySelection(range, _selectedIndices.contains(anchor));
        _anchor = anchor;
        return;
      }
    }
    _applySelection([index], null);
    _anchor = index;
  }

  String _regionName(OtobanMediaRegion region) => switch (region) {
    OtobanMediaRegion.article => widget.strings.scanMediaArticleFilter,
    OtobanMediaRegion.outside => widget.strings.scanMediaOutsideFilter,
    OtobanMediaRegion.unknown => widget.strings.scanMediaUnknownFilter,
  };

  void _confirmSelection() {
    final List<OtobanMediaItem> chosen = <OtobanMediaItem>[];
    final List<OtobanMediaItem> all = widget.scanResult.items;
    for (int i = 0; i < all.length; i++) {
      if (_selectedIndices.contains(i)) {
        chosen.add(all[i]);
      }
    }
    if (chosen.isEmpty || _sent) return;
    _sent = true;
    widget.onConfirm(
      OtobanMediaCollection(
        pageUri: widget.scanResult.pageUri,
        pageTitle: widget.scanResult.pageTitle,
        referer: widget.scanResult.referer,
        headers: widget.scanResult.headers,
        items: chosen,
        downloadOnSend: _downloadOnSend,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final OtobanBrowserStrings s = widget.strings;
    final OtobanMediaScanResult res = widget.scanResult;
    final visible = <int>[];
    final regions = <OtobanMediaRegion, int>{};
    final types = <OtobanMediaType, int>{};
    for (int i = 0; i < res.items.length; i++) {
      final item = res.items[i];
      if (_region == null || item.region == _region) {
        types[item.type] = (types[item.type] ?? 0) + 1;
      }
      if (!_matchesType(item)) continue;
      regions[item.region] = (regions[item.region] ?? 0) + 1;
      if (_region == null || item.region == _region) visible.add(i);
    }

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
                if (res.isNotEmpty)
                  Tooltip(
                    key: _hint,
                    message: s.scanMediaRangeHint,
                    child: IconButton(
                      onPressed: () =>
                          _hint.currentState?.ensureTooltipVisible(),
                      icon: OtobanBrowserIconTheme.buildIcon(
                        context,
                        OtobanBrowserIcon.info,
                      ),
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
          Expanded(
            child: CustomScrollView(
              key: ObjectKey(res),
              slivers: [
                if (res.isNotEmpty) ...[
                  SliverToBoxAdapter(child: _filters(types, regions)),
                  PinnedHeaderSliver(
                    child: Material(
                      color: scheme.surface,
                      child: _bulkActions(visible),
                    ),
                  ),
                ],
                if (unsupported.isNotEmpty)
                  SliverToBoxAdapter(child: _rejectionNotice(unsupported)),
                if (visible.isEmpty)
                  SliverToBoxAdapter(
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
                else
                  SliverList.separated(
                    itemCount: visible.length,
                    separatorBuilder: (BuildContext _, int _) =>
                        const Divider(height: 1, indent: 72),
                    itemBuilder: (BuildContext ctx, int pos) {
                      final index = visible[pos];
                      final item = res.items[index];
                      // CheckboxListTile owns taps, keyboard and selection
                      // semantics. It has no built-in long-press action.
                      return GestureDetector(
                        key: ValueKey('otoban_media_$index'),
                        onLongPress: () => _toggle(visible, pos, extend: true),
                        child: CheckboxListTile(
                          value: _selectedIndices.contains(index),
                          onChanged: (_) => _toggle(
                            visible,
                            pos,
                            extend: HardwareKeyboard.instance.isShiftPressed,
                          ),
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
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (res.isNotEmpty)
                    CheckboxListTile(
                      key: const ValueKey('otoban_download_on_send'),
                      value: _downloadOnSend,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: _selectedIndices.isEmpty
                          ? null
                          : (value) => setState(
                              () => _downloadOnSend = value ?? false,
                            ),
                      title: Text(s.downloadOnSend),
                    ),
                  FilledButton.icon(
                    onPressed: _selectedIndices.isEmpty
                        ? null
                        : _confirmSelection,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    icon: OtobanBrowserIconTheme.buildIcon(
                      context,
                      OtobanBrowserIcon.send,
                      size: 18,
                    ),
                    label: Text(
                      s.sendToReaderWithCount(_selectedIndices.length),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters(
    Map<OtobanMediaType, int> types,
    Map<OtobanMediaRegion, int> regions,
  ) {
    final s = widget.strings;
    final imageCount = types[OtobanMediaType.image] ?? 0;
    final videoCount = types[OtobanMediaType.video] ?? 0;
    final labels = <OtobanMediaFilter, String>{
      OtobanMediaFilter.all:
          '${s.scanMediaAllFilter} (${imageCount + videoCount})',
      OtobanMediaFilter.images: '${s.scanMediaImagesFilter} ($imageCount)',
      OtobanMediaFilter.videos: '${s.scanMediaVideosFilter} ($videoCount)',
    };
    Text label(String text, String key) =>
        Text(text, key: ValueKey(key), textAlign: TextAlign.center);
    final style = SegmentedButton.styleFrom(
      minimumSize: const Size(44, 44),
      padding: const EdgeInsets.symmetric(horizontal: 4),
    );
    final typeButtons = SegmentedButton<OtobanMediaFilter>(
      style: style,
      expandedInsets: EdgeInsets.zero,
      showSelectedIcon: false,
      segments: [
        for (final type in OtobanMediaFilter.values)
          ButtonSegment(
            value: type,
            enabled: switch (type) {
              OtobanMediaFilter.all => true,
              OtobanMediaFilter.images => imageCount > 0,
              OtobanMediaFilter.videos => videoCount > 0,
            },
            label: label(labels[type]!, 'otoban_type_${type.name}'),
          ),
      ],
      selected: {_filter},
      onSelectionChanged: (types) => _changeFilter(types.single, _region),
    );
    final regionButtons = SegmentedButton<OtobanMediaRegion>(
      style: style,
      expandedInsets: EdgeInsets.zero,
      showSelectedIcon: false,
      emptySelectionAllowed: true,
      segments: [
        for (final region in OtobanMediaRegion.values)
          ButtonSegment(
            value: region,
            enabled: regions.containsKey(region),
            label: label(
              '${_regionName(region)} (${regions[region] ?? 0})',
              'otoban_region_${region.name}',
            ),
          ),
      ],
      selected: {?_region},
      onSelectionChanged: (regions) =>
          _changeFilter(_filter, regions.firstOrNull),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 608) {
            return Row(
              spacing: 8,
              children: [
                Expanded(child: typeButtons),
                Expanded(child: regionButtons),
              ],
            );
          }
          return Column(children: [typeButtons, regionButtons]);
        },
      ),
    );
  }

  Widget _bulkActions(List<int> visible) {
    final s = widget.strings;
    Widget action(String label, bool? value) => Flexible(
      child: TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
        onPressed: visible.isEmpty
            ? null
            : () => _applySelection(visible, value),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
    final selected = visible.where(_selectedIndices.contains).length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('$selected / ${visible.length}'),
          action(s.scanMediaSelectAll, true),
          action(s.scanMediaClearSelection, false),
          action(s.scanMediaInvertSelection, null),
        ],
      ),
    );
  }

  Widget _rejectionNotice(List<OtobanRejectedMedia> unsupported) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = widget.strings;
    return Container(
      key: const ValueKey<String>('otoban_rejected_media_notice'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.error.withValues(alpha: 0.3)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 96),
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

  String _itemSubtitle(OtobanMediaItem item) {
    final List<String> parts = <String>[
      _regionName(item.region),
      item.type == OtobanMediaType.video
          ? widget.strings.scanMediaVideosFilter
          : widget.strings.scanMediaImagesFilter,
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
      child:
          loadNetworkThumbnails &&
              thumbUri != null &&
              (thumbUri.scheme == 'http' || thumbUri.scheme == 'https')
          ? Image.network(
              thumbUri.toString(),
              // A video poster has a separate URI. Keep credentials out of
              // Flutter's shared NetworkImage cache even for image previews.
              headers: item.type == OtobanMediaType.image
                  ? {
                      for (final entry in item.headers.entries)
                        if (entry.key == 'User-Agent' || entry.key == 'Referer')
                          entry.key: entry.value,
                    }
                  : null,
              fit: BoxFit.cover,
              errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                  fallback(),
            )
          : fallback(),
    );
  }
}
