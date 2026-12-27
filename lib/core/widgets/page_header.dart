import 'package:flutter/material.dart';

import 'package:rbwa/core/widgets/nav_pill_button.dart';

/// In-page title block for the secondary pages.
///
/// The title uses the skin's headline face; the only icon allowed beside it is
/// the current page's own selected pill, which remains an interactive (no-op)
/// button so it shares the home pills' hover, pressed and focus behavior.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.currentIcon,
    this.currentIconTooltip,
    this.trailing,
  }) : assert(currentIcon == null || trailing == null);

  final String title;
  final String? subtitle;
  final IconData? currentIcon;
  final String? currentIconTooltip;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall?.copyWith(height: 1.1),
            ),
            if (currentIcon != null)
              NavPillButton(
                icon: currentIcon,
                tooltip: currentIconTooltip ?? title,
                selected: true,
                onPressed: () {},
              ),
            ?trailing,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
