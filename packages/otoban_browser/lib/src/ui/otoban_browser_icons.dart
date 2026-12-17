// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Semantic icon slots rendered by [OtobanBrowser] so hosts (such as Venire)
/// can supply their own vector glyph system without coupling `otoban_browser`
/// to any host design package.
enum OtobanBrowserIcon {
  back,
  forward,
  refresh,
  close,
  more,
  add,
  lock,
  info,
  incognito,
  globe,
  search,
  sidebar,
  topTabs,
  closeOtherTabs,
  reopenTab,
  tab,
  openNewTab,
  scanMedia,
  readerMode,
  bookmark,
  bookmarkOutline,
  bookmarks,
  history,
  findInPage,
  chevronUp,
  chevronDown,
  textIncrease,
  textDecrease,
  copy,
  link,
  openExternal,
  delete,
  warning,
  wifiOff,
  dns,
  linkOff,
  hourglass,
  sslError,
  brokenImage,
  redirect,
  error,
  video,
  image,
  check,
  sendToReader,
  block,
  send,
}

typedef OtobanBrowserIconBuilder =
    Widget Function(
      BuildContext context,
      OtobanBrowserIcon icon, {
      double? size,
      Color? color,
      bool filled,
    });

/// Inherited icon resolver for all widgets inside [OtobanBrowser].
class OtobanBrowserIconTheme extends InheritedWidget {
  const OtobanBrowserIconTheme({
    super.key,
    required this.iconBuilder,
    required super.child,
  });

  final OtobanBrowserIconBuilder? iconBuilder;

  static OtobanBrowserIconBuilder? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<OtobanBrowserIconTheme>()
      ?.iconBuilder;

  static Widget buildIcon(
    BuildContext context,
    OtobanBrowserIcon icon, {
    double? size,
    Color? color,
    bool filled = false,
  }) {
    final OtobanBrowserIconBuilder? builder = maybeOf(context);
    if (builder != null) {
      return builder(context, icon, size: size, color: color, filled: filled);
    }
    return Icon(defaultMaterialIcon(icon), size: size, color: color);
  }

  static IconData defaultMaterialIcon(OtobanBrowserIcon icon) => switch (icon) {
    OtobanBrowserIcon.back => Icons.arrow_back,
    OtobanBrowserIcon.forward => Icons.arrow_forward,
    OtobanBrowserIcon.refresh => Icons.refresh,
    OtobanBrowserIcon.close => Icons.close,
    OtobanBrowserIcon.more => Icons.more_vert,
    OtobanBrowserIcon.add => Icons.add,
    OtobanBrowserIcon.lock => Icons.lock_outline,
    OtobanBrowserIcon.info => Icons.info_outline,
    OtobanBrowserIcon.incognito => Icons.privacy_tip_outlined,
    OtobanBrowserIcon.globe => Icons.public,
    OtobanBrowserIcon.search => Icons.search,
    OtobanBrowserIcon.sidebar => Icons.view_sidebar_outlined,
    OtobanBrowserIcon.topTabs => Icons.tab,
    OtobanBrowserIcon.closeOtherTabs => Icons.tab_unselected,
    OtobanBrowserIcon.reopenTab => Icons.restore,
    OtobanBrowserIcon.tab => Icons.tab,
    OtobanBrowserIcon.openNewTab => Icons.open_in_new,
    OtobanBrowserIcon.scanMedia => Icons.perm_media_outlined,
    OtobanBrowserIcon.readerMode => Icons.chrome_reader_mode_outlined,
    OtobanBrowserIcon.bookmark => Icons.bookmark,
    OtobanBrowserIcon.bookmarkOutline => Icons.bookmark_border,
    OtobanBrowserIcon.bookmarks => Icons.bookmarks_outlined,
    OtobanBrowserIcon.history => Icons.history,
    OtobanBrowserIcon.findInPage => Icons.find_in_page_outlined,
    OtobanBrowserIcon.chevronUp => Icons.keyboard_arrow_up,
    OtobanBrowserIcon.chevronDown => Icons.keyboard_arrow_down,
    OtobanBrowserIcon.textIncrease => Icons.text_increase,
    OtobanBrowserIcon.textDecrease => Icons.text_decrease,
    OtobanBrowserIcon.copy => Icons.copy,
    OtobanBrowserIcon.link => Icons.link,
    OtobanBrowserIcon.openExternal => Icons.open_in_browser,
    OtobanBrowserIcon.delete => Icons.delete_outline,
    OtobanBrowserIcon.warning => Icons.warning_amber_outlined,
    OtobanBrowserIcon.wifiOff => Icons.wifi_off,
    OtobanBrowserIcon.dns => Icons.dns_outlined,
    OtobanBrowserIcon.linkOff => Icons.link_off,
    OtobanBrowserIcon.hourglass => Icons.hourglass_empty,
    OtobanBrowserIcon.sslError => Icons.gpp_bad_outlined,
    OtobanBrowserIcon.brokenImage => Icons.broken_image_outlined,
    OtobanBrowserIcon.redirect => Icons.alt_route,
    OtobanBrowserIcon.error => Icons.error_outline,
    OtobanBrowserIcon.video => Icons.videocam_outlined,
    OtobanBrowserIcon.image => Icons.image_outlined,
    OtobanBrowserIcon.check => Icons.check,
    OtobanBrowserIcon.sendToReader => Icons.library_add_outlined,
    OtobanBrowserIcon.block => Icons.block_outlined,
    OtobanBrowserIcon.send => Icons.send_outlined,
  };

  @override
  bool updateShouldNotify(OtobanBrowserIconTheme oldWidget) =>
      oldWidget.iconBuilder != iconBuilder;
}
