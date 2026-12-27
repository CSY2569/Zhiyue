/// Reader zoom levels expressed as physical percentages: 1.0 is 100%, i.e.
/// the document's actual printed size on the calibrated display.
const double kMinReaderZoom = 0.1;
const double kMaxReaderZoom = 4.0;
const double kDefaultReaderZoom = 1.0;
const double kReaderZoomStep = 0.1;
const double kDoubleTapReaderZoom = 2.0;

/// Minimum blank gap between a width-fitted page and each side of the reading
/// viewport (logical pixels).
const double kReaderFitMargin = 5.0;

/// The zoom a double tap toggles to: 200% unless already past 150%, in which
/// case it returns to 100%.
double doubleTapReaderZoom(double current) =>
    current > 1.5 ? kDefaultReaderZoom : kDoubleTapReaderZoom;

/// The user zoom that fits a page of [pageWidthPt] into [viewportWidth],
/// keeping [margin] logical pixels clear on both sides.
///
/// The page's physical width at 100% is `pageWidthPt × k`. The result may be
/// greater than 1.0 (a small page is enlarged to the viewport) and is clamped
/// to the reader's supported zoom range.
double fitWidthZoom({
  required double viewportWidth,
  required double pageWidthPt,
  required double k,
  double margin = kReaderFitMargin,
}) {
  if (!viewportWidth.isFinite ||
      !pageWidthPt.isFinite ||
      !k.isFinite ||
      viewportWidth <= 0 ||
      pageWidthPt <= 0 ||
      k <= 0 ||
      !margin.isFinite ||
      margin < 0) {
    return kDefaultReaderZoom;
  }
  final available = viewportWidth - margin * 2;
  if (available <= 0) return kMinReaderZoom;
  final widthAt100 = pageWidthPt * k;
  if (widthAt100 <= 0) return kMinReaderZoom;
  return (available / widthAt100).clamp(kMinReaderZoom, kMaxReaderZoom).toDouble();
}
