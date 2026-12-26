/// Reader zoom levels expressed as physical percentages: 1.0 is 100%, i.e.
/// the document's actual printed size on the calibrated display.
const double kMinReaderZoom = 0.1;
const double kMaxReaderZoom = 4.0;
const double kDefaultReaderZoom = 1.0;
const double kReaderZoomStep = 0.1;
const double kDoubleTapReaderZoom = 2.0;

/// The zoom a double tap toggles to: 200% unless already past 150%, in which
/// case it returns to 100%.
double doubleTapReaderZoom(double current) =>
    current > 1.5 ? kDefaultReaderZoom : kDoubleTapReaderZoom;
