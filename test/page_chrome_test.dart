import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:rbwa/core/widgets/page_header.dart';
import 'package:rbwa/app.dart';
import 'package:rbwa/router/app_router.dart';

import 'package:rbwa/data/repositories/ai_repository.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';
import 'package:rbwa/data/repositories/translation_repository.dart';

import 'helpers/fake_ai_repo.dart';
import 'helpers/fake_settings.dart';
import 'helpers/fake_translation_repo.dart';
import 'helpers/widget_harness.dart';

void main() {
  testWidgets('secondary page headers carry only their own icon', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        aiRepositoryProvider.overrideWithValue(FakeAiRepo()),
        settingsRepositoryProvider.overrideWithValue(FakeSettings()),
        translationRepositoryProvider
            .overrideWithValue(FakeTranslationRepo()),
        seededViewer(const ViewerState(loading: false, error: null)),
      ],
      child: const RbwaApp(),
    ));
    await tester.pump();

    Future<void> go(String path) async {
      appRouter.go(path);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
    }

    await go('/ai-chat');
    expect(find.byType(PageHeader), findsOneWidget);
    expect(find.text('AI 对话'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.byIcon(LucideIcons.sparkles),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('返回书库'), findsOneWidget);

    await go('/search');
    expect(find.byType(PageHeader), findsOneWidget);
    expect(find.text('全文搜索'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.byIcon(LucideIcons.search),
      ),
      findsOneWidget,
    );

    await go('/settings');
    expect(find.byType(PageHeader), findsOneWidget);
    expect(find.text('设置'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.byIcon(LucideIcons.sparkles),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.byIcon(LucideIcons.search),
      ),
      findsNothing,
    );
    expect(find.text('智阅'), findsOneWidget);
  });
}
