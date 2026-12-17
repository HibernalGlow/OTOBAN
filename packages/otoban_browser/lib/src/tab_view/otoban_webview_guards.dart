import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/otoban_browser_tabs_controller.dart';
import '../core/otoban_site_settings.dart';

const int kOtobanPayloadTinyMaxChars = 1024;
const int kOtobanPayloadSmallMaxChars = 256 * 1024;
const int kOtobanPayloadMediumMaxChars = 2 * 1024 * 1024;
const int kOtobanPayloadMaxDepth = 32;

bool otobanPayloadWithinLimit(
  Object? value, {
  required int maxChars,
  int maxDepth = kOtobanPayloadMaxDepth,
}) {
  int budget = maxChars;
  bool visit(Object? node, int depth) {
    if (depth > maxDepth) return false;
    if (node is String) {
      budget -= node.length;
    } else if (node is Map) {
      for (final MapEntry<Object?, Object?> e in node.entries) {
        if (!visit(e.key, depth + 1) || !visit(e.value, depth + 1)) {
          return false;
        }
      }
      budget -= 2;
    } else if (node is Iterable) {
      for (final Object? item in node) {
        if (!visit(item, depth + 1)) return false;
      }
      budget -= 2;
    } else {
      budget -= 8;
    }
    return budget >= 0;
  }

  return visit(value, 0);
}

dynamic Function(List<dynamic>) limitOtobanPayload(
  String handlerName,
  int maxChars,
  dynamic Function(List<dynamic> args) callback, {
  OtobanErrorLogger? onError,
}) => (List<dynamic> args) {
  if (!otobanPayloadWithinLimit(args, maxChars: maxChars)) {
    onError?.call(
      'OtobanPayloadLimit.$handlerName',
      'dropped an oversized web payload (limit $maxChars chars)',
      StackTrace.current,
    );
    return null;
  }
  return callback(args);
};

/// WebView renderer termination / crash recovery guard adapted from Fushi's
/// `WebViewDeathGuard`.
class OtobanWebViewDeathGuard {
  OtobanWebViewDeathGuard({
    required this.surface,
    Future<void> Function()? flushBeforeRebuild,
    VoidCallback? afterRebuild,
    int maxRebuilds = kDefaultMaxRebuilds,
    void Function(String surface, String message)? reporter,
  }) : _flushBeforeRebuild = flushBeforeRebuild,
       _afterRebuild = afterRebuild,
       _maxRebuilds = maxRebuilds,
       _reporter = reporter ?? _debugPrintReport;

  static const int kDefaultMaxRebuilds = 3;

  final String surface;
  final Future<void> Function()? _flushBeforeRebuild;
  final VoidCallback? _afterRebuild;
  final int _maxRebuilds;
  final void Function(String surface, String message) _reporter;

  int _epoch = 0;
  int _deathCount = 0;
  bool _handling = false;

  int get epoch => _epoch;
  int get deathCount => _deathCount;
  bool get isRebuildBudgetExhausted => _deathCount > _maxRebuilds;
  Key get rebuildKey => ValueKey<String>('${surface}_webview_gen_$_epoch');

  Future<void> handleDeath({
    bool didCrash = false,
    Object? rendererPriorityAtExit,
  }) => _handle(
    'renderer gone (didCrash=$didCrash, '
    'priorityAtExit=$rendererPriorityAtExit)',
  );

  Future<void> handleWebContentTerminated() =>
      _handle('WebKit content process terminated');

  Future<void> _handle(String cause) async {
    if (_handling) return;
    _handling = true;
    _deathCount += 1;
    _reporter(surface, '$cause, death#$_deathCount');
    try {
      await _flushBeforeRebuild?.call();
    } catch (e, stack) {
      _reporter(surface, 'flushBeforeRebuild failed: $e\n$stack');
    }
    if (isRebuildBudgetExhausted) {
      _reporter(
        surface,
        'rebuild budget exhausted (max=$_maxRebuilds); surface stays dead',
      );
      _handling = false;
      return;
    }
    _epoch += 1;
    try {
      _afterRebuild?.call();
    } catch (e, stack) {
      _reporter(surface, 'afterRebuild failed: $e\n$stack');
    }
    _handling = false;
  }

  static void _debugPrintReport(String surface, String message) {
    debugPrint('[OtobanWebViewDeathGuard] $surface: $message');
  }
}

enum OtobanEscapePermission { never, userActivation, always }

enum OtobanEscapeRequest { navigation, newWindow }

enum OtobanActivation { verified, absent }

bool _webKitFiltersGesturelessPopups(TargetPlatform platform) =>
    platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;

bool otobanJavaScriptCanOpenWindowsAutomatically(TargetPlatform platform) =>
    !_webKitFiltersGesturelessPopups(platform);

OtobanActivation otobanPlatformActivation({
  required bool? hasGesture,
  required OtobanEscapeRequest request,
  TargetPlatform? platform,
}) {
  if (hasGesture != null) {
    return hasGesture ? OtobanActivation.verified : OtobanActivation.absent;
  }
  if (request == OtobanEscapeRequest.newWindow &&
      _webKitFiltersGesturelessPopups(platform ?? defaultTargetPlatform)) {
    return OtobanActivation.verified;
  }
  return OtobanActivation.absent;
}

bool otobanMayEscape({
  required OtobanEscapePermission permission,
  required OtobanActivation activation,
}) => switch (permission) {
  OtobanEscapePermission.never => false,
  OtobanEscapePermission.always => true,
  OtobanEscapePermission.userActivation =>
    activation == OtobanActivation.verified,
};

OtobanEscapePermission otobanPopupPermission(
  OtobanPermissionDecision decision,
) => switch (decision) {
  OtobanPermissionDecision.block => OtobanEscapePermission.never,
  OtobanPermissionDecision.allow => OtobanEscapePermission.always,
  OtobanPermissionDecision.ask => OtobanEscapePermission.userActivation,
};

enum OtobanNewWindowVerdict { open, decline, declineAndNotify }

OtobanNewWindowVerdict otobanNewWindowVerdict({
  required OtobanPermissionDecision decision,
  required bool? hasGesture,
  TargetPlatform? platform,
}) {
  final bool open = otobanMayEscape(
    permission: otobanPopupPermission(decision),
    activation: otobanPlatformActivation(
      hasGesture: hasGesture,
      request: OtobanEscapeRequest.newWindow,
      platform: platform,
    ),
  );
  if (open) return OtobanNewWindowVerdict.open;
  return decision == OtobanPermissionDecision.ask
      ? OtobanNewWindowVerdict.declineAndNotify
      : OtobanNewWindowVerdict.decline;
}

typedef OtobanDeclineNewWindowHook =
    Future<bool> Function(
      InAppWebViewController controller,
      CreateWindowAction action,
    );

/// Standard pub.dev `flutter_inappwebview` new-window decline response with an
/// optional host hook (e.g. for Fushi's patched Windows WebView2 fork).
Future<bool> declineOtobanNewWindow(
  InAppWebViewController controller,
  CreateWindowAction action, {
  TargetPlatform? platform,
  OtobanDeclineNewWindowHook? customDeclineHook,
}) async {
  if (customDeclineHook != null) {
    return customDeclineHook(controller, action);
  }
  switch (platform ?? defaultTargetPlatform) {
    case TargetPlatform.android:
      return false;
    case TargetPlatform.windows:
    case TargetPlatform.iOS:
    case TargetPlatform.macOS:
    case TargetPlatform.linux:
    case TargetPlatform.fuchsia:
      return true;
  }
}
