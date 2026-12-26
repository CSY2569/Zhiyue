import 'package:flutter/material.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/widgets/app_focus_ring.dart';

/// Shared navigation pill used by the home title row and the secondary page
/// headers (36 high, 10 radius, 20px icon).
///
/// The selected state uses the skin's `accentContainer`/`onAccentContainer`
/// color roles; the resting state is the card color with a hairline border.
/// Interactive pills show the shared theme hover/pressed overlays and an
/// [AppFocusRing]; pass a null [onPressed] for a purely informational marker.
class NavPillButton extends StatefulWidget {
  const NavPillButton({
    super.key,
    this.label,
    this.icon,
    this.onPressed,
    this.tooltip,
    this.selected = false,
    this.emphasizeTitle = false,
    this.semanticLabel,
  }) : assert(label != null || icon != null);

  final String? label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool selected;

  /// Uses the skin's title face at 20 for the home 「我的书库」 button.
  final bool emphasizeTitle;
  final String? semanticLabel;

  @override
  State<NavPillButton> createState() => _NavPillButtonState();
}

class _NavPillButtonState extends State<NavPillButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final spec = theme.extension<SkinSpec>();
    final radius = BorderRadius.circular(spec?.radiusMedium ?? 10);
    final interactive = widget.onPressed != null;
    final background = widget.selected
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final foreground =
        widget.selected ? scheme.onPrimaryContainer : scheme.onSurface;
    final borderColor = widget.selected
        ? scheme.primaryContainer
        : (interactive && _hovered ? scheme.primary : scheme.outlineVariant);
    final style = (widget.emphasizeTitle
            ? theme.textTheme.titleLarge?.copyWith(fontSize: 20, height: 1.0)
            : theme.textTheme.labelLarge)
        ?.copyWith(color: foreground);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.icon != null) Icon(widget.icon, size: 20, color: foreground),
        if (widget.label != null) ...[
          if (widget.icon != null) const SizedBox(width: 6),
          Text(widget.label!, maxLines: 1, style: style),
        ],
      ],
    );
    Widget touchable = Padding(
      padding: widget.label != null
          ? const EdgeInsets.symmetric(horizontal: 12)
          : EdgeInsets.zero,
      child: Center(widthFactor: 1, child: content),
    );
    if (interactive) {
      touchable = Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onPressed,
          onHover: (v) => setState(() => _hovered = v),
          child: touchable,
        ),
      );
    }
    final pill = AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOut,
      height: 36,
      width: widget.label == null ? 36 : null,
      decoration: BoxDecoration(
        color: background,
        borderRadius: radius,
        border: Border.all(color: borderColor),
      ),
      child: touchable,
    );
    final message = widget.tooltip ?? widget.label ?? widget.semanticLabel;
    // Icon-only markers without any message must not create an empty Tooltip.
    final labelled =
        message == null || message.isEmpty
            ? pill
            : Tooltip(message: message, child: pill);
    final semantic = Semantics(
      button: interactive,
      selected: widget.selected,
      label: widget.semanticLabel ?? widget.tooltip,
      child: labelled,
    );
    return interactive
        ? AppFocusRing(borderRadius: radius, child: semantic)
        : semantic;
  }
}
