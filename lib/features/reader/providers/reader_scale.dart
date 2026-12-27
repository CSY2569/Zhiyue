import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:rbwa/features/reader/providers/display_calibration.dart';
import 'package:rbwa/features/reader/providers/viewer_provider.dart';
import 'package:rbwa/features/reader/zoom_levels.dart';

/// The reader's display scale: the user's physical zoom percentage (1.0 =
/// 100% = actual printed size) converted to internal scale with the current
/// monitor calibration (`K = lppi / 72`).
final readerDisplayScaleProvider = Provider<double>((ref) {
  final zoom = ref.watch(viewerProvider.select((state) => state.zoom));
  final k = ref.watch(displayCalibrationProvider.select((state) => state.k));
  return zoom * k;
});

/// The largest internal render scale the reader can need: physical zoom
/// 400% converted with the current monitor calibration. Pass this as
/// `maxZoom` to `BitmapCache.quantizeZoom`/`BitmapCache.getOrFetch` where the
/// page may be displayed at physical 400%.
final readerMaxRenderScaleProvider = Provider<double>((ref) {
  final k = ref.watch(displayCalibrationProvider.select((state) => state.k));
  return kMaxReaderZoom * k;
});
