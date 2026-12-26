import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/layout_metrics.dart';
import 'package:rbwa/features/library/widgets/book_tile.dart';
import 'package:rbwa/features/library/widgets/library_filter_bar.dart';
import 'package:rbwa/src/rust/models/book.dart';


void main() {
  group('shelf card is a card', () {
    testWidgets('unified card chrome around the cover', (tester) async {
      final book = Book(
        id: 1,
        title: '算法设计',
        originalPath: '/a.pdf',
        storedPath: '/a.pdf',
        fileType: BookType.pdf,
        pageCount: 575,
        coverPath: null,
        favorite: false,
        categoryId: null,
        lastOpenedAt: '2026-06-29 12:00:00',
        importedAt: 'now',
      );
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 184,
                height: Golden.cellHeightFor(184),
                child: BookTile(
                  book: book,
                  enableDrag: false,
                  onTap: () {},
                  onToggleFavorite: () {},
                  onAssignCategory: () {},
                  onDelete: () {},
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      // Every skin draws the same card: card-coloured fill, hairline border
      // and padding, not a Material Card.
      expect(find.byType(Card), findsNothing);
      expect(find.byKey(const Key('book-card')), findsOneWidget);
      expect(find.byKey(const Key('book-bare-cover')), findsNothing);
      expect(find.byKey(const Key('book-flat-border')), findsNothing);
      // Card titles are content, not display headings: all skins keep them
      // in the body sans (the old serif-italic treatment is gone).
      final title = tester.widget<Text>(find.text('算法设计'));
      expect(title.style?.fontStyle, isNot(FontStyle.italic));
      expect(title.style?.fontFamily, isNot('ZhiYueSerif'));
      // Meta line carries the date and the page count.
      expect(find.textContaining('26/06/29'), findsOneWidget);
      expect(find.textContaining('575 页'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('filter bar', () {
    testWidgets('renders the file-type segmented filter', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(12),
              child: LibraryFilterBar(),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      // The top bar is the file-type axis; the view axis lives in the rail.
      for (final label in ['全部格式', 'PDF', '图片']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(tester.takeException(), isNull);
    });
  });
}
