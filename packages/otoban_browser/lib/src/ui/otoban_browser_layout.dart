import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/otoban_browser_scroll_collapse.dart';
import '../core/otoban_browser_sites.dart';
import '../core/otoban_browser_tab.dart';

/// Responsive shell layout rules, back-step arbitration, and address formatting
/// adapted from Fushi's `web_browser_layout.dart` and `web_browser_address_bar.dart`.
const double kOtobanCompactBreakpoint = 600;
const double kOtobanSidebarTabMinWidth = 840;
const double kOtobanCompactHeight = 520;
const double kOtobanSidebarWidth = 220;

enum OtobanChromeLayout { bottom, top }

enum OtobanTabPresentation { hidden, sidebar, topStrip }

enum OtobanTabOverflow { popup, rail }

OtobanChromeLayout otobanChromeLayoutFor({required double width}) =>
    width < kOtobanCompactBreakpoint
        ? OtobanChromeLayout.bottom
        : OtobanChromeLayout.top;

OtobanTabOverflow otobanTabOverflowFor({
  required double width,
  required bool showSidebar,
  required OtobanTabStyle style,
}) {
  if (width >= kOtobanCompactBreakpoint &&
      style == OtobanTabStyle.sidebar &&
      showSidebar) {
    return OtobanTabOverflow.rail;
  }
  return OtobanTabOverflow.popup;
}

@immutable
class OtobanShellLayout {
  const OtobanShellLayout({
    required this.compact,
    required this.canSidebar,
    required this.tabs,
    required this.sidebarWidth,
    this.medium = false,
    this.chrome = OtobanChromeLayout.top,
    this.sidebarOverlays = false,
  });

  final bool compact;
  final bool medium;
  final bool canSidebar;
  final OtobanTabPresentation tabs;
  final double sidebarWidth;
  final OtobanChromeLayout chrome;
  final bool sidebarOverlays;

  bool get showSidebar => tabs == OtobanTabPresentation.sidebar;
  bool get showPushSidebar => showSidebar && !sidebarOverlays;
  bool get showOverlaySidebar => showSidebar && sidebarOverlays;
  bool get showTopStrip => tabs == OtobanTabPresentation.topStrip;
  bool get bottomChrome => chrome == OtobanChromeLayout.bottom;
}

OtobanShellLayout otobanLayoutFor({
  required double width,
  double height = double.infinity,
  required OtobanTabStyle style,
  required bool sidebarOpen,
  int tabCount = 0,
}) {
  final bool compact = width < kOtobanCompactBreakpoint;
  final bool medium = !compact && width < kOtobanSidebarTabMinWidth;
  final OtobanChromeLayout chrome = otobanChromeLayoutFor(width: width);
  final bool canSidebar = !compact;
  final bool sidebarOverlays =
      canSidebar &&
      (width < kOtobanSidebarTabMinWidth || height < kOtobanCompactHeight);
  final OtobanTabPresentation tabs = switch ((compact, style)) {
    (true, _) => OtobanTabPresentation.hidden,
    (false, OtobanTabStyle.topStrip) => OtobanTabPresentation.topStrip,
    (false, OtobanTabStyle.sidebar) =>
      tabCount > 0 && canSidebar && sidebarOpen
          ? OtobanTabPresentation.sidebar
          : OtobanTabPresentation.hidden,
  };
  return OtobanShellLayout(
    compact: compact,
    medium: medium,
    canSidebar: canSidebar,
    tabs: tabs,
    chrome: chrome,
    sidebarOverlays: sidebarOverlays,
    sidebarWidth: tabs == OtobanTabPresentation.sidebar
        ? (sidebarOverlays
              ? math.min(280.0, math.max(240.0, width * 0.40))
              : math.min(kOtobanSidebarWidth, width * 0.28))
        : 0,
  );
}

enum OtobanCollapseState { expanded, collapsed }

OtobanCollapseState otobanNextCollapseState({
  required OtobanCollapseState current,
  required bool enabled,
  required bool canCollapse,
  required int y,
  required int dy,
  OtobanTabPresentation tabPresentation = OtobanTabPresentation.hidden,
}) {
  if (!enabled || !canCollapse || tabPresentation == OtobanTabPresentation.sidebar) {
    return OtobanCollapseState.expanded;
  }
  if (y <= 0) return OtobanCollapseState.expanded;
  if (dy > kOtobanCollapseScrollThreshold) {
    return OtobanCollapseState.collapsed;
  }
  if (dy < -kOtobanCollapseScrollThreshold) {
    return OtobanCollapseState.expanded;
  }
  return current;
}

enum OtobanBackStep {
  exitFullscreen,
  closeFindBar,
  closeTabGrid,
  closeSidebarDrawer,
  unfocusAddressBar,
  webGoBack,
  closeChildTab,
  exitBrowser,
}

OtobanBackStep otobanBackStep({
  required bool fullscreen,
  required bool findOpen,
  required bool gridOpen,
  bool drawerOpen = false,
  required bool addressFocused,
  required bool canGoBack,
  required bool isChildTab,
}) {
  if (fullscreen) return OtobanBackStep.exitFullscreen;
  if (findOpen) return OtobanBackStep.closeFindBar;
  if (gridOpen) return OtobanBackStep.closeTabGrid;
  if (drawerOpen) return OtobanBackStep.closeSidebarDrawer;
  if (addressFocused) return OtobanBackStep.unfocusAddressBar;
  if (canGoBack) return OtobanBackStep.webGoBack;
  if (isChildTab) return OtobanBackStep.closeChildTab;
  return OtobanBackStep.exitBrowser;
}

bool otobanCanCloseChildOnBack(
  OtobanBrowserTab tab,
  List<OtobanBrowserTab> allTabs,
) {
  final String? opener = tab.openerId;
  if (opener == null || allTabs.length < 2) return false;
  return allTabs.any((OtobanBrowserTab t) => t.id == opener);
}

@immutable
class OtobanAddressParts {
  const OtobanAddressParts({
    required this.host,
    required this.rest,
    this.isSecure = false,
  });

  final String host;
  final String rest;
  final bool isSecure;

  String get full => '$host$rest';

  @override
  bool operator ==(Object other) =>
      other is OtobanAddressParts &&
      other.host == host &&
      other.rest == rest &&
      other.isSecure == isSecure;

  @override
  int get hashCode => Object.hash(host, rest, isSecure);
}

OtobanAddressParts? otobanAddressPartsOf(Uri? url) {
  if (url == null) return null;
  if (url.scheme != 'http' && url.scheme != 'https') {
    return OtobanAddressParts(host: url.toString(), rest: '');
  }
  final String rawHost = url.host;
  if (rawHost.isEmpty) return null;
  final String displayHost =
      rawHost.startsWith('www.') ? rawHost.substring(4) : rawHost;
  final StringBuffer rest = StringBuffer();
  if (url.hasPort) {
    final bool isDefault =
        (url.scheme == 'http' && url.port == 80) ||
        (url.scheme == 'https' && url.port == 443);
    if (!isDefault) rest.write(':${url.port}');
  }
  if (url.path.isNotEmpty && url.path != '/') {
    rest.write(url.path);
  }
  if (url.hasQuery && url.query.isNotEmpty) {
    rest.write('?${url.query}');
  }
  if (url.hasFragment && url.fragment.isNotEmpty) {
    rest.write('#${url.fragment}');
  }
  return OtobanAddressParts(
    host: displayHost,
    rest: rest.toString(),
    isSecure: url.scheme == 'https',
  );
}
