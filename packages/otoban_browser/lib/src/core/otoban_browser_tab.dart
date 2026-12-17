import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'otoban_browser_fullscreen.dart';

/// Observable state for a single browser tab, adapted from Fushi's WebBrowserTab.
class OtobanBrowserTab extends ChangeNotifier {
  OtobanBrowserTab({
    required this.id,
    required Uri? url,
    this.incognito = false,
    this.openerId,
    this.windowId,
    String title = '',
  }) : _url = url,
       _title = title;

  final String id;
  final bool incognito;
  final String? openerId;
  final int? windowId;

  Uri? _url;
  String _title;
  Uri? _faviconUrl;
  final ValueNotifier<double> _progress = ValueNotifier<double>(1);
  bool _loading = false;
  bool _canGoBack = false;
  bool _canGoForward = false;
  OtobanLoadError? _error;
  bool _desktopMode = false;
  int _textZoom = 100;
  bool _fullscreen = false;
  OtobanFullscreenFit _fullscreenFit = OtobanFullscreenFit.unknown;
  bool _findOpen = false;
  InAppWebViewController? _controller;

  Uri? get url => _url;
  String get title => _title;

  String get displayTitle {
    final String t = _title.trim();
    if (t.isNotEmpty && _error == null) return t;
    final Uri? u = _url;
    if (u == null) return '';
    return u.host.isNotEmpty ? u.host : u.toString();
  }

  Uri? get faviconUrl => _faviconUrl;
  double get progress => _progress.value;
  ValueListenable<double> get progressListenable => _progress;
  bool get loading => _loading;
  bool get canGoBack => _canGoBack;
  bool get canGoForward => _canGoForward;
  OtobanLoadError? get error => _error;
  bool get desktopMode => _desktopMode;
  int get textZoom => _textZoom;
  bool get fullscreen => _fullscreen;
  OtobanFullscreenFit get fullscreenFit =>
      _fullscreen ? _fullscreenFit : OtobanFullscreenFit.unknown;
  bool get findOpen => _findOpen;
  InAppWebViewController? get controller => _controller;

  void update({
    Uri? url,
    String? title,
    Uri? faviconUrl,
    double? progress,
    bool? loading,
    bool? canGoBack,
    bool? canGoForward,
    bool? desktopMode,
    int? textZoom,
    bool? fullscreen,
    OtobanFullscreenFit? fullscreenFit,
    bool? findOpen,
  }) {
    bool changed = false;
    if (url != null && url != _url) {
      _url = url;
      changed = true;
    }
    if (title != null && title != _title) {
      _title = title;
      changed = true;
    }
    if (faviconUrl != null && faviconUrl != _faviconUrl) {
      _faviconUrl = faviconUrl;
      changed = true;
    }
    if (loading != null && loading != _loading) {
      _loading = loading;
      if (!loading) _progress.value = 1;
      changed = true;
    }
    if (progress != null && _loading) {
      _progress.value = progress.clamp(0, 1).toDouble();
    }
    if (canGoBack != null && canGoBack != _canGoBack) {
      _canGoBack = canGoBack;
      changed = true;
    }
    if (canGoForward != null && canGoForward != _canGoForward) {
      _canGoForward = canGoForward;
      changed = true;
    }
    if (desktopMode != null && desktopMode != _desktopMode) {
      _desktopMode = desktopMode;
      changed = true;
    }
    if (textZoom != null && textZoom != _textZoom) {
      _textZoom = textZoom.clamp(50, 300);
      changed = true;
    }
    if (fullscreen != null && fullscreen != _fullscreen) {
      _fullscreen = fullscreen;
      changed = true;
    }
    if (fullscreenFit != null && fullscreenFit != _fullscreenFit) {
      _fullscreenFit = fullscreenFit;
      changed = true;
    }
    if (findOpen != null && findOpen != _findOpen) {
      _findOpen = findOpen;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void setError(OtobanLoadError? error) {
    if (identical(error, _error)) return;
    _error = error;
    notifyListeners();
  }

  void attachController(InAppWebViewController? controller) {
    if (identical(controller, _controller)) return;
    _controller = controller;
    notifyListeners();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  Rect? Function(Rect local)? _viewportToGlobal;

  void attachViewport(Rect? Function(Rect local)? mapper) {
    _viewportToGlobal = mapper;
  }

  bool get hasViewport => _viewportToGlobal != null;

  Rect? viewportRectToGlobal(Rect local) => _viewportToGlobal?.call(local);
}

@immutable
class OtobanLoadError {
  const OtobanLoadError({
    required this.url,
    required this.description,
    this.statusCode,
    this.kind = OtobanLoadErrorKind.generic,
  });

  final Uri url;
  final String description;
  final int? statusCode;
  final OtobanLoadErrorKind kind;

  bool get offline => kind == OtobanLoadErrorKind.offline;
}

enum OtobanLoadErrorKind {
  generic,
  offline,
  dnsFailed,
  connectionFailed,
  timedOut,
  certificate,
  badResponse,
  tooManyRedirects,
}
