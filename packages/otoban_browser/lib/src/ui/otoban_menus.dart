// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/otoban_browser_feature.dart';
import '../core/otoban_browser_sites.dart';
import '../core/otoban_browser_strings.dart';
import '../core/otoban_browser_tab.dart';
import 'otoban_browser_icons.dart';
import 'otoban_browser_layout.dart';

enum _OtobanMenuChoice {
  forward,
  newTab,
  newIncognitoTab,
  toggleBookmark,
  scanMedia,
  findInPage,
  toggleDesktopSite,
  toggleForceDark,
  decreaseZoom,
  increaseZoom,
  toggleTabStyle,
  showBookmarks,
  showHistory,
  copyLink,
  openExternal,
  closeTab,
  closeOtherTabs,
  reopenClosedTab,
}

/// Overflow menu button adapting Fushi's `web_browser_menus.dart` onto standard
/// Material widgets without Fushi's `PopupMenuButton` wrappers or toast refs.
class OtobanOverflowMenuButton extends StatelessWidget {
  const OtobanOverflowMenuButton({
    super.key,
    required this.tab,
    required this.preferences,
    required this.strings,
    required this.tabCount,
    required this.canSidebar,
    required this.isBookmarked,
    required this.incognitoAvailable,
    required this.desktopSupported,
    required this.menuFeatureActions,
    required this.onNewTab,
    required this.onNewIncognitoTab,
    required this.onToggleBookmark,
    required this.onScanMedia,
    required this.onFindInPage,
    required this.onToggleDesktopSite,
    required this.onToggleForceDark,
    required this.onStepZoom,
    required this.onToggleTabStyle,
    required this.onShowBookmarks,
    required this.onShowHistory,
    required this.onCopyLink,
    required this.onOpenExternal,
    required this.onCloseTab,
    required this.onCloseOtherTabs,
    required this.onReopenClosedTab,
    this.tabOverflow = OtobanTabOverflow.popup,
    this.showForwardInMenu = false,
    this.onForward,
    this.compact = false,
    this.buttonExtent,
  });

  final OtobanBrowserTab? tab;
  final OtobanBrowserPreferences preferences;
  final OtobanBrowserStrings strings;
  final int tabCount;
  final bool canSidebar;
  final bool isBookmarked;
  final bool incognitoAvailable;
  final bool desktopSupported;
  final List<OtobanBrowserAction> menuFeatureActions;
  final VoidCallback onNewTab;
  final VoidCallback onNewIncognitoTab;
  final VoidCallback onToggleBookmark;
  final VoidCallback onScanMedia;
  final VoidCallback onFindInPage;
  final VoidCallback onToggleDesktopSite;
  final VoidCallback onToggleForceDark;
  final ValueChanged<int> onStepZoom;
  final VoidCallback onToggleTabStyle;
  final VoidCallback onShowBookmarks;
  final VoidCallback onShowHistory;
  final VoidCallback onCopyLink;
  final VoidCallback onOpenExternal;
  final VoidCallback onCloseTab;
  final VoidCallback onCloseOtherTabs;
  final VoidCallback onReopenClosedTab;
  final OtobanTabOverflow tabOverflow;
  final bool showForwardInMenu;
  final VoidCallback? onForward;
  final bool compact;
  final double? buttonExtent;

  @override
  Widget build(BuildContext context) {
    final OtobanBrowserTab? current = tab;
    final bool hasUrl = current?.url != null;
    final double? extent = buttonExtent ?? (compact ? 36 : null);

    return PopupMenuButton<Object>(
      tooltip: MaterialLocalizations.of(context).showMenuTooltip,
      padding: extent != null ? EdgeInsets.zero : const EdgeInsets.all(8),
      // PopupMenuButton.constraints sizes the entire popup. Only its trigger
      // should inherit the toolbar's compact size.
      style: extent == null
          ? null
          : IconButton.styleFrom(
              fixedSize: Size.square(extent < 44 ? 44 : extent),
            ),
      icon: OtobanBrowserIconTheme.buildIcon(
        context,
        OtobanBrowserIcon.more,
        size: extent != null ? 20 : null,
      ),
      onSelected: (Object choice) {
        if (choice is OtobanBrowserAction) {
          choice.onPressed?.call();
          return;
        }
        switch (choice as _OtobanMenuChoice) {
          case _OtobanMenuChoice.forward:
            onForward?.call();
          case _OtobanMenuChoice.newTab:
            onNewTab();
          case _OtobanMenuChoice.newIncognitoTab:
            onNewIncognitoTab();
          case _OtobanMenuChoice.toggleBookmark:
            onToggleBookmark();
          case _OtobanMenuChoice.scanMedia:
            onScanMedia();
          case _OtobanMenuChoice.findInPage:
            onFindInPage();
          case _OtobanMenuChoice.toggleDesktopSite:
            onToggleDesktopSite();
          case _OtobanMenuChoice.toggleForceDark:
            onToggleForceDark();
          case _OtobanMenuChoice.decreaseZoom:
            onStepZoom(-10);
          case _OtobanMenuChoice.increaseZoom:
            onStepZoom(10);
          case _OtobanMenuChoice.toggleTabStyle:
            onToggleTabStyle();
          case _OtobanMenuChoice.showBookmarks:
            onShowBookmarks();
          case _OtobanMenuChoice.showHistory:
            onShowHistory();
          case _OtobanMenuChoice.copyLink:
            onCopyLink();
          case _OtobanMenuChoice.openExternal:
            onOpenExternal();
          case _OtobanMenuChoice.closeTab:
            onCloseTab();
          case _OtobanMenuChoice.closeOtherTabs:
            onCloseOtherTabs();
          case _OtobanMenuChoice.reopenClosedTab:
            onReopenClosedTab();
        }
      },
      itemBuilder: (BuildContext menuContext) {
        Widget menuIcon(OtobanBrowserIcon icon, {bool filled = false}) =>
            OtobanBrowserIconTheme.buildIcon(
              menuContext,
              icon,
              size: 20,
              filled: filled,
            );
        final List<PopupMenuEntry<Object>> items = <PopupMenuEntry<Object>>[];
        if (showForwardInMenu) {
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.forward,
              enabled: current?.canGoForward ?? false,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.forward),
                title: Text(strings.forward),
              ),
            ),
          );
        }
        if (tabOverflow == OtobanTabOverflow.popup) {
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.newTab,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.add),
                title: Text(strings.newTab),
              ),
            ),
          );
          if (incognitoAvailable) {
            items.add(
              PopupMenuItem<Object>(
                value: _OtobanMenuChoice.newIncognitoTab,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: menuIcon(OtobanBrowserIcon.incognito),
                  title: Text(strings.newIncognitoTab),
                ),
              ),
            );
          }
        }
        if (hasUrl) {
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.scanMedia,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.scanMedia),
                title: Text(strings.scanMedia),
              ),
            ),
          );
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.toggleBookmark,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(
                  isBookmarked
                      ? OtobanBrowserIcon.bookmark
                      : OtobanBrowserIcon.bookmarkOutline,
                  filled: isBookmarked,
                ),
                title: Text(
                  isBookmarked ? strings.bookmarkRemove : strings.bookmarkAdd,
                ),
              ),
            ),
          );
        }
        for (final OtobanBrowserAction action in menuFeatureActions) {
          items.add(
            PopupMenuItem<Object>(
              value: action,
              enabled: action.onPressed != null,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: action.iconSlot != null
                    ? menuIcon(action.iconSlot!, filled: action.selected)
                    : Icon(action.icon),
                title: Text(action.label),
              ),
            ),
          );
        }
        items.add(const PopupMenuDivider());
        if (current != null && hasUrl) {
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.findInPage,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.findInPage),
                title: Text(strings.findHint),
              ),
            ),
          );
        }
        if (desktopSupported && current != null) {
          items.add(
            CheckedPopupMenuItem<Object>(
              value: _OtobanMenuChoice.toggleDesktopSite,
              checked: current.desktopMode,
              child: Text(strings.desktopSite),
            ),
          );
        }
        items.add(
          CheckedPopupMenuItem<Object>(
            value: _OtobanMenuChoice.toggleForceDark,
            checked: preferences.forceDark,
            child: Text(strings.darkMode),
          ),
        );
        if (current != null) {
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.increaseZoom,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.textIncrease),
                title: Text('${strings.textSize} (${current.textZoom}%) +10%'),
              ),
            ),
          );
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.decreaseZoom,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.textDecrease),
                title: Text('${strings.textSize} (${current.textZoom}%) -10%'),
              ),
            ),
          );
        }
        if (canSidebar) {
          final bool currentlySidebar =
              preferences.tabStyle == OtobanTabStyle.sidebar;
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.toggleTabStyle,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(
                  currentlySidebar
                      ? OtobanBrowserIcon.topTabs
                      : OtobanBrowserIcon.sidebar,
                ),
                title: Text(
                  currentlySidebar
                      ? strings.useTopTabs
                      : strings.useSidebarTabs,
                ),
              ),
            ),
          );
        }
        items.add(const PopupMenuDivider());
        items.add(
          PopupMenuItem<Object>(
            value: _OtobanMenuChoice.showBookmarks,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: menuIcon(OtobanBrowserIcon.bookmarks),
              title: Text(strings.bookmarksTitle),
            ),
          ),
        );
        items.add(
          PopupMenuItem<Object>(
            value: _OtobanMenuChoice.showHistory,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: menuIcon(OtobanBrowserIcon.history),
              title: Text(strings.historyTitle),
            ),
          ),
        );
        if (hasUrl) {
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.copyLink,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.copy),
                title: Text(strings.copyLink),
              ),
            ),
          );
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.openExternal,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.openExternal),
                title: Text(strings.openExternal),
              ),
            ),
          );
        }
        if (tabCount > 0) {
          items.add(const PopupMenuDivider());
          items.add(
            PopupMenuItem<Object>(
              value: _OtobanMenuChoice.closeTab,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: menuIcon(OtobanBrowserIcon.close),
                title: Text(strings.closeTab),
              ),
            ),
          );
          if (tabCount > 1) {
            items.add(
              PopupMenuItem<Object>(
                value: _OtobanMenuChoice.closeOtherTabs,
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: menuIcon(OtobanBrowserIcon.closeOtherTabs),
                  title: Text(strings.closeOtherTabs),
                ),
              ),
            );
          }
        }
        items.add(
          PopupMenuItem<Object>(
            value: _OtobanMenuChoice.reopenClosedTab,
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: menuIcon(OtobanBrowserIcon.reopenTab),
              title: Text(strings.reopenClosedTab),
            ),
          ),
        );
        return items;
      },
    );
  }
}
