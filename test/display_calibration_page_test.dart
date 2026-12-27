import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/features/settings/widgets/display_calibration_page.dart';
import 'package:rbwa/features/settings/widgets/display_calibration_row.dart';
import 'package:rbwa/platform/display_metrics.dart';

import 'helpers/display_calibration.dart';

const _display = MonitorMetrics(
  id: 'test-display',
  label: 'Test Display',
  logicalWidth: 2560,
  logicalHeight: 1440,
  physicalWidthMm: 600,
  physicalHeightMm: 340,
);

const _referenceLine = Key('a4-reference-line');
const _saveError = '校准未能保存，请重试';

/// The launcher route the calibration page is pushed from, so the tests can
/// observe that saving/cancelling returns to the settings page.
class _CalibrationLauncher extends StatelessWidget {
  const _CalibrationLauncher();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const DisplayCalibrationPage(),
            ),
          ),
          child: const Text('open calibration'),
        ),
      ),
    );
  }
}

void _useDesktopView(
  WidgetTester tester, {
  double width = 1200,
  double height = 900,
}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _openCalibration(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: _CalibrationLauncher()),
    ),
  );
  await tester.tap(find.text('open calibration'));
  await tester.pumpAndSettle();
}

ProviderContainer _calibrationContainer({
  required FakeMonitorMetricsSource source,
  required FakeDisplayCalibrationStore store,
}) {
  final container = ProviderContainer(
    overrides: [
      monitorMetricsSourceProvider.overrideWithValue(source),
      displayCalibrationStoreProvider.overrideWithValue(store),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Future<ProviderContainer> _pumpRow(
  WidgetTester tester,
  DisplayCalibrationState state,
) async {
  final container = ProviderContainer(
    overrides: [
      displayCalibrationProvider.overrideWith(
        (ref) => DisplayCalibrationController.seeded(state),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: DisplayCalibrationRow())),
    ),
  );
  return container;
}

void _setWindowManagerHandler(
  Future<Object?> Function(MethodCall call) handler,
) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('window_manager'), handler);
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('window_manager'), null),
  );
}

void main() {
  testWidgets('A4 reference line uses 210 mm at the current PPI and adjusts', (
    tester,
  ) async {
    _useDesktopView(tester);
    final container = ProviderContainer(
      overrides: [seededDisplayCalibration(k: 1.0)],
    );
    addTearDown(container.dispose);

    await _openCalibration(tester, container);

    final line = find.byKey(_referenceLine);
    final before = tester.getSize(line).width;
    expect(before, closeTo(210 / 25.4 * 72, 0.1));

    await tester.tap(find.byKey(const Key('calibration-wider')));
    await tester.pump();
    final wider = tester.getSize(line).width;
    expect(wider, closeTo(before * 1.005, 0.1));

    await tester.tap(find.byKey(const Key('calibration-narrower')));
    await tester.pump();
    expect(tester.getSize(line).width, closeTo(wider * 0.995, 0.1));

    await tester.tap(find.byKey(const Key('calibration-auto')));
    await tester.pump();
    expect(tester.getSize(line).width, closeTo(before, 0.1));

    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.min.isFinite, isTrue);
    expect(slider.max.isFinite, isTrue);
    expect(slider.min, lessThan(1.0));
    expect(slider.max, greaterThan(1.0));
    slider.onChanged!(1.2);
    await tester.pump();
    expect(tester.getSize(line).width, closeTo(before * 1.2, 0.1));

    await tester.tap(find.byKey(const Key('calibration-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('open calibration'), findsOneWidget);
    expect(container.read(displayCalibrationProvider).manualOverride, isFalse);
    expect(container.read(displayCalibrationProvider).multiplier, 1.0);
  });

  testWidgets('saving a manual multiplier persists it and pops the page', (
    tester,
  ) async {
    _useDesktopView(tester);
    final source = FakeMonitorMetricsSource(_display);
    final store = FakeDisplayCalibrationStore();
    final container = _calibrationContainer(source: source, store: store);
    await container.read(displayCalibrationProvider.notifier).initialize();

    await _openCalibration(tester, container);
    final before = tester.getSize(find.byKey(_referenceLine)).width;
    await tester.tap(find.byKey(const Key('calibration-wider')));
    await tester.pump();
    expect(
      tester.getSize(find.byKey(_referenceLine)).width,
      closeTo(before * 1.005, 0.1),
    );

    await tester.tap(find.byKey(const Key('calibration-save')));
    await tester.pumpAndSettle();

    expect(find.text('open calibration'), findsOneWidget);
    expect(find.byKey(const Key('calibration-save')), findsNothing);
    expect(container.read(displayCalibrationProvider).manualOverride, isTrue);
    expect(
      container.read(displayCalibrationProvider).multiplier,
      closeTo(1.005, 1e-9),
    );
    expect(store.overrides['test-display'], closeTo(1.005, 1e-9));
    expect(store.saves, 1);

    // Re-open the page and restore automatic calibration.
    await tester.tap(find.text('open calibration'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('calibration-auto')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('calibration-save')));
    await tester.pumpAndSettle();

    expect(find.text('open calibration'), findsOneWidget);
    expect(find.byKey(const Key('calibration-save')), findsNothing);
    expect(container.read(displayCalibrationProvider).manualOverride, isFalse);
    expect(container.read(displayCalibrationProvider).multiplier, 1.0);
    expect(store.overrides.containsKey('test-display'), isFalse);
    expect(store.saves, 2);
  });

  testWidgets('cancel and back discard adjustments without writing', (
    tester,
  ) async {
    _useDesktopView(tester);
    final source = FakeMonitorMetricsSource(_display);
    final store = FakeDisplayCalibrationStore();
    final container = _calibrationContainer(source: source, store: store);
    await container.read(displayCalibrationProvider.notifier).initialize();

    await _openCalibration(tester, container);
    await tester.tap(find.byKey(const Key('calibration-wider')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('calibration-cancel')));
    await tester.pumpAndSettle();

    expect(find.text('open calibration'), findsOneWidget);
    expect(store.saves, 0);
    expect(container.read(displayCalibrationProvider).manualOverride, isFalse);
    expect(container.read(displayCalibrationProvider).multiplier, 1.0);

    await tester.tap(find.text('open calibration'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('calibration-wider')));
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('open calibration'), findsOneWidget);
    expect(store.saves, 0);
    expect(container.read(displayCalibrationProvider).manualOverride, isFalse);
    expect(container.read(displayCalibrationProvider).multiplier, 1.0);
  });

  testWidgets('a failed manual save keeps the page open and shows an error', (
    tester,
  ) async {
    _useDesktopView(tester);
    final source = FakeMonitorMetricsSource(_display);
    final store = FakeDisplayCalibrationStore()
      ..saveError = StateError('disk full');
    final container = _calibrationContainer(source: source, store: store);
    await container.read(displayCalibrationProvider.notifier).initialize();

    await _openCalibration(tester, container);
    await tester.tap(find.byKey(const Key('calibration-wider')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('calibration-save')));
    await tester.pumpAndSettle();

    expect(find.text('open calibration'), findsNothing);
    expect(find.byKey(const Key('calibration-save')), findsOneWidget);
    expect(find.text(_saveError), findsOneWidget);
    expect(store.saves, 0);
    expect(container.read(displayCalibrationProvider).manualOverride, isFalse);
    expect(container.read(displayCalibrationProvider).multiplier, 1.0);
  });

  testWidgets(
    'a failed restore-to-auto keeps the page open and shows an error',
    (tester) async {
      _useDesktopView(tester);
      final source = FakeMonitorMetricsSource(_display);
      final store = FakeDisplayCalibrationStore({'test-display': 1.02});
      final container = _calibrationContainer(source: source, store: store);
      await container.read(displayCalibrationProvider.notifier).initialize();
      store.saveError = StateError('disk full');

      await _openCalibration(tester, container);
      await tester.tap(find.byKey(const Key('calibration-auto')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('calibration-save')));
      await tester.pumpAndSettle();

      expect(find.text('open calibration'), findsNothing);
      expect(find.byKey(const Key('calibration-save')), findsOneWidget);
      expect(find.text(_saveError), findsOneWidget);
      expect(container.read(displayCalibrationProvider).manualOverride, isTrue);
      expect(
        container.read(displayCalibrationProvider).multiplier,
        closeTo(1.02, 1e-9),
      );
      expect(store.overrides['test-display'], closeTo(1.02, 1e-9));
    },
  );

  testWidgets('row shows the calibration title and detecting status', (
    tester,
  ) async {
    await _pumpRow(tester, const DisplayCalibrationState());

    expect(find.text('实际大小校准'), findsOneWidget);
    expect(find.text('100% 按当前屏幕显示实际纸张大小（A4 约 210×297 mm）'), findsOneWidget);
    expect(find.text('正在检测当前屏幕…'), findsOneWidget);
    expect(find.text('校准…'), findsOneWidget);
  });

  testWidgets('row disables calibration until the display is detected', (
    tester,
  ) async {
    await _pumpRow(tester, const DisplayCalibrationState());

    final button = tester.widget<OutlinedButton>(
      find.byKey(const Key('calibration-open')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('row shows automatic and manual labels', (tester) async {
    await _pumpRow(tester, readyCalibrationState(k: 1.0));
    expect(find.text('Test Display · 自动 ≈72 PPI'), findsOneWidget);

    await _pumpRow(
      tester,
      readyCalibrationState(k: 1.0).copyWith(manualOverride: true),
    );
    expect(find.text('Test Display · 手动 ≈72 PPI'), findsOneWidget);
  });

  testWidgets('row shows the fallback when physical size is unavailable', (
    tester,
  ) async {
    await _pumpRow(tester, const DisplayCalibrationState(ready: true));
    expect(find.text('未识别物理尺寸 · 按 96 PPI 估算'), findsOneWidget);
  });

  testWidgets('row does not overflow at a narrow width', (tester) async {
    tester.view.physicalSize = const Size(280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpRow(tester, readyCalibrationState(k: 1.0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a stored multiplier outside the slider range is clamped', (
    tester,
  ) async {
    _useDesktopView(tester, width: 3000);
    final container = ProviderContainer(
      overrides: [
        displayCalibrationProvider.overrideWith(
          (ref) => DisplayCalibrationController.seeded(
            readyCalibrationState(
              k: 1.0,
            ).copyWith(multiplier: 5.0, manualOverride: true),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await _openCalibration(tester, container);

    expect(find.text('当前有效约 288 PPI'), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 4.0);
  });

  testWidgets(
    'a reference line that does not fit blocks save until it is visible',
    (tester) async {
      _useDesktopView(tester, width: 500, height: 900);
      final container = ProviderContainer(
        overrides: [seededDisplayCalibration(k: 1.0)],
      );
      addTearDown(container.dispose);

      await _openCalibration(tester, container);

      expect(find.byKey(_referenceLine), findsNothing);
      expect(find.byKey(const Key('calibration-too-wide')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('calibration-save')))
            .onPressed,
        isNull,
      );

      tester.widget<Slider>(find.byType(Slider)).onChanged!(0.5);
      await tester.pump();

      expect(find.byKey(_referenceLine), findsOneWidget);
      expect(find.byKey(const Key('calibration-too-wide')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('calibration-save')))
            .onPressed,
        isNotNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a display metric change updates the open calibration page', (
    tester,
  ) async {
    _useDesktopView(tester);
    final source = FakeMonitorMetricsSource(_display);
    final store = FakeDisplayCalibrationStore();
    final container = _calibrationContainer(source: source, store: store);
    await container.read(displayCalibrationProvider.notifier).initialize();

    await _openCalibration(tester, container);
    expect(find.text('当前有效约 108 PPI'), findsOneWidget);
    final before = tester.getSize(find.byKey(_referenceLine)).width;

    // Same monitor, new effective density (rotation / density change).
    source.metrics = const MonitorMetrics(
      id: 'test-display',
      label: 'Test Display',
      logicalWidth: 2560,
      logicalHeight: 1440,
      physicalWidthMm: 542,
      physicalHeightMm: 340,
    );
    await container.read(displayCalibrationProvider.notifier).refreshIfReady();
    await tester.pump();

    expect(find.text('当前有效约 120 PPI'), findsOneWidget);
    final after = tester.getSize(find.byKey(_referenceLine)).width;
    expect(after, greaterThan(before));
    expect(after, closeTo(210 / 25.4 * 119.97, 0.3));

    await tester.tap(find.byKey(const Key('calibration-cancel')));
    await tester.pumpAndSettle();
  });

  testWidgets('row enters full screen for calibration and restores it', (
    tester,
  ) async {
    _useDesktopView(tester);
    final calls = <MethodCall>[];
    _setWindowManagerHandler((call) async {
      calls.add(call);
      if (call.method == 'isFullScreen') return false;
      return null;
    });

    await _pumpRow(tester, readyCalibrationState(k: 1.0));
    await tester.tap(find.text('校准…'));
    await tester.pumpAndSettle();

    expect(find.byKey(_referenceLine), findsOneWidget);
    expect(
      calls
          .where((call) => call.method == 'setFullScreen')
          .map((call) => (call.arguments as Map)['isFullScreen']),
      [true],
    );

    await tester.tap(find.byKey(const Key('calibration-cancel')));
    await tester.pumpAndSettle();

    expect(find.byKey(_referenceLine), findsNothing);
    expect(
      calls
          .where((call) => call.method == 'setFullScreen')
          .map((call) => (call.arguments as Map)['isFullScreen']),
      [true, false],
    );
  });

  testWidgets(
    'row does not enter full screen when the prior state cannot be read',
    (tester) async {
      _useDesktopView(tester);
      final calls = <MethodCall>[];
      _setWindowManagerHandler((call) async {
        calls.add(call);
        if (call.method == 'isFullScreen') {
          throw PlatformException(code: 'unavailable');
        }
        return null;
      });

      await _pumpRow(tester, readyCalibrationState(k: 1.0));
      await tester.tap(find.text('校准…'));
      await tester.pumpAndSettle();

      expect(find.byKey(_referenceLine), findsOneWidget);
      expect(calls.where((call) => call.method == 'setFullScreen'), isEmpty);

      await tester.tap(find.byKey(const Key('calibration-cancel')));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'row still opens calibration when window control is unavailable',
    (tester) async {
      _useDesktopView(tester);
      _setWindowManagerHandler(
        (call) async => throw MissingPluginException('no window_manager'),
      );

      await _pumpRow(tester, readyCalibrationState(k: 1.0));
      await tester.tap(find.text('校准…'));
      await tester.pumpAndSettle();

      expect(find.byKey(_referenceLine), findsOneWidget);

      await tester.tap(find.byKey(const Key('calibration-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(_referenceLine), findsNothing);
    },
  );
}
