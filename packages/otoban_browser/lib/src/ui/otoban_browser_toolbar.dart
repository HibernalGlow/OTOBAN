part of 'otoban_browser_widget.dart';

extension _OtobanBrowserToolbar on OtobanBrowserState {
  Widget _buildToolbar(
    BuildContext context, {
    required OtobanBrowserTab? activeTab,
    required OtobanShellLayout layout,
    required OtobanTabOverflow tabOverflow,
    required List<OtobanBrowserAction> toolbarActions,
    required List<OtobanBrowserAction> menuActions,
    required ValueChanged<OtobanTabStyle> onSwitchTabStyle,
  }) {
    final bool compact = layout.compact;
    final bool medium = layout.medium;
    final double buttonExtent = compact ? 36 : (medium ? 40 : 48);
    final BoxConstraints? iconConstraints = (compact || medium)
        ? BoxConstraints.tightFor(width: buttonExtent, height: buttonExtent)
        : null;
    final EdgeInsetsGeometry? iconPadding = (compact || medium)
        ? EdgeInsets.zero
        : null;
    final ButtonStyle? iconButtonStyle = (compact || medium)
        ? IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap)
        : null;
    final double iconSize = (compact || medium) ? 20 : 22;
    final VoidCallback? onReloadOrStop = activeTab == null
        ? null
        : (activeTab.loading
              ? () => unawaited(_controller.stopLoading(tab: activeTab))
              : () => unawaited(_controller.reload(tab: activeTab)));
    final List<OtobanBrowserAction> inlineActions = compact
        ? const <OtobanBrowserAction>[]
        : toolbarActions;
    final List<OtobanBrowserAction> overflowMenuActions = compact
        ? <OtobanBrowserAction>[...toolbarActions, ...menuActions]
        : menuActions;
    final bool showSidebarToggle =
        layout.canSidebar && preferences.tabStyle == OtobanTabStyle.sidebar;
    final bool showTabStyleToggle =
        layout.canSidebar && !layout.showPushSidebar && !layout.showTopStrip;

    return Material(
      key: const ValueKey<String>('otoban_toolbar'),
      color: Theme.of(context).colorScheme.surface,
      elevation: 1,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          compact ? 2 : (medium ? 6 : 4),
          layout.bottomChrome ? 4 : 6,
          compact ? 2 : (medium ? 6 : 4),
          layout.bottomChrome ? 6 : 4,
        ),
        child: Row(
          children: <Widget>[
            if (showSidebarToggle)
              IconButton(
                key: const ValueKey<String>('otoban_sidebar_toggle_button'),
                tooltip: strings.tabsTitle,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                isSelected: layout.showSidebar,
                onPressed: () {
                  if (layout.sidebarOverlays) {
                    _toggleDrawer();
                  } else {
                    preferences.update(sidebarOpen: !preferences.sidebarOpen);
                  }
                },
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  OtobanBrowserIcon.sidebar,
                  size: iconSize,
                  filled: layout.showSidebar,
                ),
              ),
            IconButton(
              key: const ValueKey<String>('otoban_back_button'),
              tooltip: strings.back,
              constraints: iconConstraints,
              padding: iconPadding,
              style: iconButtonStyle,
              iconSize: iconSize,
              onPressed: (activeTab?.canGoBack ?? false)
                  ? () => unawaited(_controller.goBack(tab: activeTab))
                  : (widget.onRequestExitBrowser != null
                        ? () => unawaited(handleBackNavigation())
                        : null),
              icon: OtobanBrowserIconTheme.buildIcon(
                context,
                OtobanBrowserIcon.back,
                size: iconSize,
              ),
            ),
            if (!compact)
              IconButton(
                key: const ValueKey<String>('otoban_forward_button'),
                tooltip: strings.forward,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                onPressed: (activeTab?.canGoForward ?? false)
                    ? () => unawaited(_controller.goForward(tab: activeTab))
                    : null,
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  OtobanBrowserIcon.forward,
                  size: iconSize,
                ),
              ),
            if (!compact)
              IconButton(
                key: const ValueKey<String>('otoban_reload_button'),
                tooltip: strings.refresh,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                onPressed: onReloadOrStop,
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  (activeTab?.loading ?? false)
                      ? OtobanBrowserIcon.close
                      : OtobanBrowserIcon.refresh,
                  size: iconSize,
                ),
              ),
            Expanded(
              child: OtobanAddressBar(
                controller: _addressController,
                focusNode: _addressFocusNode,
                focused: _addressEditing || _addressFocusNode.hasFocus,
                url: activeTab?.url,
                incognito: activeTab?.incognito ?? false,
                progressListenable:
                    activeTab?.progressListenable ??
                    OtobanBrowserState._idleProgress,
                loading: activeTab?.loading ?? false,
                strings: strings,
                onChanged: _suggestions.update,
                onSubmitted: _submitAddress,
                onRequestFocus: _beginAddressEdit,
                onReloadOrStop: compact ? onReloadOrStop : null,
                showProgressOnTop: layout.bottomChrome,
              ),
            ),
            IconButton(
              key: const ValueKey<String>('otoban_scan_media_button'),
              tooltip: strings.scanMedia,
              constraints: iconConstraints,
              padding: iconPadding,
              style: iconButtonStyle,
              iconSize: iconSize,
              onPressed: activeTab?.url == null || _scanningMedia
                  ? null
                  : _scanAndPickMedia,
              icon: _scanningMedia
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : OtobanBrowserIconTheme.buildIcon(
                      context,
                      OtobanBrowserIcon.scanMedia,
                      size: iconSize,
                    ),
            ),
            for (final OtobanBrowserAction action in inlineActions)
              IconButton(
                tooltip: action.label,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                isSelected: action.selected,
                onPressed: action.onPressed,
                icon: action.iconSlot != null
                    ? OtobanBrowserIconTheme.buildIcon(
                        context,
                        action.iconSlot!,
                        size: iconSize,
                        filled: action.selected,
                      )
                    : Icon(action.icon, size: iconSize),
              ),
            if (showTabStyleToggle)
              IconButton(
                key: const ValueKey<String>('otoban_tab_style_toggle_button'),
                tooltip: preferences.tabStyle == OtobanTabStyle.sidebar
                    ? strings.tabStyleTop
                    : strings.tabStyleSidebar,
                constraints: iconConstraints,
                padding: iconPadding,
                style: iconButtonStyle,
                iconSize: iconSize,
                onPressed: () => onSwitchTabStyle(
                  preferences.tabStyle == OtobanTabStyle.sidebar
                      ? OtobanTabStyle.topStrip
                      : OtobanTabStyle.sidebar,
                ),
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  preferences.tabStyle == OtobanTabStyle.sidebar
                      ? OtobanBrowserIcon.topTabs
                      : OtobanBrowserIcon.sidebar,
                  size: iconSize,
                ),
              ),
            OtobanTabCountButton(
              key: const ValueKey<String>('otoban_tab_count_button'),
              count: _controller.tabs.length,
              tooltip: strings.tabsTitle,
              incognito: activeTab?.incognito ?? false,
              compact: compact,
              buttonExtent: buttonExtent,
              onPressed: () {
                if (layout.canSidebar &&
                    preferences.tabStyle == OtobanTabStyle.sidebar) {
                  if (layout.sidebarOverlays) {
                    _toggleDrawer();
                  } else {
                    preferences.update(sidebarOpen: !preferences.sidebarOpen);
                  }
                } else {
                  _toggleGrid();
                }
              },
            ),
            OtobanOverflowMenuButton(
              tab: activeTab,
              preferences: preferences,
              strings: strings,
              tabCount: _controller.tabs.length,
              canSidebar: layout.canSidebar,
              isBookmarked: _isBookmarked,
              incognitoAvailable: widget.incognitoAvailable,
              desktopSupported: otobanDesktopModeSupported(),
              menuFeatureActions: overflowMenuActions,
              tabOverflow: tabOverflow,
              showForwardInMenu: compact,
              compact: compact,
              buttonExtent: buttonExtent,
              onForward: (activeTab?.canGoForward ?? false)
                  ? () => unawaited(_controller.goForward(tab: activeTab))
                  : null,
              onNewTab: () => openTab(null, activate: true),
              onNewIncognitoTab: () =>
                  openTab(null, incognito: true, activate: true),
              onToggleBookmark: () => unawaited(_toggleBookmark()),
              onScanMedia: _scanAndPickMedia,
              onFindInPage: _openFind,
              onToggleDesktopSite: () {
                if (activeTab != null) {
                  activeTab.update(desktopMode: !activeTab.desktopMode);
                }
              },
              onToggleForceDark: () =>
                  preferences.update(forceDark: !preferences.forceDark),
              onStepZoom: (int delta) {
                if (activeTab != null) {
                  activeTab.update(textZoom: activeTab.textZoom + delta);
                }
              },
              onToggleTabStyle: () => onSwitchTabStyle(
                preferences.tabStyle == OtobanTabStyle.sidebar
                    ? OtobanTabStyle.topStrip
                    : OtobanTabStyle.sidebar,
              ),
              onShowBookmarks: () => unawaited(
                showOtobanBookmarksDialog(
                  context,
                  store: store,
                  strings: strings,
                  onOpenUrl: _controller.navigateTo,
                ),
              ),
              onShowHistory: () => unawaited(
                showOtobanHistoryDialog(
                  context,
                  store: store,
                  strings: strings,
                  onOpenUrl: _controller.navigateTo,
                ),
              ),
              onCopyLink: () {
                final Uri? u = activeTab?.url;
                if (u != null) {
                  unawaited(
                    Clipboard.setData(ClipboardData(text: u.toString())),
                  );
                  showNotice(strings.copiedToClipboard);
                }
              },
              onOpenExternal: () {
                final Uri? u = activeTab?.url;
                if (u == null) return;
                if (widget.onOpenExternalUrl != null) {
                  widget.onOpenExternalUrl!(u);
                } else {
                  showNotice(strings.openExternalFailed, isWarning: true);
                }
              },
              onCloseTab: () {
                if (activeTab != null) closeTab(activeTab);
              },
              onCloseOtherTabs: () {
                if (activeTab != null) {
                  _controller.tabs.closeOtherTabs(activeTab);
                }
              },
              onReopenClosedTab: () =>
                  unawaited(_controller.tabs.reopenClosedTab()),
            ),
            if (widget.toolbarTrailing != null) widget.toolbarTrailing!,
          ],
        ),
      ),
    );
  }
}
