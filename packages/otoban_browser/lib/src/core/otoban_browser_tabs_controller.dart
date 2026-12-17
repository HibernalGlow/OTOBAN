import 'dart:async';

import 'package:flutter/foundation.dart';

import 'otoban_browser_feature.dart';
import 'otoban_browser_store.dart';
import 'otoban_browser_tab.dart';

const int kOtobanMaxLiveTabs = 4;
const Duration kOtobanSessionSaveDebounce = Duration(milliseconds: 800);

typedef OtobanErrorLogger =
    void Function(String source, Object error, StackTrace stackTrace);

/// Optional platform incognito backend hook (e.g. for custom Android profile forks).
abstract interface class OtobanIncognitoDelegate {
  bool get supported;
  Future<void> endSession();
}

/// Multi-tab state controller adapted from Fushi's WebBrowserTabsController.
class OtobanTabsController extends ChangeNotifier {
  OtobanTabsController({
    required OtobanBrowserStore store,
    List<OtobanBrowserFeature> features = const <OtobanBrowserFeature>[],
    int maxLiveTabs = kOtobanMaxLiveTabs,
    Duration saveDebounce = kOtobanSessionSaveDebounce,
    DateTime Function()? clock,
    OtobanErrorLogger? onError,
    OtobanIncognitoDelegate? incognitoDelegate,
  }) : _store = store,
       _features = features,
       _maxLiveTabs = maxLiveTabs < 1 ? 1 : maxLiveTabs,
       _saveDebounce = saveDebounce,
       _clock = clock ?? DateTime.now,
       _onError = onError,
       _incognitoDelegate = incognitoDelegate;

  final OtobanBrowserStore _store;
  final List<OtobanBrowserFeature> _features;
  final int _maxLiveTabs;
  final Duration _saveDebounce;
  final DateTime Function() _clock;
  final OtobanErrorLogger? _onError;
  final OtobanIncognitoDelegate? _incognitoDelegate;

  final List<OtobanBrowserTab> _tabs = <OtobanBrowserTab>[];
  OtobanBrowserTab? _active;
  final List<String> _live = <String>[];
  int _nextId = 0;
  Timer? _saveTimer;
  bool _disposed = false;

  bool persistSession = true;

  List<OtobanBrowserTab> get tabs => List<OtobanBrowserTab>.unmodifiable(_tabs);
  int get length => _tabs.length;
  bool get isEmpty => _tabs.isEmpty;
  OtobanBrowserTab? get activeTab => _active;
  int get activeIndex => _active == null ? -1 : _tabs.indexOf(_active!);
  int get incognitoCount =>
      _tabs.where((OtobanBrowserTab t) => t.incognito).length;

  bool isActive(OtobanBrowserTab tab) => identical(tab, _active);

  bool isLive(OtobanBrowserTab tab) => tab.url != null && _live.contains(tab.id);

  OtobanBrowserTab? tabById(String id) {
    for (final OtobanBrowserTab t in _tabs) {
      if (t.id == id) return t;
    }
    return null;
  }

  String _newId() =>
      't${_clock().microsecondsSinceEpoch.toRadixString(36)}_${_nextId++}';

  OtobanBrowserTab openTab(
    Uri? url, {
    String? openerId,
    int? windowId,
    bool incognito = false,
    bool activate = true,
    int? index,
    String title = '',
    String? id,
  }) {
    final OtobanBrowserTab tab = OtobanBrowserTab(
      id: id ?? _newId(),
      url: url,
      incognito: incognito,
      openerId: openerId,
      windowId: windowId,
      title: title,
    );
    _insert(tab, index ?? _defaultInsertIndex(openerId));
    if (activate || _active == null) {
      _setActive(tab);
    } else {
      _touchLive(tab);
      final OtobanBrowserTab? active = _active;
      if (active != null) _touchLive(active);
    }
    _changed();
    return tab;
  }

  int _defaultInsertIndex(String? openerId) {
    if (openerId == null) return _tabs.length;
    final int opener = _tabs.indexWhere(
      (OtobanBrowserTab t) => t.id == openerId,
    );
    if (opener < 0) return _tabs.length;
    int i = opener + 1;
    while (i < _tabs.length && _tabs[i].openerId == openerId) {
      i++;
    }
    return i;
  }

  void _insert(OtobanBrowserTab tab, int index) {
    _tabs.insert(index.clamp(0, _tabs.length), tab);
    tab.addListener(_onTabChanged);
  }

  void closeTab(OtobanBrowserTab tab) {
    final int index = _tabs.indexOf(tab);
    if (index < 0) return;
    final Uri? url = tab.url;
    if (!tab.incognito && url != null) {
      unawaited(
        _store.pushClosedTab(
          OtobanClosedTab(
            url: url,
            title: tab.title,
            closedAt: _clock(),
            index: index,
          ),
        ),
      );
    }
    _remove(tab);
    if (tab.incognito && incognitoCount == 0) {
      final OtobanIncognitoDelegate? delegate = _incognitoDelegate;
      if (delegate != null) unawaited(delegate.endSession());
    }
    if (identical(tab, _active)) {
      OtobanBrowserTab? next;
      final String? opener = tab.openerId;
      if (opener != null) next = tabById(opener);
      if (next == null && _tabs.isNotEmpty) {
        next = _tabs[index < _tabs.length ? index : _tabs.length - 1];
      }
      _active = null;
      if (next != null) _setActive(next);
    }
    _changed();
  }

  void _remove(OtobanBrowserTab tab) {
    final bool wasActive = identical(tab, _active);
    _tabs.remove(tab);
    _live.remove(tab.id);
    tab.removeListener(_onTabChanged);
    for (final OtobanBrowserFeature f in _features) {
      if (wasActive) {
        _notifyFeature(f, () => f.onTabActiveChanged(tab, active: false));
      }
      _notifyFeature(f, () => f.onTabClosed(tab));
    }
  }

  void _notifyFeature(OtobanBrowserFeature feature, void Function() body) {
    try {
      body();
    } on Object catch (error, stack) {
      _onError?.call('OtobanTabsController.${feature.id}', error, stack);
    }
  }

  void closeOtherTabs(OtobanBrowserTab keep) {
    for (final OtobanBrowserTab t in List<OtobanBrowserTab>.of(_tabs)) {
      if (!identical(t, keep)) closeTab(t);
    }
    activate(keep);
  }

  Future<OtobanBrowserTab?> reopenClosedTab() async {
    final OtobanClosedTab? closed = await _store.popClosedTab();
    if (closed == null || _disposed) return null;
    return openTab(closed.url, title: closed.title, index: closed.index);
  }

  void activate(OtobanBrowserTab tab) {
    if (!_tabs.contains(tab) || identical(tab, _active)) return;
    _setActive(tab);
    _changed();
  }

  void activateRelative(int delta) {
    if (_tabs.length < 2) return;
    final int i = activeIndex < 0 ? 0 : activeIndex;
    activate(_tabs[(i + delta) % _tabs.length]);
  }

  void _setActive(OtobanBrowserTab tab) {
    final OtobanBrowserTab? previous = _active;
    _active = tab;
    _touchLive(tab);
    if (previous != null && _tabs.contains(previous)) {
      for (final OtobanBrowserFeature f in _features) {
        _notifyFeature(f, () => f.onTabActiveChanged(previous, active: false));
      }
    }
    for (final OtobanBrowserFeature f in _features) {
      _notifyFeature(f, () => f.onTabActiveChanged(tab, active: true));
    }
  }

  void _touchLive(OtobanBrowserTab tab) {
    _live
      ..remove(tab.id)
      ..insert(0, tab.id);
    while (_live.length > _maxLiveTabs) {
      final String evicted = _live.removeLast();
      final OtobanBrowserTab? t = tabById(evicted);
      if (t != null && identical(t, _active)) {
        _live.insert(0, evicted);
        break;
      }
    }
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _tabs.length) return;
    int target = newIndex;
    if (target > oldIndex) target -= 1;
    target = target.clamp(0, _tabs.length - 1);
    if (target == oldIndex) return;
    final OtobanBrowserTab tab = _tabs.removeAt(oldIndex);
    _tabs.insert(target, tab);
    _changed();
  }

  Future<int> restoreSession() async {
    if (!persistSession) return 0;
    final OtobanSession? session = await _store.loadSession();
    if (session == null || session.tabs.isEmpty || _disposed) return 0;
    final Set<String> open = <String>{
      for (final OtobanBrowserTab t in _tabs)
        if (t.url != null) t.url.toString(),
    };
    OtobanBrowserTab? active;
    int restored = 0;
    for (final OtobanSessionTab s in session.tabs) {
      if (tabById(s.id) != null || open.contains(s.url.toString())) continue;
      final OtobanBrowserTab tab = OtobanBrowserTab(
        id: s.id,
        url: s.url,
        title: s.title,
      );
      _insert(tab, restored++);
      if (s.id == session.activeTabId) active = tab;
    }
    if (restored == 0) return 0;
    active ??= _tabs.first;
    if (_active == null) _setActive(active);
    _changed();
    return restored;
  }

  OtobanSession snapshotSession() {
    final List<OtobanSessionTab> tabs = <OtobanSessionTab>[
      for (final OtobanBrowserTab t in _tabs)
        if (!t.incognito && t.url != null)
          OtobanSessionTab(id: t.id, url: t.url!, title: t.title),
    ];
    final OtobanBrowserTab? active = _active;
    return OtobanSession(
      tabs: tabs,
      activeTabId: active == null || active.incognito ? null : active.id,
    );
  }

  void _scheduleSave() {
    if (!persistSession || _disposed) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDebounce, () => unawaited(flushSession()));
  }

  Future<void> flushSession() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!persistSession) return;
    await _store.saveSession(snapshotSession());
  }

  void _onTabChanged() => _scheduleSave();

  void _changed() {
    if (_disposed) return;
    _scheduleSave();
    notifyListeners();
  }

  @override
  void dispose() {
    final bool pending = _saveTimer?.isActive ?? false;
    _saveTimer?.cancel();
    if (pending && persistSession) {
      unawaited(_store.saveSession(snapshotSession()));
    }
    _disposed = true;
    if (incognitoCount > 0) {
      final OtobanIncognitoDelegate? delegate = _incognitoDelegate;
      if (delegate != null) unawaited(delegate.endSession());
    }
    for (final OtobanBrowserTab t in _tabs) {
      t.removeListener(_onTabChanged);
    }
    super.dispose();
  }
}
