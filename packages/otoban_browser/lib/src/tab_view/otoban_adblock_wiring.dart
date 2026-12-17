import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Supported adblock integration mechanisms on the host platform.
enum OtobanAdblockCapability {
  contentRuleList,
  perRequest,
  cosmetic,
  none,
}

/// Decision returned by [OtobanAdblockPolicy.checkRequest].
@immutable
class OtobanAdblockDecision {
  const OtobanAdblockDecision({
    this.blocked = false,
    this.filter,
    this.mimeType,
    this.body,
  });

  static const OtobanAdblockDecision allow = OtobanAdblockDecision();

  factory OtobanAdblockDecision.block({
    String? filter,
    String mimeType = 'text/plain',
    Uint8List? body,
  }) {
    return OtobanAdblockDecision(
      blocked: true,
      filter: filter,
      mimeType: mimeType,
      body: body,
    );
  }

  final bool blocked;
  final String? filter;
  final String? mimeType;
  final Uint8List? body;

  WebResourceResponse? toWebResourceResponse() {
    if (!blocked) return null;
    return WebResourceResponse(
      contentType: mimeType ?? 'text/plain',
      contentEncoding: 'utf-8',
      statusCode: 200,
      reasonPhrase: 'Blocked by Otoban',
      data: body ?? Uint8List(0),
    );
  }
}

/// Optional host-supplied content-blocking policy.
///
/// Decoupled from Fushi's native Rust filter list singleton and patched
/// plugin channels so any host can plug in rules or leave null.
abstract class OtobanAdblockPolicy {
  bool get isActive;

  OtobanAdblockCapability get capability => OtobanAdblockCapability.perRequest;

  OtobanAdblockDecision checkRequest({
    required Uri url,
    required Uri? mainFrameUrl,
    required String resourceType,
    bool isMainFrame = false,
  });

  String? cosmeticScriptFor(Uri url) => null;

  String? get genericCosmeticScript => null;

  List<ContentBlocker> contentBlockersFor(Uri url) => const <ContentBlocker>[];

  Future<void> applyContentRuleList(
    InAppWebViewController controller, {
    required Uri? url,
  }) async {}
}

/// Host-neutral adblock wiring helper matching Fushi's WebBrowserTabView lifecycle.
class OtobanAdblockWiring {
  OtobanAdblockWiring(this.policy);

  final OtobanAdblockPolicy? policy;

  Uri? _lastRuleListPageUrl;

  bool get isActive => policy != null && policy!.isActive;

  List<UserScript> initialUserScripts({required Uri? initialUrl}) {
    final activePolicy = policy;
    if (activePolicy == null || !activePolicy.isActive) {
      return const <UserScript>[];
    }
    final scripts = <UserScript>[];
    final generic = activePolicy.genericCosmeticScript;
    if (generic != null && generic.isNotEmpty) {
      scripts.add(
        UserScript(
          groupName: 'otoban_adblock_generic',
          source: generic,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
          forMainFrameOnly: false,
        ),
      );
    }
    if (initialUrl != null) {
      final specific = activePolicy.cosmeticScriptFor(initialUrl);
      if (specific != null && specific.isNotEmpty) {
        scripts.add(
          UserScript(
            groupName: 'otoban_adblock_cosmetic',
            source: specific,
            injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
            forMainFrameOnly: false,
          ),
        );
      }
    }
    return List<UserScript>.unmodifiable(scripts);
  }

  List<ContentBlocker> initialContentBlockers({required Uri? initialUrl}) {
    final activePolicy = policy;
    if (activePolicy == null || !activePolicy.isActive || initialUrl == null) {
      return const <ContentBlocker>[];
    }
    return activePolicy.contentBlockersFor(initialUrl);
  }

  Future<void> applyOnLoadStart(
    InAppWebViewController controller,
    Uri? url,
  ) async {
    final activePolicy = policy;
    if (activePolicy == null || !activePolicy.isActive || url == null) {
      return;
    }
    if (url != _lastRuleListPageUrl) {
      _lastRuleListPageUrl = url;
      await activePolicy.applyContentRuleList(controller, url: url);
    }
    final generic = activePolicy.genericCosmeticScript;
    if (generic != null && generic.isNotEmpty) {
      await controller.evaluateJavascript(source: generic);
    }
    final specific = activePolicy.cosmeticScriptFor(url);
    if (specific != null && specific.isNotEmpty) {
      await controller.evaluateJavascript(source: specific);
    }
  }

  Future<WebResourceResponse?> handleInterceptRequest(
    WebResourceRequest request, {
    required Uri? mainFrameUrl,
  }) async {
    final activePolicy = policy;
    if (activePolicy == null || !activePolicy.isActive) {
      return null;
    }
    final url = request.url.uriValue;
    final isMainFrame = request.isForMainFrame ?? false;
    final resourceType = _inferResourceType(request, isMainFrame);
    final decision = activePolicy.checkRequest(
      url: url,
      mainFrameUrl: mainFrameUrl,
      resourceType: resourceType,
      isMainFrame: isMainFrame,
    );
    return decision.toWebResourceResponse();
  }

  Future<NavigationActionPolicy?> handleSubframeNavigation(
    NavigationAction action, {
    required Uri? mainFrameUrl,
  }) async {
    final activePolicy = policy;
    if (activePolicy == null || !activePolicy.isActive) {
      return null;
    }
    final isMainFrame = action.isForMainFrame;
    if (isMainFrame) return null;
    final url = action.request.url?.uriValue;
    if (url == null) return null;
    final decision = activePolicy.checkRequest(
      url: url,
      mainFrameUrl: mainFrameUrl,
      resourceType: 'sub_frame',
      isMainFrame: false,
    );
    return decision.blocked ? NavigationActionPolicy.CANCEL : null;
  }

  static String _inferResourceType(
    WebResourceRequest request,
    bool isMainFrame,
  ) {
    if (isMainFrame) return 'main_frame';
    final accept = request.headers?['Accept'] ?? request.headers?['accept'] ?? '';
    final lower = accept.toLowerCase();
    if (lower.contains('text/css')) return 'stylesheet';
    if (lower.contains('image/')) return 'image';
    if (lower.contains('javascript')) return 'script';
    final path = request.url.uriValue.path.toLowerCase();
    if (path.endsWith('.js')) return 'script';
    if (path.endsWith('.css')) return 'stylesheet';
    if (path.endsWith('.png') ||
        path.endsWith('.jpg') ||
        path.endsWith('.jpeg') ||
        path.endsWith('.webp') ||
        path.endsWith('.gif')) {
      return 'image';
    }
    return 'other';
  }
}

/// Builds a small DOM CSS hiding script from CSS selectors (adapted helper).
String otobanCosmeticHideScript(Iterable<String> selectors) {
  final list = selectors.where((s) => s.trim().isNotEmpty).toList();
  if (list.isEmpty) return '';
  final css = '${list.join(', ')} { display: none !important; }';
  final encoded = jsonEncode(css);
  return '''
(function() {
  try {
    var id = 'otoban-adblock-style';
    var style = document.getElementById(id);
    if (!style) {
      style = document.createElement('style');
      style.id = id;
      (document.head || document.documentElement).appendChild(style);
    }
    style.textContent = $encoded;
  } catch (_) {}
})();
''';
}

/// Applies static content blockers and adblock user scripts if missing.
List<UserScript> mergeOtobanUserScripts({
  required UnmodifiableListView<UserScript> base,
  required OtobanAdblockWiring wiring,
  required Uri? initialUrl,
}) {
  final extra = wiring.initialUserScripts(initialUrl: initialUrl);
  if (extra.isEmpty) return base;
  return List<UserScript>.unmodifiable(<UserScript>[...base, ...extra]);
}
