import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Whether [event] is Enter without Shift: sends the message. Shift+Enter
/// falls through to the field's default newline behavior (FEATURES 8.9).
bool _isEnterWithoutShift(KeyEvent event) =>
    event is KeyDownEvent &&
    event.logicalKey == LogicalKeyboardKey.enter &&
    !HardwareKeyboard.instance.isShiftPressed;

/// Chat input used by both AI surfaces (side panel and floating result card).
/// Enter sends, Shift+Enter inserts a newline (FEATURES 8.9); the card variant
/// additionally shows an explicit send button.
class AiComposerField extends StatefulWidget {
  const AiComposerField({
    super.key,
    required this.hint,
    required this.onSend,
    this.enabled = true,
    this.maxLines = 4,
    this.showSendButton = false,
  });

  final String hint;
  final void Function(String text) onSend;
  final bool enabled;
  final int maxLines;
  final bool showSendButton;

  @override
  State<AiComposerField> createState() => _AiComposerFieldState();
}

class _AiComposerFieldState extends State<AiComposerField> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text.trim();
    if (text.isEmpty || !widget.enabled) return;
    _input.clear();
    widget.onSend(text);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_isEnterWithoutShift(event)) {
      _send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final field = TextField(
      controller: _input,
      minLines: 1,
      maxLines: widget.maxLines,
      enabled: widget.enabled,
      // bodyMedium at 1.25 leading + 6px vertical padding fits a single line
      // in 38px; the minHeight pins the exact spec height while additional
      // lines grow the field naturally.
      style: theme.textTheme.bodyMedium?.copyWith(height: 1.25),
      decoration: InputDecoration(
        hintText: widget.hint,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        constraints: const BoxConstraints(minHeight: 38),
      ),
    );
    // The card variant puts the primary send action in a 38px pill beside
    // the field; the side panel stays Enter-only (showSendButton false).
    Widget result = field;
    if (widget.showSendButton) {
      result = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: field),
          const SizedBox(width: 8),
          SizedBox(
            height: 38,
            child: FilledButton(
              onPressed: widget.enabled ? _send : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                minimumSize: const Size(0, 38),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              child: const Text('发送'),
            ),
          ),
        ],
      );
    }
    return Focus(onKeyEvent: _onKey, child: result);
  }
}
