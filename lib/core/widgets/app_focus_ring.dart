import 'package:flutter/material.dart';

/// Draws a keyboard-focus ring over [child] without changing layout.
///
/// The wrapper's [Focus] node cannot request focus itself; it only listens so
/// that any focusable descendant (a button, an ink well) lights the ring.
/// The ring is laid over the child by a [Stack] and ignores pointers, so the
/// wrapped control keeps its size, hit testing and semantics.
class AppFocusRing extends StatefulWidget {
  const AppFocusRing({
    super.key,
    required this.child,
    required this.borderRadius,
  });

  final Widget child;
  final BorderRadius borderRadius;

  @override
  State<AppFocusRing> createState() => _AppFocusRingState();
}

class _AppFocusRingState extends State<AppFocusRing> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (focused != _focused) {
          setState(() => _focused = focused);
        }
      },
      child: Stack(
        children: [
          widget.child,
          if (_focused)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const Key('focus-ring'),
                  decoration: BoxDecoration(
                    borderRadius: widget.borderRadius,
                    border: Border.all(color: color, width: 1.5),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
