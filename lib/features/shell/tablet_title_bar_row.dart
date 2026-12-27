import 'package:flutter/material.dart';

/// Touch title-bar content shared by the tablet shell and the tablet reader.
///
/// It paints no background and no safe-area padding: the shell wraps it in a
/// surface container, while the reader's `TabletReaderChrome` wraps it in a
/// glass shell with its own top padding. The 48dp side slots keep the title
/// centered when only one side has an action.
class TabletTitleBarRow extends StatelessWidget {
  const TabletTitleBarRow({
    super.key,
    required this.title,
    this.leading,
    this.trailing,
  });

  final String title;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          SizedBox(
            width: 48,
            child: Align(alignment: Alignment.center, child: leading),
          ),
          Expanded(
            child: Center(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
            ),
          ),
          SizedBox(
            width: 48,
            child: Align(alignment: Alignment.center, child: trailing),
          ),
        ],
      ),
    );
  }
}
