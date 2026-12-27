import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/app.dart';
import 'package:rbwa/core/widgets/page_header.dart';
import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/data/repositories/translation_repository.dart';
import 'package:rbwa/features/shell/app_title_bar.dart';
import 'package:rbwa/router/app_router.dart';

import 'helpers/fake_ai_repo.dart';
import 'helpers/fake_settings.dart';
import 'helpers/fake_translation_repo.dart';
import 'helpers/widget_harness.dart';

void main() {
  testWidgets('settings keeps only the shell title-bar back affordance',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        aiRepositoryProvider.overrideWithValue(FakeAiRepo()),
        translationRepositoryProvider
            .overrideWithValue(FakeTranslationRepo()),
        settingsRepositoryProvider.overrideWithValue(FakeSettings()),
        seededViewer(const ViewerState(loading: false, error: null)),
      ],
      child: const RbwaApp(),
    ));
    await tester.pump();
    appRouter.go('/settings');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    // The shell title bar carries only the app name and the single back
    // button; the page owns its own heading and must not stack a second
    // AppBar/back arrow below it.
    expect(find.byType(AppTitleBar), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(PageHeader), findsOneWidget);
    expect(find.byTooltip('返回书库'), findsOneWidget);
    expect(find.byIcon(LucideIcons.arrowLeft), findsOneWidget);
    expect(find.text('智阅'), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
