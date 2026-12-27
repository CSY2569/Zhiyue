import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Search field with a debounced [onChanged] callback (FEATURES 2.7 / 3.5.2).
///
/// The library title filter and the full-text search page used to carry
/// identical controller/timer/clear-button code; this widget owns that
/// lifecycle. Its decoration comes entirely from the theme's
/// `InputDecorationTheme` (boxed, card-filled on every skin); the widget only
/// fixes the field's height (36 by default, 40 on the search page).
class DebouncedSearchField extends StatefulWidget {
  const DebouncedSearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.autofocus = false,
    this.duration = const Duration(milliseconds: 300),
    this.height = 36,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;
  final Duration duration;
  final double height;

  @override
  State<DebouncedSearchField> createState() => _DebouncedSearchFieldState();
}

class _DebouncedSearchFieldState extends State<DebouncedSearchField> {
  final _controller = TextEditingController();
  Timer? _debounce;
  bool _hasText = false;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() => _hasText = value.isNotEmpty);
    _debounce?.cancel();
    _debounce = Timer(widget.duration, () => widget.onChanged(value));
  }

  void _clear() {
    _debounce?.cancel();
    _controller.clear();
    setState(() => _hasText = false);
    widget.onChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: TextField(
        controller: _controller,
        autofocus: widget.autofocus,
        onChanged: _onChanged,
        decoration: InputDecoration(
          hintText: widget.hint,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          prefixIcon: const Icon(LucideIcons.search, size: 20),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 40, minHeight: 32),
          suffixIconConstraints:
              const BoxConstraints(minWidth: 40, minHeight: 32),
          suffixIcon: _hasText
              ? SizedBox(
                  width: 32,
                  height: 32,
                  child: IconButton(
                    icon: const Icon(LucideIcons.x, size: 20),
                    tooltip: '清空',
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints:
                        const BoxConstraints.tightFor(width: 32, height: 32),
                    onPressed: _clear,
                  ),
                )
              : null,
        ),
      ),
    );
  }
}
