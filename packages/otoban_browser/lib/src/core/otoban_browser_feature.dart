// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'otoban_browser_tab.dart';
import '../ui/otoban_browser_icons.dart';

/// Pluggable browser feature interface, adapted from Fushi's WebBrowserFeature.
abstract class OtobanBrowserFeature {
  String get id;
  bool get available => true;

  List<UserScript> userScripts() => const <UserScript>[];

  void onWebViewCreated(OtobanBrowserTab tab, InAppWebViewController controller) {}

  Future<void> onLoadStop(
    OtobanBrowserTab tab,
    InAppWebViewController controller,
    Uri? url,
  ) async {}

  void onUrlChanged(
    BuildContext context,
    OtobanBrowserTab tab,
    InAppWebViewController controller,
    Uri? url,
  ) {}

  void onTabActiveChanged(OtobanBrowserTab tab, {required bool active}) {}
  void onPageCoveredChanged({required bool covered}) {}
  void onFullscreenSplitChanged(OtobanBrowserTab tab, {required bool split}) {}
  void onTabClosed(OtobanBrowserTab tab) {}
  void onWebViewDisposed(OtobanBrowserTab tab) {}

  List<OtobanBrowserAction> actions(
    BuildContext context,
    OtobanBrowserTab tab,
  ) => const <OtobanBrowserAction>[];

  Listenable? get actionsChanged => null;
  Widget? statusBar(BuildContext context) => null;
  Widget? sidePanel(BuildContext context, OtobanBrowserTab tab) => null;

  void dispose() {}
}

class OtobanBrowserFeatureNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

enum OtobanBrowserActionPlacement { toolbar, menu }

@immutable
class OtobanBrowserAction {
  const OtobanBrowserAction({
    required this.id,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.iconSlot,
    this.placement = OtobanBrowserActionPlacement.menu,
    this.priority = 50,
    this.selected = false,
  });

  final String id;
  final IconData icon;
  final OtobanBrowserIcon? iconSlot;
  final String label;
  final VoidCallback? onPressed;
  final OtobanBrowserActionPlacement placement;
  final int priority;
  final bool selected;
}
