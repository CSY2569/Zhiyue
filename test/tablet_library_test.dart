import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/app.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/features/library/providers/library_providers.dart';
import 'package:rbwa/features/library/widgets/category_rail.dart';
import 'package:rbwa/features/shell/app_title_bar.dart';
import 'package:rbwa/platform/platform_host.dart';
import 'package:rbwa/src/rust/models/book.dart';

import 'helpers/fake_settings.dart';
import 'helpers/widget_harness.dart';

class _TouchHost extends PlatformHost {
  const _TouchHost();

  @override
  bool get touch => true;
}

class _MouseHost extends PlatformHost {
  const _MouseHost();

  @override
  bool get touch => false;
}

class _EmptyBooks extends LibraryBooksNotifier {
  @override
  Future<List<Book>> build() async => const [];
}

void main() {
  tearDown(() => PlatformHost.install(const _MouseHost()));

  testWidgets('tablet library opens a floating category drawer from its title bar',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    PlatformHost.install(const _TouchHost());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          seededViewer(const ViewerState(loading: false, error: null)),
          settingsRepositoryProvider.overrideWithValue(FakeSettings()),
          libraryBooksProvider.overrideWith(_EmptyBooks.new),
        ],
        child: const RbwaApp(),
      ),
    );
    await tester.pumpAndSettle();

    // The tablet library now has the shell title bar and no docked rail.
    expect(find.byType(AppTitleBar), findsOneWidget);
    expect(find.byTooltip('书库分类'), findsOneWidget);
    expect(find.byType(CategoryRail), findsNothing);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).last);
    expect(scaffold.drawerEnableOpenDragGesture, isFalse);

    await tester.tap(find.byTooltip('书库分类'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(Drawer),
        matching: find.byType(CategoryRail),
      ),
      findsOneWidget,
    );
    expect(find.text('最近使用'), findsOneWidget);

    // Selecting a filter closes the rail and shows the filtered shelf.
    await tester.tap(find.text('最近使用'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppTitleBar)),
    );
    expect(container.read(libraryFilterProvider).view, isNotNull);
    expect(find.byType(CategoryRail), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
