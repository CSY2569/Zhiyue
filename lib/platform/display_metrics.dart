import 'dart:ui';

/// Physical and logical geometry of the display the window is on.
///
/// [logicalWidth] and [logicalHeight] are the current monitor's logical
/// dimensions (Flutter logical pixels), not the raw mode pixels. The physical
/// dimensions are the monitor's panel size in millimeters, or null when the
/// platform cannot report them.
class MonitorMetrics {
  const MonitorMetrics({
    required this.id,
    this.label = 'unknown',
    required this.logicalWidth,
    required this.logicalHeight,
    this.physicalWidthMm,
    this.physicalHeightMm,
  });

  /// Stable identity used to key per-monitor manual calibration. It is built
  /// from the manufacturer, model and rotation-normalized physical size.
  final String id;

  /// Human-readable monitor name for the settings UI.
  final String label;

  final double logicalWidth;
  final double logicalHeight;
  final double? physicalWidthMm;
  final double? physicalHeightMm;

  /// Logical pixels per inch derived from the logical size and physical panel
  /// size. Null when the physical dimensions are unavailable or invalid.
  double? get logicalPpi => logicalPpiFromMetrics(
    logicalWidth: logicalWidth,
    logicalHeight: logicalHeight,
    physicalWidthMm: physicalWidthMm,
    physicalHeightMm: physicalHeightMm,
  );

  /// Builds metrics from the map returned by the platform channel.
  ///
  /// Returns null unless both logical dimensions are valid positive numbers.
  /// Invalid physical dimensions become null. Missing manufacturer or model
  /// falls back to `unknown`, and the id's size segment falls back to
  /// `no-mm` when either millimeter dimension is missing.
  static MonitorMetrics? fromPlatformMap(Map<Object?, Object?> platform) {
    final logicalWidth = _positiveDouble(platform['logicalWidth']);
    final logicalHeight = _positiveDouble(platform['logicalHeight']);
    if (logicalWidth == null || logicalHeight == null) return null;

    final physicalWidthMm = _positiveDouble(platform['physicalWidthMm']);
    final physicalHeightMm = _positiveDouble(platform['physicalHeightMm']);
    final manufacturer = _nonEmptyString(platform['manufacturer']) ?? 'unknown';
    final model = _nonEmptyString(platform['model']) ?? 'unknown';

    final sizeToken = physicalWidthMm != null && physicalHeightMm != null
        ? _sortedSizeToken(physicalWidthMm, physicalHeightMm)
        : 'no-mm';

    final labelParts = <String>[
      if (manufacturer != 'unknown') manufacturer,
      if (model != 'unknown') model,
    ];

    return MonitorMetrics(
      id: '$manufacturer|$model|$sizeToken',
      label: labelParts.isEmpty ? 'unknown' : labelParts.join(' '),
      logicalWidth: logicalWidth,
      logicalHeight: logicalHeight,
      physicalWidthMm: physicalWidthMm,
      physicalHeightMm: physicalHeightMm,
    );
  }
}

/// Logical pixels per inch for the given logical and physical dimensions.
///
/// The physical width used is the one that matches the logical width's
/// orientation, so a rotated (portrait) monitor exchanges its physical width
/// and height. Returns null when any dimension is missing, non-finite or not
/// positive.
double? logicalPpiFromMetrics({
  double? logicalWidth,
  double? logicalHeight,
  double? physicalWidthMm,
  double? physicalHeightMm,
}) {
  if (logicalWidth == null ||
      logicalHeight == null ||
      physicalWidthMm == null ||
      physicalHeightMm == null) {
    return null;
  }
  if (!logicalWidth.isFinite ||
      !logicalHeight.isFinite ||
      !physicalWidthMm.isFinite ||
      !physicalHeightMm.isFinite ||
      logicalWidth <= 0 ||
      logicalHeight <= 0 ||
      physicalWidthMm <= 0 ||
      physicalHeightMm <= 0) {
    return null;
  }

  final logicalLandscape = logicalWidth > logicalHeight;
  final logicalPortrait = logicalHeight > logicalWidth;
  final physicalLandscape = physicalWidthMm > physicalHeightMm;
  final physicalPortrait = physicalHeightMm > physicalWidthMm;
  final widthMm =
      (logicalLandscape && physicalPortrait) ||
          (logicalPortrait && physicalLandscape)
      ? physicalHeightMm
      : physicalWidthMm;
  return logicalWidth / (widthMm / 25.4);
}

/// Returns the index of the display whose bounds overlap [windowBounds] the
/// most. Returns 0 when [displayBounds] is empty or nothing overlaps.
int currentDisplayIndex({
  required Rect windowBounds,
  required List<Rect> displayBounds,
}) {
  if (displayBounds.isEmpty) return 0;
  var bestIndex = 0;
  var bestArea = 0.0;
  for (var i = 0; i < displayBounds.length; i++) {
    final overlap = windowBounds.intersect(displayBounds[i]);
    final area = overlap.width > 0 && overlap.height > 0
        ? overlap.width * overlap.height
        : 0.0;
    if (area > bestArea) {
      bestArea = area;
      bestIndex = i;
    }
  }
  return bestIndex;
}

double? _positiveDouble(Object? value) {
  if (value is! num) return null;
  final result = value.toDouble();
  if (!result.isFinite || result <= 0) return null;
  return result;
}

String? _nonEmptyString(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String _sortedSizeToken(double widthMm, double heightMm) {
  final small = widthMm < heightMm ? widthMm : heightMm;
  final large = widthMm < heightMm ? heightMm : widthMm;
  return '${_formatMm(small)}x${_formatMm(large)}';
}

String _formatMm(double value) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toString();
}
