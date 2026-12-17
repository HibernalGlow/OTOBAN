import 'otoban_load_errors.dart';

/// Per-tab visit deduplication recorder adapted from Fushi's
/// `WebBrowserVisitRecorder`.
class OtobanVisitRecorder {
  OtobanVisitRecorder({required this.record});

  final void Function(Uri url, String title) record;

  Uri? _pending;
  Uri? _lastRecorded;
  String _title = '';

  void onUrlChanged(Uri? url) {
    if (url == null || !isOtobanNavigableUrl(url)) return;
    final Uri? pending = _pending;
    if (pending != null) {
      if (pending == url) return;
      _commit();
    } else if (_lastRecorded == url) {
      return;
    }
    _pending = url;
    _title = '';
  }

  void onTitleChanged(String? title) {
    final String next = title?.trim() ?? '';
    if (next.isEmpty) return;
    _title = next;
    if (_pending != null) _commit();
  }

  void onLoadStop(Uri? url, String? title) {
    if (url != null) onUrlChanged(url);
    final String next = title?.trim() ?? '';
    if (next.isNotEmpty) _title = next;
    if (_pending != null) _commit();
  }

  void onReload() => _lastRecorded = null;

  void flush() {
    if (_pending != null) _commit();
  }

  void _commit() {
    final Uri? url = _pending;
    _pending = null;
    if (url == null) return;
    _lastRecorded = url;
    record(url, _title);
  }
}
