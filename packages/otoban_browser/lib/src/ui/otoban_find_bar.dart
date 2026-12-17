// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/otoban_browser_strings.dart';
import 'otoban_browser_icons.dart';

/// Find-in-page toolbar overlay adapted from Fushi's `web_browser_find_bar.dart`.
class OtobanFindBar extends StatelessWidget {
  const OtobanFindBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.strings,
    required this.matchCount,
    required this.currentMatch,
    required this.onQueryChanged,
    required this.onStepPrevious,
    required this.onStepNext,
    required this.onClose,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final OtobanBrowserStrings strings;
  final int matchCount;
  final int currentMatch;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onStepPrevious;
  final VoidCallback onStepNext;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String countText = matchCount > 0 && currentMatch > 0
        ? '$currentMatch/$matchCount'
        : strings.findNone;

    return Material(
      color: scheme.surfaceContainerHigh,
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                onChanged: onQueryChanged,
                onSubmitted: (_) => onStepNext(),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: strings.findHint,
                  isDense: true,
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              countText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            IconButton(
              tooltip: strings.findPrevious,
              onPressed: matchCount > 0 ? onStepPrevious : null,
              icon: OtobanBrowserIconTheme.buildIcon(
                context,
                OtobanBrowserIcon.chevronUp,
              ),
            ),
            IconButton(
              tooltip: strings.findNext,
              onPressed: matchCount > 0 ? onStepNext : null,
              icon: OtobanBrowserIconTheme.buildIcon(
                context,
                OtobanBrowserIcon.chevronDown,
              ),
            ),
            IconButton(
              tooltip: strings.findClose,
              onPressed: onClose,
              icon: OtobanBrowserIconTheme.buildIcon(
                context,
                OtobanBrowserIcon.close,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
