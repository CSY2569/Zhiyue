import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/core/widgets/app_overlay.dart';
import 'package:rbwa/features/ai/providers/ai_provider.dart';
import 'package:rbwa/features/annotation/providers/select_ai_popup_provider.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/features/annotation/widgets/floating_toolbar.dart'
    show selectionToolbarHeightProvider;
import 'package:rbwa/src/rust/models/ai.dart' show AiActionType;

/// Clearance fallbacks: the toolbar publishes its measured height (see
/// [selectionToolbarHeightProvider]); 56 is the conservative estimate used
/// until the bar has been laid out once. The card is one row of compact
/// buttons, estimated at 56 for the "fits below" check.
const double _kToolbarBand = 56;
const double _kCardHeight = 56;

/// Compact translate/explain card shown shortly after a selection commits
/// (ROADMAP T10, opt-in via 设置 → 阅读器). Mounts beside the mark toolbar
/// in the same overlay portal; the full answer is handled by the existing
/// AI result card, so this widget only triggers the action.
class SelectionAiPopup extends ConsumerWidget {
  const SelectionAiPopup({super.key, this.bookId, this.bookTitle});

  final int? bookId;
  final String? bookTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final popup = ref.watch(selectAiPopupProvider);
    final anchor = popup.anchor;
    if (!popup.visible || anchor == null) return const SizedBox.shrink();
    // The toolbar flips below against its FIRST-line anchor, not the popup's
    // last-line anchor -- multi-line selections near the top differ, so the
    // clearance check must use the same anchor the toolbar lays out with.
    final toolbarAnchor =
        ref.watch(selectionProvider.select((s) => s.toolbarAnchor));
    final toolbarHeight =
        ref.watch(selectionToolbarHeightProvider) ?? _kToolbarBand;
    return LayoutBuilder(builder: (context, constraints) {
      final screen = Size(constraints.maxWidth, constraints.maxHeight);
      // The mark toolbar prefers the band ABOVE the selection and flips
      // BELOW it near the top edge; this card lives BELOW the selection.
      // Showing it whenever those bands intersect covered the toolbar (the
      // spec's "never obscure the toolbar" acceptance). So only show when
      // the toolbar has room above AND the card fits below -- near either
      // edge the card yields to the toolbar, whose own translate/explain
      // buttons are the same accelerator.
      final toolbarAbove =
          toolbarAnchor != null && toolbarAnchor.top - 8 - toolbarHeight >= 8;
      final fitsBelow = anchor.bottom + 8 + _kCardHeight <= screen.height - 12;
      if (!toolbarAbove || !fitsBelow) return const SizedBox.shrink();
      final card = Material(
        // Same panel visual language as the mark toolbar and result card
        // (overlay fill, hairline border, 18dp radius): the two live side
        // by side right after a selection.
        color: appOverlayColor(context),
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Golden.radiusPanel),
          side: BorderSide(color: appOverlayBorder(context)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PopupButton(
                icon: LucideIcons.languages,
                label: '翻译',
                onTap: () => _aiAction(ref, AiActionType.translate),
              ),
              _PopupButton(
                icon: LucideIcons.lightbulb,
                label: '解释',
                onTap: () => _aiAction(ref, AiActionType.explain),
              ),
              IconButton(
                icon: const Icon(LucideIcons.x, size: 16),
                tooltip: '关闭',
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    ref.read(selectAiPopupProvider.notifier).dismiss(),
              ),
            ],
          ),
        ),
      );
      return CustomSingleChildLayout(
        delegate: _PopupLayout(anchor: anchor, screen: screen),
        child: IntrinsicWidth(child: card),
      );
    });
  }

  /// Same path as the toolbar's AI buttons, but clears the selection FIRST
  /// so the popup and toolbar dismiss immediately; startAction already holds
  /// the text and never reads the selection provider.
  void _aiAction(WidgetRef ref, AiActionType action) {
    final sel = ref.read(selectionProvider).selection;
    if (sel == null) return;
    ref.read(selectionProvider.notifier).clear();
    unawaited(ref.read(aiProvider.notifier).startAction(
          action,
          sel.text,
          bookId: bookId,
          bookTitle: bookTitle,
        ));
  }
}

class _PopupButton extends StatelessWidget {
  const _PopupButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
    );
  }
}

/// Below the selection's last line, clamped into the viewport. The caller
/// already guarantees there is room below and that the toolbar sits above
/// (see the visibility gate in [SelectionAiPopup.build]).
class _PopupLayout extends SingleChildLayoutDelegate {
  _PopupLayout({required this.anchor, required this.screen});

  final Rect anchor;
  final Size screen;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    const gap = 8.0;
    const margin = 12.0;
    var dx = anchor.center.dx - childSize.width / 2;
    dx = dx.clamp(
        margin, math.max(margin, screen.width - childSize.width - margin));
    var dy = anchor.bottom + gap;
    dy = dy.clamp(
        margin, math.max(margin, screen.height - childSize.height - margin));
    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(_PopupLayout old) =>
      old.anchor != anchor || old.screen != screen;
}
