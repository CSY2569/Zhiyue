import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'package:rbwa/features/reader/providers/display_calibration.dart';

/// Full-screen A4 width calibration for the current display.
///
/// The reference line is drawn at exactly 210 mm using the automatic LPPI and
/// the user's local multiplier. Saving persists the multiplier for the current
/// monitor (or clears it for automatic calibration); cancelling/back discards
/// the edits without writing anything.
class DisplayCalibrationPage extends ConsumerStatefulWidget {
  const DisplayCalibrationPage({super.key});

  @override
  ConsumerState<DisplayCalibrationPage> createState() =>
      _DisplayCalibrationPageState();
}

class _DisplayCalibrationPageState
    extends ConsumerState<DisplayCalibrationPage> {
  static const double _minMultiplier = 0.5;
  static const double _maxMultiplier = 4.0;
  static const double _step = 0.005;
  static const double _horizontalPadding = 24;
  static const String _saveErrorText = '校准未能保存，请重试';

  late double _multiplier;
  late bool _useAuto;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final state = ref.read(displayCalibrationProvider);
    _multiplier = _clampStoredMultiplier(state.multiplier);
    _useAuto = !state.manualOverride;
  }

  /// A hand-edited or legacy override can sit outside the slider's range.
  /// Start the view at the supported value so the reference line and the
  /// slider above it describe the same effective PPI.
  double _clampStoredMultiplier(double value) {
    if (!value.isFinite) return 1.0;
    return value.clamp(_minMultiplier, _maxMultiplier).toDouble();
  }

  void _nudge(double factor) {
    setState(() {
      _multiplier = (_multiplier * factor)
          .clamp(_minMultiplier, _maxMultiplier)
          .toDouble();
      _useAuto = false;
      _error = null;
    });
  }

  void _setMultiplier(double value) {
    setState(() {
      _multiplier = value;
      _useAuto = false;
      _error = null;
    });
  }

  void _restoreAuto() {
    setState(() {
      _multiplier = 1.0;
      _useAuto = true;
      _error = null;
    });
  }

  void _cancel() {
    Navigator.of(context).maybePop();
  }

  Future<void> _save() async {
    if (_saving) return;
    final controller = ref.read(displayCalibrationProvider.notifier);
    final navigator = Navigator.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });

    bool saved;
    try {
      saved = _useAuto
          ? await controller.clearManualMultiplier()
          : await controller.saveManualMultiplier(_multiplier);
    } catch (_) {
      // The controller reports ordinary failures as false; anything else is
      // still a failed save from the user's point of view.
      saved = false;
    }
    if (!mounted) return;
    if (!saved) {
      setState(() {
        _saving = false;
        _error = _saveErrorText;
      });
      return;
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Read the live base: a rotation or density update changes the automatic
    // PPI while the page is open. The manual multiplier remains the user's
    // local edit until Save/Cancel.
    final baseLppi = ref.watch(
      displayCalibrationProvider.select((state) => state.baseLppi),
    );
    final lppi = baseLppi * _multiplier;
    final lineWidth = 210 / 25.4 * lppi;

    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('实际大小校准')),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final lineFits =
                  lineWidth <=
                  constraints.maxWidth - _horizontalPadding * 2;
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    _horizontalPadding,
                    20,
                    _horizontalPadding,
                    24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        '把 A4 纸的宽边对齐参考线两端；调整到与纸张宽度一致后保存。',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (lineFits)
                        SizedBox(
                          key: const Key('a4-reference-line'),
                          width: lineWidth,
                          height: 64,
                          child: _A4ReferenceLineMarker(lppi: lppi),
                        )
                      else
                        Container(
                          key: const Key('calibration-too-wide'),
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '当前有效约 ${lppi.round()} PPI；210 mm 参考线超出当前可用宽度。'
                            '请横屏，或先调短到参考线完整显示；参考线完整显示前不能保存。',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('calibration-narrower'),
                            onPressed: _saving ? null : () => _nudge(1 - _step),
                            icon: const Icon(LucideIcons.minus, size: 16),
                            label: const Text('调短'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('calibration-wider'),
                            onPressed: _saving ? null : () => _nudge(1 + _step),
                            icon: const Icon(LucideIcons.plus, size: 16),
                            label: const Text('调长'),
                          ),
                          OutlinedButton.icon(
                            key: const Key('calibration-auto'),
                            onPressed: _saving ? null : _restoreAuto,
                            icon: const Icon(LucideIcons.rotateCcw, size: 16),
                            label: const Text('恢复自动'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Slider(
                        min: _minMultiplier,
                        max: _maxMultiplier,
                        value: _multiplier
                            .clamp(_minMultiplier, _maxMultiplier)
                            .toDouble(),
                        onChanged: _saving ? null : _setMultiplier,
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 8),
                          child: Text(
                            _error!,
                            key: const Key('calibration-error'),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          TextButton(
                            key: const Key('calibration-cancel'),
                            onPressed: _saving ? null : _cancel,
                            child: const Text('取消'),
                          ),
                          FilledButton(
                            key: const Key('calibration-save'),
                            onPressed: _saving || !lineFits ? null : _save,
                            child: Text(_saving ? '保存中…' : '保存'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The 210 mm-wide reference line with end ticks and the current effective PPI.
class _A4ReferenceLineMarker extends StatelessWidget {
  const _A4ReferenceLineMarker({required this.lppi});

  final double lppi;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SizedBox(
          height: 20,
          width: double.infinity,
          child: CustomPaint(
            painter: _A4ReferenceLinePainter(theme.colorScheme.primary),
          ),
        ),
        Text(
          'A4 宽度 210 mm',
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: labelStyle,
        ),
        Text(
          '当前有效约 ${lppi.round()} PPI',
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: labelStyle,
        ),
      ],
    );
  }
}

class _A4ReferenceLinePainter extends CustomPainter {
  const _A4ReferenceLinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    const tick = 8.0;
    canvas.drawLine(Offset(0, y - tick), Offset(0, y + tick), paint);
    canvas.drawLine(
      Offset(size.width, y - tick),
      Offset(size.width, y + tick),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _A4ReferenceLinePainter oldDelegate) =>
      oldDelegate.color != color;
}
