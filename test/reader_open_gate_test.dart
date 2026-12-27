import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/data/repositories/library_repository.dart';
import 'package:rbwa/data/repositories/reader_repository.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/reader/reader_page.dart';
import 'package:rbwa/src/rust/api.dart' as rust;
import 'package:rbwa/src/rust/models/book.dart';

import 'helpers/display_calibration.dart';
import 'helpers/fake_ai_repo.dart';
import 'helpers/fake_library_repo.dart';
import 'helpers/fake_reader_repo.dart';
import 'helpers/fake_settings.dart';
import 'helpers/widget_harness.dart';

/// A viewer that starts with the previous reader's loaded state and holds the
/// new open until the test releases it.
class _GatedOpenViewer extends ViewerNotifier {
  _GatedOpenViewer(super.ref, this.book) {
    state = ViewerState(
      book: book,
      pageCount: 4,
      zoom: 1.2,
      loading: false,
    );
  }

  final Book book;
  final openGate = Completer<void>();
  int openCalls = 0;

  @override
  Future<void> openBook(int bookId, {int? jumpPage}) async {
    openCalls++;
    state = state.copyWith(loading: true);
    await openGate.future;
    state = ViewerState(
      book: book,
      pageCount: 4,
      zoom: 1.2,
      loading: false,
    );
  }
}

/// Reader fake that records which pages the reader tries to render.
class _RecordingReader extends FakeReaderRepository {
  final renderedPages = <int>[];

  @override
  Future<rust.PageRenderResult> renderPage(
    int bookId,
    int page,
    double zoom,
    double dpiScale,
  ) async {
    renderedPages.add(page);
    return super.renderPage(bookId, page, zoom, dpiScale);
  }

  @override
  Future<void> closeBook(String storedPath) async {}
}

void main() {
  testWidgets('the reader renders no pages before its own open starts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final book = testBook(pageCount: 4);
    final reader = _RecordingReader();
    late _GatedOpenViewer viewer;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          viewerProvider.overrideWith((ref) {
            viewer = _GatedOpenViewer(ref, book);
            return viewer;
          }),
          readerRepositoryProvider.overrideWithValue(reader),
          libraryRepositoryProvider.overrideWithValue(
            FakeLibraryRepository(book: book),
          ),
          settingsRepositoryProvider.overrideWithValue(FakeSettings()),
          aiRepositoryProvider.overrideWithValue(FakeAiRepo()),
          seededDisplayCalibration(k: 1.0),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const ReaderPage(bookId: 1),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    expect(viewer.openCalls, 1);
    expect(
      reader.renderedPages,
      isEmpty,
      reason: 'the old reader state must not trigger page renders before '
          'this reader has opened its document',
    );

    viewer.openGate.complete();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    expect(reader.renderedPages, isNotEmpty);
    expect(tester.takeException(), isNull);
  });
}
