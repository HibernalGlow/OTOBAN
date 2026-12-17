import 'package:flutter/foundation.dart';

/// Wide-window tab layout preference, adapted from Fushi's WebBrowserTabStyle.
enum OtobanTabStyle {
  sidebar,
  topStrip;

  static OtobanTabStyle fromName(Object? name) =>
      OtobanTabStyle.values.firstWhere(
        (OtobanTabStyle s) => s.name == name,
        orElse: () => OtobanTabStyle.sidebar,
      );
}

/// Host-neutral browser preferences replacing Fushi's PrefStore bindings.
class OtobanBrowserPreferences extends ChangeNotifier {
  OtobanBrowserPreferences({
    OtobanTabStyle tabStyle = OtobanTabStyle.sidebar,
    bool sidebarOpen = false,
    bool collapseOnScroll = true,
    bool forceDark = false,
    bool desktopModeDefault = false,
    bool restoreTabs = false,
    bool pullToRefresh = true,
    bool fullscreenTakeover = true,
    bool fullscreenAutoRotate = true,
    OtobanSearchProvider searchProvider = OtobanSearchEngine.google,
    List<OtobanBrowserSite> sites = const <OtobanBrowserSite>[],
  }) : _tabStyle = tabStyle,
       _sidebarOpen = sidebarOpen,
       _collapseOnScroll = collapseOnScroll,
       _forceDark = forceDark,
       _desktopModeDefault = desktopModeDefault,
       _restoreTabs = restoreTabs,
       _pullToRefresh = pullToRefresh,
       _fullscreenTakeover = fullscreenTakeover,
       _fullscreenAutoRotate = fullscreenAutoRotate,
       _searchProvider = searchProvider,
       _sites = List<OtobanBrowserSite>.unmodifiable(sites);

  OtobanTabStyle _tabStyle;
  bool _sidebarOpen;
  bool _collapseOnScroll;
  bool _forceDark;
  bool _desktopModeDefault;
  bool _restoreTabs;
  bool _pullToRefresh;
  bool _fullscreenTakeover;
  bool _fullscreenAutoRotate;
  OtobanSearchProvider _searchProvider;
  List<OtobanBrowserSite> _sites;

  OtobanTabStyle get tabStyle => _tabStyle;
  bool get sidebarOpen => _sidebarOpen;
  bool get collapseOnScroll => _collapseOnScroll;
  bool get forceDark => _forceDark;
  bool get desktopModeDefault => _desktopModeDefault;
  bool get restoreTabs => _restoreTabs;
  bool get pullToRefresh => _pullToRefresh;
  bool get fullscreenTakeover => _fullscreenTakeover;
  bool get fullscreenAutoRotate => _fullscreenAutoRotate;
  OtobanSearchProvider get searchProvider => _searchProvider;
  List<OtobanBrowserSite> get sites => _sites;

  void update({
    OtobanTabStyle? tabStyle,
    bool? sidebarOpen,
    bool? collapseOnScroll,
    bool? forceDark,
    bool? desktopModeDefault,
    bool? restoreTabs,
    bool? pullToRefresh,
    bool? fullscreenTakeover,
    bool? fullscreenAutoRotate,
    OtobanSearchProvider? searchProvider,
    List<OtobanBrowserSite>? sites,
  }) {
    bool changed = false;
    if (tabStyle != null && tabStyle != _tabStyle) {
      _tabStyle = tabStyle;
      changed = true;
    }
    if (sidebarOpen != null && sidebarOpen != _sidebarOpen) {
      _sidebarOpen = sidebarOpen;
      changed = true;
    }
    if (collapseOnScroll != null && collapseOnScroll != _collapseOnScroll) {
      _collapseOnScroll = collapseOnScroll;
      changed = true;
    }
    if (forceDark != null && forceDark != _forceDark) {
      _forceDark = forceDark;
      changed = true;
    }
    if (desktopModeDefault != null &&
        desktopModeDefault != _desktopModeDefault) {
      _desktopModeDefault = desktopModeDefault;
      changed = true;
    }
    if (restoreTabs != null && restoreTabs != _restoreTabs) {
      _restoreTabs = restoreTabs;
      changed = true;
    }
    if (pullToRefresh != null && pullToRefresh != _pullToRefresh) {
      _pullToRefresh = pullToRefresh;
      changed = true;
    }
    if (fullscreenTakeover != null &&
        fullscreenTakeover != _fullscreenTakeover) {
      _fullscreenTakeover = fullscreenTakeover;
      changed = true;
    }
    if (fullscreenAutoRotate != null &&
        fullscreenAutoRotate != _fullscreenAutoRotate) {
      _fullscreenAutoRotate = fullscreenAutoRotate;
      changed = true;
    }
    if (searchProvider != null && searchProvider != _searchProvider) {
      _searchProvider = searchProvider;
      changed = true;
    }
    if (sites != null) {
      _sites = List<OtobanBrowserSite>.unmodifiable(sites);
      changed = true;
    }
    if (changed) notifyListeners();
  }
}

@immutable
class OtobanBrowserSite {
  const OtobanBrowserSite({required this.name, required this.url});

  final String name;
  final Uri url;

  @override
  bool operator ==(Object other) =>
      other is OtobanBrowserSite && other.name == name && other.url == url;

  @override
  int get hashCode => Object.hash(name, url);
}

/// Parses address bar input into an HTTP(S) URI, or returns null when it
/// should be treated as a search query (adapted from Fushi's
/// `parseWebBrowserAddress`).
Uri? parseOtobanBrowserAddress(String input) {
  final String text = input.trim();
  if (text.isEmpty || text.contains(' ')) return null;
  final bool explicitScheme = RegExp(
    r'^[a-zA-Z][a-zA-Z0-9+.-]*://',
  ).hasMatch(text);
  if (explicitScheme) {
    final Uri? uri = Uri.tryParse(text);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    return uri.host.isEmpty ? null : uri;
  }
  final Uri? probe = Uri.tryParse('http://$text');
  if (probe == null || probe.host.isEmpty) return null;
  final String host = probe.host;
  final bool ipLiteral =
      host.contains(':') || RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(host);
  final bool localhost =
      host == 'localhost' &&
      (probe.hasPort || text.length > 'localhost'.length);
  if (!localhost && !ipLiteral && !host.contains('.')) return null;
  return Uri.tryParse('${localhost || ipLiteral ? 'http' : 'https'}://$text');
}

abstract interface class OtobanSearchProvider {
  String get id;
  String get label;
  Uri searchUrl(String query);
  Uri? suggestUrl(String query);
}

const String kOtobanSearchPlaceholder = '%s';

bool isValidOtobanSearchTemplate(String template) {
  final String text = template.trim();
  if (!text.contains(kOtobanSearchPlaceholder) || text.contains(' ')) {
    return false;
  }
  final Uri? probe = Uri.tryParse(
    text.replaceAll(kOtobanSearchPlaceholder, 'x'),
  );
  return probe != null &&
      (probe.scheme == 'http' || probe.scheme == 'https') &&
      probe.host.isNotEmpty;
}

Uri? fillOtobanSearchTemplate(String template, String query) {
  if (!isValidOtobanSearchTemplate(template)) return null;
  return Uri.tryParse(
    template.trim().replaceAll(
      kOtobanSearchPlaceholder,
      Uri.encodeQueryComponent(query.trim()),
    ),
  );
}

enum OtobanSearchEngine implements OtobanSearchProvider {
  google(
    'Google',
    'https://www.google.com/search',
    'https://suggestqueries.google.com/complete/search?client=firefox&q=%s',
  ),
  bing(
    'Bing',
    'https://www.bing.com/search',
    'https://api.bing.com/osjson.aspx?query=%s',
  ),
  duckDuckGo(
    'DuckDuckGo',
    'https://duckduckgo.com/',
    'https://duckduckgo.com/ac/?type=list&q=%s',
  );

  const OtobanSearchEngine(this.label, this.endpoint, this.suggestTemplate);

  @override
  final String label;
  final String endpoint;
  final String suggestTemplate;

  @override
  String get id => name;

  @override
  Uri searchUrl(String query) => Uri.parse(
    endpoint,
  ).replace(queryParameters: <String, String>{'q': query.trim()});

  @override
  Uri? suggestUrl(String query) =>
      fillOtobanSearchTemplate(suggestTemplate, query);
}

@immutable
class OtobanCustomSearchEngine implements OtobanSearchProvider {
  const OtobanCustomSearchEngine({
    required this.id,
    required this.label,
    required this.searchTemplate,
    this.suggestTemplate,
  });

  @override
  final String id;
  @override
  final String label;
  final String searchTemplate;
  final String? suggestTemplate;

  @override
  Uri searchUrl(String query) =>
      fillOtobanSearchTemplate(searchTemplate, query) ??
      OtobanSearchEngine.google.searchUrl(query);

  @override
  Uri? suggestUrl(String query) {
    final String? template = suggestTemplate;
    if (template == null || template.trim().isEmpty) return null;
    return fillOtobanSearchTemplate(template, query);
  }
}

Uri? resolveOtobanBrowserInput(String input, OtobanSearchProvider engine) {
  final String text = input.trim();
  if (text.isEmpty) return null;
  return parseOtobanBrowserAddress(text) ?? engine.searchUrl(text);
}
