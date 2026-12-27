import 'package:flutter/material.dart';

import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/core/widgets/app_overlay.dart';

/// Shows a single-field modal dialog and returns the trimmed value, or null
/// when the user cancels / the field is empty.
///
/// Shared by category rename and language add so the controller lifecycle and
/// button layout live in one place. The dialog owns its controller (a
/// controller disposed right after `showDialog` returns trips "used after
/// disposed" during the exit animation).
Future<String?> showTextInputDialog(
  BuildContext context, {
  required String title,
  String initial = '',
  String? label,
  String? hint,
  String confirmLabel = '确定',
  String cancelLabel = '取消',
  TextInputType? keyboardType,
  int minLines = 1,
  int maxLines = 1,
  bool autofocus = true,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextInputDialog(
      title: title,
      initial: initial,
      label: label,
      hint: hint,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      keyboardType: keyboardType,
      minLines: minLines,
      maxLines: maxLines,
      autofocus: autofocus,
    ),
  );
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.initial,
    required this.label,
    required this.hint,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.keyboardType,
    required this.minLines,
    required this.maxLines,
    required this.autofocus,
  });

  final String title;
  final String initial;
  final String? label;
  final String? hint;
  final String confirmLabel;
  final String cancelLabel;
  final TextInputType? keyboardType;
  final int minLines;
  final int maxLines;
  final bool autofocus;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final singleLine = widget.maxLines == 1;
    final field = TextField(
      controller: _controller,
      autofocus: widget.autofocus,
      keyboardType: widget.keyboardType,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      style: theme.textTheme.bodyMedium,
      decoration: InputDecoration(
        hintText: widget.hint,
        isDense: true,
        // Field chrome (box + fill + focus halo) comes from the active theme.
        contentPadding: singleLine
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 0)
            : const EdgeInsets.symmetric(
                horizontal: Golden.s13,
                vertical: Golden.s13,
              ),
        constraints:
            singleLine ? const BoxConstraints.tightFor(height: 36) : null,
      ),
      onSubmitted: (_) => _submit(),
    );
    return AppDialog(
      title: widget.title,
      width: 460,
      body: widget.label == null
          ? field
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.label!,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                field,
              ],
            ),
      actions: [
        AppDialogAction(
          label: widget.cancelLabel,
          onPressed: () => Navigator.pop(context),
        ),
        AppDialogAction(
          label: widget.confirmLabel,
          primary: true,
          onPressed: _submit,
        ),
      ],
    );
  }
}
