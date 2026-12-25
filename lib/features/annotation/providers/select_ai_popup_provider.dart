import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/features/annotation/models/selection.dart';
import 'package:rbwa/features/annotation/providers/selection_provider.dart';
import 'package:rbwa/features/reader/providers/select_ai_popup_settings.dart';
import 'package:rbwa/platform/platform_host.dart';

/// Visibility + anchor of the select-to-AI quick card (ROADMAP T10).
class SelectAiPopupState {
  const SelectAiPopupState({this.visible = false, this.anchor});
  final bool visible;
  final Rect? anchor;
}

/// Shows the quick card 300ms after a selection commits. Any drag, clear,
/// note/composer open or setting flip cancels/hides it. Touch platforms are
/// excluded this round (ROADMAP Q5: their selection UX differs).
class SelectAiPopup extends Notifier<SelectAiPopupState> {
  static const _delay = Duration(milliseconds: 300);
  Timer? _timer;
  Selection? _lastSel;
  Selection? _dismissedFor;

  @override
  SelectAiPopupState build() {
    ref.onDispose(() => _timer?.cancel());
    ref.listen(selectionProvider, (prev, next) => _sync(next));
    ref.listen(selectAiPopupEnabledProvider, (prev, next) {
      if (!next) {
        _hide();
      } else {
        _sync(ref.read(selectionProvider));
      }
    });
    // Process the state we were born into: the overlay mounts this provider
    // lazily (first selection commit), and ref.listen does not replay the
    // current value -- without this the first selection would be missed.
    _sync(ref.read(selectionProvider));
    return const SelectAiPopupState();
  }

  void _sync(SelectionUiState s) {
    final committed = s.selection != null &&
        s.toolbarAnchor != null &&
        s.aiPopupAnchor != null &&
        s.noteTargetId == null &&
        s.composerPos == null;
    if (!committed ||
        !ref.read(selectAiPopupEnabledProvider) ||
        PlatformHost.current.touch) {
      _timer?.cancel();
      _timer = null;
      _lastSel = null;
      if (s.selection == null) _dismissedFor = null;
      // stateOrNull: _sync also runs inside build() (initial replay), where
      // the plain state getter throws before the notifier is initialized.
      if (stateOrNull?.visible ?? false) state = const SelectAiPopupState();
      return;
    }
    if (identical(_dismissedFor, s.selection)) return;
    if (identical(_lastSel, s.selection)) {
      // Same selection re-committed (layout change): refresh the anchor only.
      if (stateOrNull?.visible ?? false) {
        state = SelectAiPopupState(visible: true, anchor: s.aiPopupAnchor);
      }
      return;
    }
    _lastSel = s.selection;
    _timer?.cancel();
    final anchor = s.aiPopupAnchor;
    _timer = Timer(_delay, () {
      _timer = null;
      state = SelectAiPopupState(visible: true, anchor: anchor);
    });
  }

  /// Hide for the current selection's lifetime (the card's × button); a
  /// cleared or new selection resets it.
  void dismiss() {
    _dismissedFor = ref.read(selectionProvider).selection;
    _hide();
  }

  void _hide() {
    _timer?.cancel();
    _timer = null;
    _lastSel = null; // re-enable must re-arm for the current selection
    if (stateOrNull?.visible ?? false) state = const SelectAiPopupState();
  }
}

/// Riverpod provider for the select-to-AI popup state.
final selectAiPopupProvider =
    NotifierProvider<SelectAiPopup, SelectAiPopupState>(SelectAiPopup.new);
