/// Golden-ratio layout metrics.
///
/// Why a token file instead of scattered numbers: the library used to carry
/// arbitrary values (220px rail, 180px cards, 12px gaps, 3:4.4 covers) that
/// were each reasonable but did not relate to one another. Proportions that
/// share one ratio read as "designed" even when nobody can name the ratio.
///
/// Two different ratios are used, each where it is actually correct:
///
///  * **√2 (1.414…)** for the *object* -- a book cover is a sheet of A-series
///    paper folded in half (A5 = 148×210mm, 32开 = 130×184mm, both ≈1:1.42),
///    so its proportion is √2 rather than φ. Using φ made the covers ~9%
///    taller than any real book, which is why they read as "posters".
///  * **φ (1.618…)** for proportional math -- kept for ratio-based
///    calculations; the docked rail and window bar take fixed sizes from the
///    design system rather than a φ subdivision of the window.
///  * **Fibonacci spacing** (8, 13, 21, 34, 55, 89) for *rhythm* -- each step
///    is ≈ φ× the previous, so gaps feel consistently related instead of
///    being independent pixel choices.
///
/// The grid keeps one card size (~184dp) at every window width by solving the
/// column count from the available width, so widening the window adds columns
/// instead of inflating cards. That is what makes the shelf read as a shelf.
library;

import 'package:flutter/material.dart' show ThemeData;

/// Golden-ratio layout constants and helpers.
abstract final class Golden {
  /// The golden ratio.
  static const double phi = 1.6180339887498949;

  /// φ² ≈ 2.618.
  static const double phi2 = 2.6180339887498949;

  /// φ⁴ ≈ 6.854.
  static const double phi4 = 6.854101966249685;

  // ---------------------------------------------------------------------
  // Spacing scale.
  //
  // s4 is the 4dp device-grid unit (hairlines, insets); from s8 up the steps
  // are genuine Fibonacci numbers, so each is ≈ φ× the previous and the
  // rhythm holds. Do not insert arbitrary values between them -- 5, 13, 21,
  // 34... is what makes the gaps feel related rather than hand-picked.
  // ---------------------------------------------------------------------

  /// 4dp device-grid unit (not part of the φ ladder).
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s13 = 13;
  static const double s21 = 21;
  static const double s34 = 34;
  static const double s55 = 55;
  static const double s89 = 89;

  // ---------------------------------------------------------------------
  // Proportions
  // ---------------------------------------------------------------------

  /// Square root of two -- the proportion of A-series paper and therefore of
  /// almost every printed book (A5 148×210, 32开 130×184, B5 176×250; all
  /// within 1% of 1:1.414). Fold a sheet in half and it keeps this ratio,
  /// which is exactly how book pages come to have it.
  static const double sqrt2 = 1.4142135623730951;

  /// Cover width / height ≈ 0.707 (a portrait √2 rectangle).
  static const double coverRatio = 1 / sqrt2;

  /// Default font sizes used by the shelf's text block. They mirror Material
  /// 3's `bodyMedium` / `labelSmall`; the block is sized from these so every
  /// cover keeps the same height no matter how long a title is.
  static const double titleFontSize = 14;
  static const double metaFontSize = 11;

  /// Book cards are padded on all sides; the cover width is the card width
  /// minus this padding on both sides.
  static const double bookCardPadding = 10;

  /// Gap between the cover and the two-line title slot inside a card.
  static const double bookCardTitleGap = 4;

  /// Gap between the two-line title slot and the meta line inside a card.
  static const double bookCardMetaGap = 2;

  /// Height of ONE title line at 1.25 leading.
  static double titleLineHeight(ThemeData? theme, double textScale) {
    final size = theme?.textTheme.bodyMedium?.fontSize ?? titleFontSize;
    return size * 1.25 * textScale;
  }

  /// Default nav rail width: 128 × φ ≈ 207, rounded to 208.
  static const double railDefaultWidth = 208;

  /// Ideal card width. Tuned so a **landscape tablet** (the common 10-11"
  /// case, ~889dp of shelf after the rail) lands on FIVE columns:
  /// 889 = 5 × 161 + 4 × 21.
  ///
  /// At 184dp the solver picked 4 × 206dp there -- four oversized books where
  /// five fit comfortably. 178dp keeps desktop at 5 columns too (1006dp ->
  /// 5 × 184dp), so the change is specific to the case that needed it.
  static const double cardTargetWidth = 178;

  /// Card width bounds. Rounding the column count alone can land on a card
  /// ~30% off target (e.g. 500dp available -> 2 x 240dp); these bounds close
  /// the loop so a shelf never shows billboard-sized covers or postage
  /// stamps.
  ///
  /// The floor is 140dp rather than 152: a 360dp phone leaves ~318dp of
  /// shelf, where two columns means 148dp cards. Rejecting those forced a
  /// single 318dp card, which is far worse than a slightly narrow one.
  static const double minCardWidth = 140;
  static const double maxCardWidth = 216;

  /// Grid columns and exact card width for [availableWidth] (already minus
  /// page padding).
  ///
  /// The column count is solved from [cardTargetWidth] rather than using a
  /// max-extent delegate, which leaves a ragged last column.
  ///
  /// The count is rounded to nearest, then corrected by the min/max guards
  /// below. [cardTargetWidth] is tuned so a landscape tablet lands on five
  /// columns (see its doc comment).
  static ({int columns, double cardWidth}) gridFor(double availableWidth) {
    if (availableWidth <= 0) {
      return (columns: 1, cardWidth: cardTargetWidth);
    }
    final raw = (availableWidth + s21) / (cardTargetWidth + s21);
    // At least one column; 16 columns is a practical ceiling for a library.
    var columns = raw.round().clamp(1, 16);
    double widthFor(int n) => (availableWidth - s21 * (n - 1)) / n;

    // Close the loop on the resulting card size: rounding the count can land
    // well outside the target (500dp -> 2 x 240dp), so add columns while the
    // cards are too wide and drop them while the cards are too narrow.
    var cardWidth = widthFor(columns);
    while (cardWidth > maxCardWidth && columns < 16) {
      columns++;
      cardWidth = widthFor(columns);
    }
    while (cardWidth < minCardWidth && columns > 1) {
      columns--;
      cardWidth = widthFor(columns);
    }
    return (columns: columns, cardWidth: cardWidth);
  }

  /// Total cell height for a card of [cardWidth]: card padding + cover
  /// (narrowed by the padding) + title gap + two title lines + meta gap +
  /// meta line.
  ///
  /// The two-line title slot is fixed on purpose: with a flexible block, a
  /// one-line title left the cover ~18dp taller than a two-line title in the
  /// same row, so covers looked different sizes. [textScale] keeps this
  /// honest under accessibility font scaling (the grid passes the same
  /// value, so the cell always matches). The 2dp slack absorbs the font's
  /// ascent/descent overshoot: `height: 1.25` multiplies the font size but
  /// the rendered line box still includes leading that can push the last
  /// line a fraction past the computed box (observed as a 0.98px overflow
  /// on a tablet at 1.0 text scale).
  static double cellHeightFor(double cardWidth, {double textScale = 1.0}) {
    final inner = (cardWidth - bookCardPadding * 2).clamp(0.0, double.infinity);
    return bookCardPadding * 2 +
        inner / coverRatio +
        bookCardTitleGap +
        titleLineHeight(null, textScale) * 2 +
        bookCardMetaGap +
        metaFontSize * 1.2 * textScale +
        2.0; // font-metric slack
  }
}
