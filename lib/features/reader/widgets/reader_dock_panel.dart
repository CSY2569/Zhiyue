import 'package:flutter/material.dart';

import 'package:rbwa/core/widgets/app_panel.dart';

/// Width of the gutter between a docked reader side panel and the reading
/// area / window edge.
///
/// Each open docked panel occupies its resize width plus `2 × gutter`; the
/// reader page subtracts that from the content minimum so the reading area
/// still gets its minimum content width.
const double readerDockGutter = 8;

/// Chrome for a docked reader side panel (thumbnails / outline / annotations /
/// AI): an 8px gutter around the shared [AppPanel] (16px radius, hairline,
/// panel shadow, rounded clip).
///
/// Only used by the tablet / desktop docked layout. Phone layouts keep their
/// full-surface [OverlayPanel] / full-screen AI panel.
class ReaderDockPanel extends StatelessWidget {
  const ReaderDockPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(readerDockGutter),
      child: AppPanel(child: child),
    );
  }
}
