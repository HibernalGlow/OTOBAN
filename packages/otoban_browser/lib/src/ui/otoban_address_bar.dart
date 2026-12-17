import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../core/otoban_browser_strings.dart';
import '../core/otoban_browser_suggestions.dart';
import 'otoban_browser_icons.dart';
import 'otoban_browser_layout.dart';

/// Combined omnibox, security badge, progress indicator, and suggestion list,
/// adapted from Fushi's `web_browser_address_bar.dart`.
class OtobanAddressBar extends StatelessWidget {
  const OtobanAddressBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.focused,
    required this.url,
    required this.incognito,
    required this.progressListenable,
    required this.loading,
    required this.strings,
    required this.onSubmitted,
    required this.onChanged,
    this.onRequestFocus,
    this.onReloadOrStop,
    this.showProgressOnTop = false,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool focused;
  final Uri? url;
  final bool incognito;
  final ValueListenable<double> progressListenable;
  final bool loading;
  final OtobanBrowserStrings strings;
  final ValueChanged<String> onSubmitted;
  final ValueChanged<String> onChanged;
  final VoidCallback? onRequestFocus;
  final VoidCallback? onReloadOrStop;
  final bool showProgressOnTop;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final OtobanAddressParts? parts = otobanAddressPartsOf(url);
    final Widget progressBar = SizedBox(
      height: 2,
      child: loading
          ? ValueListenableBuilder<double>(
              valueListenable: progressListenable,
              builder: (BuildContext _, double value, Widget? _) =>
                  LinearProgressIndicator(
                    value: value > 0 && value < 1 ? value : null,
                    minHeight: 2,
                  ),
            )
          : const SizedBox.shrink(),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (showProgressOnTop) progressBar,
        Container(
          height: 38,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(19),
            border: focused
                ? Border.all(color: scheme.primary, width: 1.5)
                : null,
          ),
          padding: EdgeInsets.only(
            left: 10,
            right: (!focused && onReloadOrStop != null) ? 4 : 10,
          ),
          child: Row(
            children: <Widget>[
              if (incognito)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: OtobanBrowserIconTheme.buildIcon(
                    context,
                    OtobanBrowserIcon.incognito,
                    size: 16,
                    color: scheme.primary,
                  ),
                )
              else if (parts != null)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: OtobanBrowserIconTheme.buildIcon(
                    context,
                    parts.isSecure
                        ? OtobanBrowserIcon.lock
                        : OtobanBrowserIcon.info,
                    size: 15,
                    color: parts.isSecure
                        ? scheme.onSurfaceVariant
                        : scheme.error,
                  ),
                ),
              Expanded(
                child: focused || parts == null
                    ? TextField(
                        key: const ValueKey<String>('otoban_address_input'),
                        controller: controller,
                        focusNode: focusNode,
                        autofocus: focused,
                        onChanged: onChanged,
                        onSubmitted: onSubmitted,
                        textInputAction: TextInputAction.go,
                        style: theme.textTheme.bodyMedium,
                        decoration: InputDecoration(
                          hintText: strings.searchHint,
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      )
                    : InkWell(
                        key: const ValueKey<String>('otoban_address_display'),
                        onTap: onRequestFocus ?? () => focusNode.requestFocus(),
                        child: Text.rich(
                          TextSpan(
                            children: <InlineSpan>[
                              TextSpan(
                                text: parts.host,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurface,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (parts.rest.isNotEmpty)
                                TextSpan(
                                  text: parts.rest,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
              ),
              if (focused && controller.text.isNotEmpty)
                IconButton(
                  iconSize: 16,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                  icon: OtobanBrowserIconTheme.buildIcon(
                    context,
                    OtobanBrowserIcon.close,
                    size: 16,
                  ),
                )
              else if (!focused && onReloadOrStop != null)
                IconButton(
                  key: const ValueKey<String>('otoban_reload_button'),
                  tooltip: strings.refresh,
                  iconSize: 18,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                  onPressed: onReloadOrStop,
                  icon: OtobanBrowserIconTheme.buildIcon(
                    context,
                    loading
                        ? OtobanBrowserIcon.close
                        : OtobanBrowserIcon.refresh,
                    size: 18,
                  ),
                ),
            ],
          ),
        ),
        if (!showProgressOnTop) progressBar,
      ],
    );
  }
}

/// Suggestion dropdown rendered beneath the toolbar when the omnibox is focused.
class OtobanSuggestionsOverlay extends StatelessWidget {
  const OtobanSuggestionsOverlay({
    super.key,
    required this.suggestions,
    required this.onSelect,
  });

  final List<OtobanSuggestion> suggestions;
  final ValueChanged<OtobanSuggestion> onSelect;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Material(
      elevation: 4,
      color: scheme.surfaceContainerHigh,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: suggestions.length,
          itemBuilder: (BuildContext ctx, int index) {
            final OtobanSuggestion item = suggestions[index];
            final OtobanBrowserIcon icon = switch (item.kind) {
              OtobanSuggestionKind.bookmark => OtobanBrowserIcon.bookmarkOutline,
              OtobanSuggestionKind.history => OtobanBrowserIcon.history,
              OtobanSuggestionKind.search => OtobanBrowserIcon.search,
            };
            return ListTile(
              dense: true,
              leading: OtobanBrowserIconTheme.buildIcon(ctx, icon, size: 18),
              title: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: item.url != null
                  ? Text(
                      item.url.toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : null,
              onTap: () => onSelect(item),
            );
          },
        ),
      ),
    );
  }
}
