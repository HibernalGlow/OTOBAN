// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/otoban_browser_strings.dart';
import '../core/otoban_browser_tab.dart';
import 'otoban_browser_icons.dart';

/// Localized error overlay for a failed main-frame navigation, adapted from
/// Fushi's `web_browser_error_view.dart`.
class OtobanErrorView extends StatefulWidget {
  const OtobanErrorView({
    super.key,
    required this.error,
    required this.strings,
    required this.onRetry,
  });

  final OtobanLoadError error;
  final OtobanBrowserStrings strings;
  final VoidCallback onRetry;

  @override
  State<OtobanErrorView> createState() => _OtobanErrorViewState();
}

class _OtobanErrorViewState extends State<OtobanErrorView> {
  bool _showDetails = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final OtobanBrowserStrings s = widget.strings;
    final OtobanLoadError error = widget.error;

    final (OtobanBrowserIcon icon, String title, String body) = _describe(
      error,
      s,
    );

    return Material(
      color: scheme.surface,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                OtobanBrowserIconTheme.buildIcon(
                  context,
                  icon,
                  size: 48,
                  color: scheme.error,
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: theme.textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: widget.onRetry,
                  icon: OtobanBrowserIconTheme.buildIcon(
                    context,
                    OtobanBrowserIcon.refresh,
                    size: 18,
                  ),
                  label: Text(s.retry),
                ),
                if (error.description.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () =>
                        setState(() => _showDetails = !_showDetails),
                    child: Text(
                      _showDetails ? s.errorDetailsHide : s.errorDetailsShow,
                    ),
                  ),
                  if (_showDetails)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        '${error.url}\n${error.description}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static (OtobanBrowserIcon, String, String) _describe(
    OtobanLoadError error,
    OtobanBrowserStrings s,
  ) {
    if (error.statusCode != null) {
      return (
        OtobanBrowserIcon.warning,
        s.errorResponseTitle,
        s.errorHttpBody(error.statusCode!),
      );
    }
    return switch (error.kind) {
      OtobanLoadErrorKind.offline => (
        OtobanBrowserIcon.wifiOff,
        s.errorOfflineTitle,
        s.errorOfflineBody,
      ),
      OtobanLoadErrorKind.dnsFailed => (
        OtobanBrowserIcon.dns,
        s.errorDnsTitle,
        s.errorDnsBody,
      ),
      OtobanLoadErrorKind.connectionFailed => (
        OtobanBrowserIcon.linkOff,
        s.errorConnectionTitle,
        s.errorConnectionBody,
      ),
      OtobanLoadErrorKind.timedOut => (
        OtobanBrowserIcon.hourglass,
        s.errorTimeoutTitle,
        s.errorTimeoutBody,
      ),
      OtobanLoadErrorKind.certificate => (
        OtobanBrowserIcon.sslError,
        s.errorCertificateTitle,
        s.errorCertificateBody,
      ),
      OtobanLoadErrorKind.badResponse => (
        OtobanBrowserIcon.brokenImage,
        s.errorResponseTitle,
        s.errorResponseBody,
      ),
      OtobanLoadErrorKind.tooManyRedirects => (
        OtobanBrowserIcon.redirect,
        s.errorRedirectTitle,
        s.errorRedirectBody,
      ),
      OtobanLoadErrorKind.generic => (
        OtobanBrowserIcon.error,
        s.errorTitle,
        s.errorGenericBody,
      ),
    };
  }
}
