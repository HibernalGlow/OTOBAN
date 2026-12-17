// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/otoban_browser_strings.dart';
import '../core/otoban_browser_tab.dart';
import '../core/otoban_browser_tabs_controller.dart';
import 'otoban_browser_icons.dart';
import 'otoban_favicon.dart';

/// Bordered badge button displaying the open tab count.
class OtobanTabCountButton extends StatelessWidget {
  const OtobanTabCountButton({
    super.key,
    required this.count,
    required this.tooltip,
    required this.onPressed,
    this.incognito = false,
    this.compact = false,
    this.buttonExtent,
  });

  final int count;
  final String tooltip;
  final VoidCallback onPressed;
  final bool incognito;
  final bool compact;
  final double? buttonExtent;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color fg = incognito ? scheme.primary : scheme.onSurface;
    final double? extent = buttonExtent ?? (compact ? 36 : null);
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      padding: extent != null ? EdgeInsets.zero : null,
      constraints: extent != null
          ? BoxConstraints.tightFor(width: extent, height: extent)
          : null,
      style: extent != null
          ? IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            )
          : null,
      visualDensity: compact ? VisualDensity.compact : null,
      icon: Center(
        child: Container(
          constraints: const BoxConstraints(minWidth: 21, minHeight: 21),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          decoration: BoxDecoration(
            border: Border.all(color: fg, width: 1.6),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            count > 99 ? '99+' : '$count',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              height: 1.15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Vertical wide-screen tab sidebar adapted from Fushi's `web_browser_tab_lists.dart`.
class OtobanTabSidebar extends StatelessWidget {
  const OtobanTabSidebar({
    super.key,
    required this.controller,
    required this.width,
    required this.strings,
    required this.onNewTab,
    required this.onNewIncognitoTab,
    this.onTabSelected,
    this.onSwitchToTopTabs,
    this.onCloseSidebar,
    this.incognitoAvailable = true,
    this.loadNetworkIcons = true,
  });

  final OtobanTabsController controller;
  final double width;
  final OtobanBrowserStrings strings;
  final VoidCallback onNewTab;
  final VoidCallback onNewIncognitoTab;
  final VoidCallback? onTabSelected;
  final VoidCallback? onSwitchToTopTabs;
  final VoidCallback? onCloseSidebar;
  final bool incognitoAvailable;
  final bool loadNetworkIcons;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<OtobanBrowserTab> tabs = controller.tabs;
    return SizedBox(
      width: width,
      child: Material(
        color: scheme.surfaceContainerLow,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 4),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      strings.tabCountLabel(tabs.length),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                  if (onSwitchToTopTabs != null)
                    IconButton(
                      key: const ValueKey<String>(
                        'otoban_sidebar_switch_to_top_tabs',
                      ),
                      tooltip: strings.useTopTabs,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onSwitchToTopTabs,
                      icon: OtobanBrowserIconTheme.buildIcon(
                        context,
                        OtobanBrowserIcon.topTabs,
                        size: 18,
                      ),
                    ),
                  IconButton(
                    tooltip: strings.newTab,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onNewTab,
                    icon: OtobanBrowserIconTheme.buildIcon(
                      context,
                      OtobanBrowserIcon.add,
                      size: 18,
                    ),
                  ),
                  if (incognitoAvailable)
                    IconButton(
                      tooltip: strings.newIncognitoTab,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onNewIncognitoTab,
                      icon: OtobanBrowserIconTheme.buildIcon(
                        context,
                        OtobanBrowserIcon.incognito,
                        size: 18,
                      ),
                    ),
                  if (onCloseSidebar != null)
                    IconButton(
                      tooltip: strings.close,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: onCloseSidebar,
                      icon: OtobanBrowserIconTheme.buildIcon(
                        context,
                        OtobanBrowserIcon.close,
                        size: 18,
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                itemCount: tabs.length,
                itemBuilder: (BuildContext ctx, int index) {
                  final OtobanBrowserTab tab = tabs[index];
                  final bool active = controller.isActive(tab);
                  return ListTile(
                    dense: true,
                    selected: active,
                    selectedTileColor: scheme.secondaryContainer,
                    leading: OtobanFavicon(
                      url: tab.faviconUrl,
                      incognito: tab.incognito,
                      loadNetworkIcons: loadNetworkIcons,
                    ),
                    title: Text(
                      tab.displayTitle.isEmpty ? strings.newTab : tab.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: IconButton(
                      tooltip: strings.closeTab,
                      iconSize: 16,
                      onPressed: () => controller.closeTab(tab),
                      icon: OtobanBrowserIconTheme.buildIcon(
                        ctx,
                        OtobanBrowserIcon.close,
                        size: 16,
                      ),
                    ),
                    onTap: () {
                      controller.activate(tab);
                      onTabSelected?.call();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal top tab strip adapted from Fushi's `web_browser_tab_lists.dart`.
class OtobanTabStrip extends StatelessWidget {
  const OtobanTabStrip({
    super.key,
    required this.controller,
    required this.strings,
    required this.onNewTab,
    this.onSwitchToSidebar,
    this.loadNetworkIcons = true,
  });

  final OtobanTabsController controller;
  final OtobanBrowserStrings strings;
  final VoidCallback onNewTab;
  final VoidCallback? onSwitchToSidebar;
  final bool loadNetworkIcons;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<OtobanBrowserTab> tabs = controller.tabs;
    return Material(
      color: scheme.surfaceContainerLow,
      child: SizedBox(
        height: 40,
        child: Row(
          children: <Widget>[
            Expanded(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                itemCount: tabs.length,
                separatorBuilder: (BuildContext _, int _) =>
                    const SizedBox(width: 4),
                itemBuilder: (BuildContext ctx, int index) {
                  final OtobanBrowserTab tab = tabs[index];
                  final bool active = controller.isActive(tab);
                  return Material(
                    color: active
                        ? scheme.surface
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => controller.activate(tab),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 110,
                          maxWidth: 190,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Row(
                          children: <Widget>[
                            OtobanFavicon(
                              url: tab.faviconUrl,
                              incognito: tab.incognito,
                              size: 14,
                              loadNetworkIcons: loadNetworkIcons,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                tab.displayTitle.isEmpty
                                    ? strings.newTab
                                    : tab.displayTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(ctx).textTheme.labelMedium,
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => controller.closeTab(tab),
                              child: Padding(
                                padding: const EdgeInsets.all(2),
                                child: OtobanBrowserIconTheme.buildIcon(
                                  ctx,
                                  OtobanBrowserIcon.close,
                                  size: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            IconButton(
              tooltip: strings.newTab,
              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
              padding: EdgeInsets.zero,
              onPressed: onNewTab,
              icon: OtobanBrowserIconTheme.buildIcon(
                context,
                OtobanBrowserIcon.add,
                size: 18,
              ),
            ),
            if (onSwitchToSidebar != null)
              IconButton(
                key: const ValueKey<String>(
                  'otoban_topstrip_switch_to_sidebar',
                ),
                tooltip: strings.useSidebarTabs,
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                padding: EdgeInsets.zero,
                onPressed: onSwitchToSidebar,
                icon: OtobanBrowserIconTheme.buildIcon(
                  context,
                  OtobanBrowserIcon.sidebar,
                  size: 18,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Overlay tab grid/switcher for compact layouts or explicit tab management.
class OtobanTabGrid extends StatelessWidget {
  const OtobanTabGrid({
    super.key,
    required this.controller,
    required this.strings,
    required this.onCloseGrid,
    required this.onNewTab,
    required this.onNewIncognitoTab,
    required this.onReopenClosedTab,
    this.incognitoAvailable = true,
    this.loadNetworkIcons = true,
  });

  final OtobanTabsController controller;
  final OtobanBrowserStrings strings;
  final VoidCallback onCloseGrid;
  final VoidCallback onNewTab;
  final VoidCallback onNewIncognitoTab;
  final VoidCallback onReopenClosedTab;
  final bool incognitoAvailable;
  final bool loadNetworkIcons;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<OtobanBrowserTab> tabs = controller.tabs;

    return Material(
      color: scheme.surface,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    strings.tabCountLabel(tabs.length),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: strings.reopenClosedTab,
                  onPressed: onReopenClosedTab,
                  icon: OtobanBrowserIconTheme.buildIcon(
                    context,
                    OtobanBrowserIcon.reopenTab,
                  ),
                ),
                if (incognitoAvailable)
                  IconButton(
                    tooltip: strings.newIncognitoTab,
                    onPressed: () {
                      onNewIncognitoTab();
                      onCloseGrid();
                    },
                    icon: OtobanBrowserIconTheme.buildIcon(
                      context,
                      OtobanBrowserIcon.incognito,
                    ),
                  ),
                IconButton(
                  tooltip: strings.newTab,
                  onPressed: () {
                    onNewTab();
                    onCloseGrid();
                  },
                  icon: OtobanBrowserIconTheme.buildIcon(
                    context,
                    OtobanBrowserIcon.add,
                  ),
                ),
                TextButton(
                  onPressed: onCloseGrid,
                  child: Text(strings.done),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: tabs.isEmpty
                ? Center(child: Text(strings.tabsEmpty))
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: tabs.length,
                    itemBuilder: (BuildContext ctx, int index) {
                      final OtobanBrowserTab tab = tabs[index];
                      final bool active = controller.isActive(tab);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: active
                              ? BorderSide(color: scheme.primary, width: 2)
                              : BorderSide(color: scheme.outlineVariant),
                        ),
                        child: ListTile(
                          leading: OtobanFavicon(
                            url: tab.faviconUrl,
                            incognito: tab.incognito,
                            size: 20,
                            loadNetworkIcons: loadNetworkIcons,
                          ),
                          title: Text(
                            tab.displayTitle.isEmpty
                                ? strings.newTab
                                : tab.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: tab.url != null
                              ? Text(
                                  tab.url.toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                )
                              : null,
                          trailing: IconButton(
                            tooltip: strings.closeTab,
                            onPressed: () => controller.closeTab(tab),
                            icon: OtobanBrowserIconTheme.buildIcon(
                              ctx,
                              OtobanBrowserIcon.close,
                            ),
                          ),
                          onTap: () {
                            controller.activate(tab);
                            onCloseGrid();
                          },
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
