import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/glass_effects_controller.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/app_glass_surface.dart';
import 'package:rbwa/data/repositories/settings_repository.dart';

import 'helpers/fake_settings.dart';

ThemeData _glassTheme({bool effects = true}) => AppTheme.forSkin(
      AppSkin.glass,
      Brightness.light,
      palette: ReadingPalette.paper,
      glassEffects: effects,
    );

Widget _surface(ThemeData theme, Widget body) => MaterialApp(
      theme: theme,
      home: Scaffold(body: body),
    );

void main() {
  test('glass skin has the WenKai title face and transparent scaffold', () {
    final theme = _glassTheme();
    expect(theme.textTheme.titleLarge?.fontFamily, 'ZhiYueKai');
    expect(theme.textTheme.titleMedium?.fontFamily, 'ZhiYueKai');
    expect(theme.textTheme.titleSmall?.fontFamily, 'ZhiYueKai');
    expect(theme.textTheme.titleLarge?.fontWeight, FontWeight.w400);
    expect(theme.scaffoldBackgroundColor, Colors.transparent);
    final spec = theme.extension<SkinSpec>()!;
    expect(spec.title.family, 'ZhiYueKai');
    expect(spec.glass!.shellBlurSigma, 24);
    final plain = AppTheme.forSkin(AppSkin.graphite, Brightness.light,
        palette: ReadingPalette.paper);
    expect(plain.textTheme.titleMedium?.fontFamily, isNot('ZhiYueKai'));
    expect(plain.scaffoldBackgroundColor, isNot(Colors.transparent));
    expect(plain.extension<SkinSpec>()!.glass, isNull);
  });

  test('glass effect preference hydrates, defaults true and persists', () async {
    final settings = FakeSettings({'glass_effects': 'false'});
    final c = ProviderContainer(overrides: [
      settingsRepositoryProvider.overrideWithValue(settings),
    ]);
    addTearDown(c.dispose);
    expect(c.read(glassEffectsProvider), isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(c.read(glassEffectsProvider), isFalse);
    await c.read(glassEffectsProvider.notifier).set(true);
    expect(settings.writes['glass_effects'], 'true');
    expect(c.read(glassEffectsProvider), isTrue);
  });

  testWidgets('glass surface blurs shell (when enabled) but never cards',
      (tester) async {
    await tester.pumpWidget(_surface(
      _glassTheme(),
      const AppGlassSurface(layer: AppGlassLayer.shell, child: Text('shell')),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsOneWidget);

    await tester.pumpWidget(_surface(
      _glassTheme(),
      const AppGlassSurface(layer: AppGlassLayer.card, child: Text('card')),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);

    await tester.pumpWidget(_surface(
      _glassTheme(effects: false),
      const AppGlassSurface(layer: AppGlassLayer.shell, child: Text('off')),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('glass surface falls back to a flat plane on opaque skins',
      (tester) async {
    final theme = AppTheme.forSkin(AppSkin.editorial, Brightness.light,
        palette: ReadingPalette.paper);
    await tester.pumpWidget(_surface(theme,
        const AppGlassSurface(child: Text('flat'))));
    expect(find.text('flat'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('backdrop paints the aura only on the glass skin', (tester) async {
    await tester.pumpWidget(_surface(
      _glassTheme(),
      const AppBackdrop(child: Text('child')),
    ));
    expect(find.text('child'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).gradient is RadialGradient),
      findsNWidgets(2),
    );

    final plain = AppTheme.forSkin(AppSkin.editorial, Brightness.light,
        palette: ReadingPalette.paper);
    await tester.pumpWidget(_surface(
      plain,
      const AppBackdrop(child: Text('child')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('child'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).gradient is RadialGradient),
      findsNothing,
    );
  });
}
