// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/otoban_browser_strings.dart';
import '../ui/otoban_browser_icons.dart';

/// Link / image hit-test normalization and menu decisions, adapted from Fushi's
/// `web_browser_context_menu.dart`.
@immutable
class OtobanHitTarget {
  const OtobanHitTarget({this.link, this.linkText = '', this.image});

  final Uri? link;
  final String linkText;
  final Uri? image;

  bool get isEmpty => link == null && image == null;

  @override
  bool operator ==(Object other) =>
      other is OtobanHitTarget &&
      other.link == link &&
      other.linkText == linkText &&
      other.image == image;

  @override
  int get hashCode => Object.hash(link, linkText, image);
}

Uri? _openableLink(String? raw, {Uri? base}) {
  if (raw == null || raw.trim().isEmpty) return null;
  Uri? uri = Uri.tryParse(raw.trim());
  if (uri == null) return null;
  if (!uri.hasScheme && base != null) uri = base.resolveUri(uri);
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  return uri.host.isEmpty ? null : uri;
}

Uri? _imageSource(String? raw, {Uri? base}) {
  if (raw == null || raw.trim().isEmpty) return null;
  final String s = raw.trim();
  if (s.startsWith('data:image/')) return Uri.tryParse(s);
  return _openableLink(s, base: base);
}

OtobanHitTarget otobanHitTargetFromHitTest(
  InAppWebViewHitTestResult result, {
  Uri? focusHref,
  String focusTitle = '',
}) {
  final InAppWebViewHitTestResultType? type = result.type;
  final String? extra = result.extra;
  if (type == InAppWebViewHitTestResultType.SRC_ANCHOR_TYPE) {
    return OtobanHitTarget(
      link: _openableLink(extra) ?? focusHref,
      linkText: focusTitle,
    );
  }
  if (type == InAppWebViewHitTestResultType.SRC_IMAGE_ANCHOR_TYPE) {
    return OtobanHitTarget(
      link: focusHref,
      linkText: focusTitle,
      image: _imageSource(extra),
    );
  }
  if (type == InAppWebViewHitTestResultType.IMAGE_TYPE) {
    return OtobanHitTarget(image: _imageSource(extra));
  }
  return const OtobanHitTarget();
}

OtobanHitTarget otobanHitTargetFromJs(Object? payload, {Uri? base}) {
  if (payload is! Map) return const OtobanHitTarget();
  final Object? link = payload['link'];
  final Object? text = payload['linkText'];
  final Object? image = payload['image'];
  return OtobanHitTarget(
    link: link is String ? _openableLink(link, base: base) : null,
    linkText: text is String ? text : '',
    image: image is String ? _imageSource(image, base: base) : null,
  );
}

enum OtobanContextMenuItem {
  openNewTab,
  openBackgroundTab,
  openIncognitoTab,
  copyLink,
  openImageNewTab,
  copyImageUrl,
  sendImageToReader,
}

List<OtobanContextMenuItem> otobanContextMenuItems(
  OtobanHitTarget target, {
  required bool incognitoAvailable,
  bool sendToReaderAvailable = true,
}) {
  final Uri? image = target.image;
  final bool webImage =
      image != null && (image.scheme == 'http' || image.scheme == 'https');
  return <OtobanContextMenuItem>[
    if (target.link != null) ...<OtobanContextMenuItem>[
      OtobanContextMenuItem.openNewTab,
      OtobanContextMenuItem.openBackgroundTab,
      if (incognitoAvailable) OtobanContextMenuItem.openIncognitoTab,
      OtobanContextMenuItem.copyLink,
    ],
    if (webImage) ...<OtobanContextMenuItem>[
      OtobanContextMenuItem.openImageNewTab,
      OtobanContextMenuItem.copyImageUrl,
      if (sendToReaderAvailable) OtobanContextMenuItem.sendImageToReader,
    ],
  ];
}

Future<OtobanContextMenuItem?> showOtobanContextMenuSheet(
  BuildContext context, {
  required OtobanHitTarget target,
  required List<OtobanContextMenuItem> items,
  required OtobanBrowserStrings strings,
}) {
  return showModalBottomSheet<OtobanContextMenuItem>(
    context: context,
    builder: (BuildContext ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (target.link != null || target.image != null)
            ListTile(
              dense: true,
              title: Text(
                (target.link ?? target.image).toString(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          const Divider(height: 1),
          for (final OtobanContextMenuItem item in items)
            ListTile(
              leading: OtobanBrowserIconTheme.buildIcon(
                ctx,
                _contextMenuIcon(item),
              ),
              title: Text(_contextMenuLabel(item, strings)),
              onTap: () => Navigator.of(ctx).pop(item),
            ),
        ],
      ),
    ),
  );
}

OtobanBrowserIcon _contextMenuIcon(OtobanContextMenuItem item) => switch (item) {
  OtobanContextMenuItem.openNewTab => OtobanBrowserIcon.openNewTab,
  OtobanContextMenuItem.openBackgroundTab => OtobanBrowserIcon.tab,
  OtobanContextMenuItem.openIncognitoTab => OtobanBrowserIcon.incognito,
  OtobanContextMenuItem.copyLink => OtobanBrowserIcon.link,
  OtobanContextMenuItem.openImageNewTab => OtobanBrowserIcon.image,
  OtobanContextMenuItem.copyImageUrl => OtobanBrowserIcon.copy,
  OtobanContextMenuItem.sendImageToReader => OtobanBrowserIcon.sendToReader,
};

String _contextMenuLabel(
  OtobanContextMenuItem item,
  OtobanBrowserStrings strings,
) => switch (item) {
  OtobanContextMenuItem.openNewTab => strings.openNewTab,
  OtobanContextMenuItem.openBackgroundTab => strings.openBackgroundTab,
  OtobanContextMenuItem.openIncognitoTab => strings.openIncognitoTab,
  OtobanContextMenuItem.copyLink => strings.copyLink,
  OtobanContextMenuItem.openImageNewTab => strings.openImageNewTab,
  OtobanContextMenuItem.copyImageUrl => strings.copyImageUrl,
  OtobanContextMenuItem.sendImageToReader => strings.sendImageToReader,
};
