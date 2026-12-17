// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'otoban_browser_icons.dart';

/// Compact tab favicon with safe fallback when offline or in widget tests.
class OtobanFavicon extends StatelessWidget {
  const OtobanFavicon({
    super.key,
    required this.url,
    this.incognito = false,
    this.size = 16,
    this.loadNetworkIcons = true,
  });

  final Uri? url;
  final bool incognito;
  final double size;
  final bool loadNetworkIcons;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final OtobanBrowserIcon fallbackIcon = incognito
        ? OtobanBrowserIcon.incognito
        : OtobanBrowserIcon.globe;

    Widget fallback() => OtobanBrowserIconTheme.buildIcon(
      context,
      fallbackIcon,
      size: size,
      color: scheme.onSurfaceVariant,
    );

    final Uri? iconUrl = url;
    if (!loadNetworkIcons ||
        iconUrl == null ||
        (iconUrl.scheme != 'http' && iconUrl.scheme != 'https')) {
      return SizedBox(width: size, height: size, child: fallback());
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: Image.network(
        iconUrl.toString(),
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (BuildContext _, Object _, StackTrace? _) => fallback(),
      ),
    );
  }
}
