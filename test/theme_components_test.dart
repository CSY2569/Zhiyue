import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rbwa/core/theme/app_skin.dart';
import 'package:rbwa/core/theme/app_theme.dart';
import 'package:rbwa/core/theme/halo_input_border.dart';
import 'package:rbwa/core/theme/reading_theme.dart';
import 'package:rbwa/core/widgets/search_field.dart';
import 'package:rbwa/features/settings/widgets/settings_widgets.dart';

ThemeData _theme(AppSkin skin, Brightness b) =>
    AppTheme.forSkin(skin, b, palette: readingPaletteFor(ReadingTheme.paper));

Color _expectedHalo(AppSkin skin, Brightness b) {
  if (skin == AppSkin.warm || skin == AppSkin.glass) {
    return SkinColors.of(skin, b).accent.withValues(alpha: 0.28);
  }
  return (b == Brightness.light
          ? const Color(0xFF93B4D4)
          : const Color(0xFF8FB6DF))
      .withValues(alpha: 0.28);
}

void main() {
  for (final skin in AppSkin.values) {
    for (final b in Brightness.values) {
      test('${skin.name}/${b.name}: input + button + segmented themes', () {
        final theme = _theme(skin, b);
        final colors = SkinColors.of(skin, b);
        final input = theme.inputDecorationTheme;
        expect(input.filled, isTrue);
        final spec = SkinSpec.of(skin, b);
        expect(input.fillColor, spec.glass?.shellFallbackFill ?? colors.card);
        expect(input.border, isA<OutlineInputBorder>());
        expect(
          (input.border! as OutlineInputBorder).borderRadius,
          BorderRadius.circular(colors.radiusMedium),
        );
        final focused = input.focusedBorder;
        expect(focused, isA<HaloOutlineInputBorder>());
        final halo = focused! as HaloOutlineInputBorder;
        expect(halo.borderSide.color, colors.accent);
        expect(halo.haloColor, _expectedHalo(skin, b));
        expect(halo.haloWidth, 3);

        final filled = theme.filledButtonTheme.style!.shape!.resolve({});
        expect(filled, isA<StadiumBorder>());
        final outlined = theme.outlinedButtonTheme.style!.shape!.resolve({});
        expect(outlined, isA<StadiumBorder>());
        final chipSide = theme.chipTheme.side;
        expect(chipSide?.color, colors.hairline);
        final chipShape = theme.chipTheme.shape;
        expect(chipShape, isA<RoundedRectangleBorder>());

        final segmented = theme.segmentedButtonTheme.style!;
        expect(segmented.shape!.resolve({}), isA<RoundedRectangleBorder>());
        expect(segmented.backgroundColor!.resolve({WidgetState.selected}),
            colors.accentContainer);
        expect(segmented.backgroundColor!.resolve({}), colors.card);
        expect(segmented.foregroundColor!.resolve({WidgetState.selected}),
            colors.onAccentContainer);
        expect(segmented.minimumSize!.resolve({})?.height, 36);
        expect(segmented.tapTargetSize, MaterialTapTargetSize.shrinkWrap);
      });

      testWidgets('${skin.name}/${b.name}: segmented control is 36 high',
          (tester) async {
        await tester.pumpWidget(MaterialApp(
          theme: _theme(skin, b),
          home: Scaffold(
            body: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 1, label: Text('导航')),
                ButtonSegment(value: 2, label: Text('文件夹')),
                ButtonSegment(value: 3, label: Text('标签')),
              ],
              selected: const {1},
              showSelectedIcon: false,
              onSelectionChanged: (_) {},
            ),
          ),
        ));
        expect(tester.getSize(find.byType(SegmentedButton<int>)).height, 36);
      });
    }
  }

  testWidgets('search field accepts 36 and 40 heights', (tester) async {
    for (final height in [36.0, 40.0]) {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 300,
              child: DebouncedSearchField(
                hint: '搜索',
                height: height,
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      ));
      expect(tester.getSize(find.byType(DebouncedSearchField)).height, height);
      // Typing shows the clear button; neither branch may grow the field.
      await tester.enterText(find.byType(TextField), '量子');
      await tester.pump();
      expect(find.byTooltip('清空'), findsOneWidget);
      expect(tester.getSize(find.byType(DebouncedSearchField)).height, height);
      await tester.tap(find.byTooltip('清空'));
      await tester.pump();
      expect(tester.getSize(find.byType(DebouncedSearchField)).height, height);
    }
  });

  testWidgets('settings field puts its label above a 36 high single line',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SettingsTextField(controller: controller, label: '接口地址'),
      ),
    ));
    expect(find.text('接口地址'), findsOneWidget);
    expect(tester.getSize(find.byType(TextField)).height, 36);
  });

  test('HaloOutlineInputBorder equality includes the halo color and width', () {
    const base = HaloOutlineInputBorder(haloColor: Color(0x11000000));
    const same = HaloOutlineInputBorder(haloColor: Color(0x11000000));
    const otherColor = HaloOutlineInputBorder(haloColor: Color(0x22000000));
    const otherWidth = HaloOutlineInputBorder(
      haloColor: Color(0x11000000),
      haloWidth: 4,
    );

    expect(base, same);
    expect(base.hashCode, same.hashCode);
    expect(base, isNot(otherColor));
    expect(base, isNot(otherWidth));
    // A halo border is not interchangeable with a plain outline border.
    expect(base, isNot(const OutlineInputBorder()));
  });
}
