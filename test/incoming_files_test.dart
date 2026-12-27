import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/app.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/platform/desktop/desktop_host.dart';
import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/src/rust/models/book.dart';

import 'helpers/fake_settings.dart';
import 'helpers/widget_harness.dart';

/// A host that hands the app files once they have been queued for delivery.
class _IncomingHost extends DesktopPlatformHost {
  List<String> incoming = const [];
  int takeCalls = 0;

  @override
  Future<List<String>> takeIncomingFiles() async {
    takeCalls++;
    final result = incoming;
    incoming = const [];
    return result;
  }
}

/// Library notifier that records incoming batches instead of touching Rust.
class _RecordingBooks extends LibraryBooksNotifier {
  static final batches = <List<String>>[];

  @override
  Future<List<Book>> build() async => const [];

  @override
  Future<ImportSummary> importFiles(List<String> paths) async {
    batches.add(List.of(paths));
    return ImportSummary(
      imported: paths.length,
      alreadyExisted: 0,
      failed: 0,
    );
  }
}

void main() {
  testWidgets('a resumed app imports files delivered while it was running', (
    tester,
  ) async {
    _RecordingBooks.batches.clear();
    final host = _IncomingHost();
    PlatformHost.install(host);
    addTearDown(() => PlatformHost.install(const DesktopPlatformHost()));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          seededViewer(const ViewerState(loading: false, error: null)),
          libraryBooksProvider.overrideWith(_RecordingBooks.new),
          settingsRepositoryProvider.overrideWithValue(FakeSettings()),
        ],
        child: const RbwaApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_RecordingBooks.batches, isEmpty);
    final callsBefore = host.takeCalls;

    // A file manager sends ACTION_VIEW while our activity is paused; the new
    // intent is copied to the native pending list before the app resumes.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    host.incoming = ['/incoming/shared.pdf'];
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(host.takeCalls, callsBefore + 1);
    expect(_RecordingBooks.batches, [
      ['/incoming/shared.pdf'],
    ]);
  });
}
