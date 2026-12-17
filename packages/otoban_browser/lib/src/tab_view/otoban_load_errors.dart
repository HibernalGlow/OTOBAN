import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../core/otoban_browser_tab.dart';

final Set<WebResourceErrorType> _kIgnoredErrorTypes = <WebResourceErrorType>{
  WebResourceErrorType.CANCELLED,
  WebResourceErrorType.USER_CANCELLED_AUTHENTICATION,
};

final Map<WebResourceErrorType, OtobanLoadErrorKind>
_kKindByType = <WebResourceErrorType, OtobanLoadErrorKind>{
  WebResourceErrorType.NOT_CONNECTED_TO_INTERNET: OtobanLoadErrorKind.offline,
  WebResourceErrorType.NETWORK_CONNECTION_LOST: OtobanLoadErrorKind.offline,
  WebResourceErrorType.DATA_NOT_ALLOWED: OtobanLoadErrorKind.offline,
  WebResourceErrorType.INTERNATIONAL_ROAMING_OFF: OtobanLoadErrorKind.offline,
  WebResourceErrorType.CALL_IS_ACTIVE: OtobanLoadErrorKind.offline,
  WebResourceErrorType.HOST_LOOKUP: OtobanLoadErrorKind.dnsFailed,
  WebResourceErrorType.CANNOT_CONNECT_TO_HOST:
      OtobanLoadErrorKind.connectionFailed,
  WebResourceErrorType.SERVER_UNREACHABLE: OtobanLoadErrorKind.connectionFailed,
  WebResourceErrorType.RESET: OtobanLoadErrorKind.connectionFailed,
  WebResourceErrorType.CONNECTION_ABORTED: OtobanLoadErrorKind.connectionFailed,
  WebResourceErrorType.RESOURCE_UNAVAILABLE:
      OtobanLoadErrorKind.connectionFailed,
  WebResourceErrorType.TIMEOUT: OtobanLoadErrorKind.timedOut,
  WebResourceErrorType.FAILED_SSL_HANDSHAKE: OtobanLoadErrorKind.certificate,
  WebResourceErrorType.SECURE_CONNECTION_FAILED: OtobanLoadErrorKind.certificate,
  WebResourceErrorType.SERVER_CERTIFICATE_HAS_BAD_DATE:
      OtobanLoadErrorKind.certificate,
  WebResourceErrorType.SERVER_CERTIFICATE_HAS_UNKNOWN_ROOT:
      OtobanLoadErrorKind.certificate,
  WebResourceErrorType.SERVER_CERTIFICATE_NOT_YET_VALID:
      OtobanLoadErrorKind.certificate,
  WebResourceErrorType.SERVER_CERTIFICATE_UNTRUSTED:
      OtobanLoadErrorKind.certificate,
  WebResourceErrorType.CLIENT_CERTIFICATE_REJECTED:
      OtobanLoadErrorKind.certificate,
  WebResourceErrorType.CLIENT_CERTIFICATE_REQUIRED:
      OtobanLoadErrorKind.certificate,
  WebResourceErrorType.BAD_SERVER_RESPONSE: OtobanLoadErrorKind.badResponse,
  WebResourceErrorType.CANNOT_PARSE_RESPONSE: OtobanLoadErrorKind.badResponse,
  WebResourceErrorType.CANNOT_DECODE_CONTENT_DATA:
      OtobanLoadErrorKind.badResponse,
  WebResourceErrorType.CANNOT_DECODE_RAW_DATA: OtobanLoadErrorKind.badResponse,
  WebResourceErrorType.ZERO_BYTE_RESOURCE: OtobanLoadErrorKind.badResponse,
  WebResourceErrorType.TOO_MANY_REDIRECTS: OtobanLoadErrorKind.tooManyRedirects,
  WebResourceErrorType.REDIRECT_FAILED: OtobanLoadErrorKind.tooManyRedirects,
  WebResourceErrorType.REDIRECT_TO_NON_EXISTENT_LOCATION:
      OtobanLoadErrorKind.tooManyRedirects,
};

final List<(RegExp, OtobanLoadErrorKind)> _kKindByDescription =
    <(RegExp, OtobanLoadErrorKind)>[
      (
        RegExp(
          r'ERR_INTERNET_DISCONNECTED|ERR_NETWORK_CHANGED|'
          r'internet connection has been lost|appears to be offline',
          caseSensitive: false,
        ),
        OtobanLoadErrorKind.offline,
      ),
      (
        RegExp(
          r'ERR_NAME_NOT_RESOLVED|ERR_NAME_RESOLUTION_FAILED|'
          r'host name was not able to be resolved|'
          r'server with the specified hostname could not be found',
          caseSensitive: false,
        ),
        OtobanLoadErrorKind.dnsFailed,
      ),
      (
        RegExp(
          r'ERR_CONNECTION_TIMED_OUT|ERR_TIMED_OUT|timed out',
          caseSensitive: false,
        ),
        OtobanLoadErrorKind.timedOut,
      ),
      (
        RegExp(
          r'ERR_CERT_|ERR_SSL_|ERR_BAD_SSL|SSL certificate|SSL client certificate',
          caseSensitive: false,
        ),
        OtobanLoadErrorKind.certificate,
      ),
      (
        RegExp(
          r'ERR_CONNECTION_REFUSED|ERR_CONNECTION_RESET|ERR_CONNECTION_CLOSED|'
          r'ERR_CONNECTION_FAILED|ERR_CONNECTION_ABORTED|ERR_ADDRESS_UNREACHABLE|'
          r'host is unreachable|connection was reset|connection was stopped|'
          r'connection to the destination was not established|'
          r'could not connect to the server',
          caseSensitive: false,
        ),
        OtobanLoadErrorKind.connectionFailed,
      ),
      (
        RegExp(
          r'ERR_EMPTY_RESPONSE|ERR_INVALID_RESPONSE|'
          r'ERR_CONTENT_DECODING_FAILED|invalid or unrecognized response',
          caseSensitive: false,
        ),
        OtobanLoadErrorKind.badResponse,
      ),
      (
        RegExp(r'ERR_TOO_MANY_REDIRECTS|redirect failed', caseSensitive: false),
        OtobanLoadErrorKind.tooManyRedirects,
      ),
    ];

OtobanLoadErrorKind otobanLoadErrorKindOf({
  required WebResourceErrorType type,
  required String description,
}) {
  for (final (RegExp pattern, OtobanLoadErrorKind kind)
      in _kKindByDescription) {
    if (pattern.hasMatch(description)) return kind;
  }
  return _kKindByType[type] ?? OtobanLoadErrorKind.generic;
}

final RegExp _kCancelledDescription = RegExp(
  r'operation was canceled|operation was cancelled|NSURLErrorCancelled|'
  r'ERR_ABORTED|frame load interrupted',
  caseSensitive: false,
);

OtobanLoadError? classifyOtobanMainFrameError({
  required Uri? url,
  required bool isForMainFrame,
  required WebResourceErrorType type,
  required String description,
}) {
  if (!isForMainFrame || url == null) return null;
  if (!isOtobanNavigableUrl(url)) return null;
  if (_kIgnoredErrorTypes.contains(type)) return null;
  if (_kCancelledDescription.hasMatch(description)) return null;
  return OtobanLoadError(
    url: url,
    description: description,
    kind: otobanLoadErrorKindOf(type: type, description: description),
  );
}

class OtobanNavigationLog {
  static const int _capacity = 8;
  final List<String> _started = <String>[];

  static String _key(Uri url) => url.removeFragment().toString();

  void onStart(Uri? url) {
    if (url == null) return;
    _started.add(_key(url));
    if (_started.length > _capacity) _started.removeAt(0);
  }

  bool isSuperseded(Uri url) {
    if (_started.isEmpty) return false;
    final String key = _key(url);
    return _started.last != key && _started.contains(key);
  }
}

bool isOtobanHttpErrorCandidate({
  required bool isForMainFrame,
  required int? statusCode,
}) => isForMainFrame && statusCode != null && statusCode >= 400;

bool shouldShowOtobanHttpError({
  required int? pendingStatusCode,
  required int visibleTextLength,
  required int mediaElementCount,
}) =>
    pendingStatusCode != null &&
    visibleTextLength == 0 &&
    mediaElementCount == 0;

const String kOtobanBlankPageProbeScript = '''
(function(){
  if (location.protocol === 'chrome-error:') return JSON.stringify({text: 0, media: 0});
  var b = document.body;
  if (!b) return JSON.stringify({text: 0, media: 0});
  var text = (b.innerText || '').trim().length;
  var media = document.querySelectorAll('img,video,iframe,canvas,svg,embed,object').length;
  return JSON.stringify({text: text, media: media});
})();
''';

bool isOtobanNavigableUrl(Uri? url) =>
    url != null &&
    (url.scheme == 'http' || url.scheme == 'https') &&
    url.host.isNotEmpty;
