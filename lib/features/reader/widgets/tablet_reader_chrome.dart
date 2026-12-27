import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';
import 'package:rbwa/features/reader/widgets/reader_zoom_sheet.dart';
import 'package:rbwa/features/reader/widgets/reader_toolbar.dart';
import 'package:rbwa/features/shell/tablet_title_bar_row.dart';

/// Tablet reading chrome: a 44dp desktop-style title bar above the shared
/// single-row [ReaderToolbar], wrapped in one glass/chrome surface.
///
/// The reader page decides whether this chrome floats (auto-hide on) or is
/// docked above the page (auto-hide off). The surface includes the top safe
/// area so the bar can extend to the top of the screen when overlaying.
class TabletReaderChrome extends ConsumerWidget {
  const TabletReaderChrome({
    super.key,
    required this.onBack,
    this.onHide,
    this.showHide = false,
  });

  final VoidCallback onBack;
  final VoidCallback? onHide;
  final bool showHide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final spec = theme.extension<SkinSpec>();
    final glass = spec?.glass;
    final line =
        glass?.shellBorder ?? spec?.hairline ?? theme.colorScheme.outlineVariant;
    final bookTitle = ref
        .watch(viewerProvider.select((s) => s.book?.title))
        ?.trim();
    final title =
        (bookTitle == null || bookTitle.isEmpty) ? '阅读器' : bookTitle;

    final titleBar = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: line)),
      ),
      child: TabletTitleBarRow(
        title: title,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft, size: 20),
          tooltip: '返回书库',
          onPressed: onBack,
        ),
        trailing: showHide
            ? IconButton(
                icon: const Icon(LucideIcons.chevronDown, size: 20),
                tooltip: '收起界面',
                onPressed: onHide,
              )
            : null,
      ),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
          child: titleBar,
        ),
        ReaderToolbar(
          overlay: true,
          onZoomTap: () => showReaderZoomSheet(context),
        ),
      ],
    );

    return AppGlassSurface(
      key: const Key('tablet-reader-chrome'),
      layer: AppGlassLayer.shell,
      radius: 0,
      blur: true,
      border: false,
      shadow: false,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: line)),
        ),
        child: content,
      ),
    );
  }
}
