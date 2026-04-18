import 'package:flutter/material.dart';

// ──────────────────────────────────────────────────────────────────────────────
// BarCap
// ──────────────────────────────────────────────────────────────────────────────

/// Controls the shape of each waveform bar's end caps.
enum BarCap {
  /// Rounded ends — gives a softer, pill-like appearance.
  round,

  /// Square/flat ends — gives a sharper, more geometric look.
  square,
}

// ──────────────────────────────────────────────────────────────────────────────
// WaveformStyle
// ──────────────────────────────────────────────────────────────────────────────

/// Immutable configuration for the visual style of a [WaveformPlayer].
///
/// All values have sensible defaults, so you can create a `const WaveformStyle()`
/// for the standard look, or customise individual properties:
///
/// ```dart
/// WaveformStyle(
///   highlightColor: Colors.deepPurple,
///   barWidth: 3.0,
///   barCap: BarCap.square,
/// )
/// ```
class WaveformStyle {
  /// Color of bars that have not yet been played.
  final Color baseColor;

  /// Color of bars that represent the played portion.
  final Color highlightColor;

  /// Color of the vertical seek indicator line shown during drag.
  final Color seekIndicatorColor;

  /// Width of each individual bar in logical pixels.
  final double barWidth;

  /// Spacing between bars in logical pixels.
  final double barSpacing;

  /// Minimum height of a bar in logical pixels.
  final double minBarHeight;

  /// Shape of the bar ends.
  final BarCap barCap;

  /// Radius of the seek indicator dot shown during drag.
  final double seekIndicatorRadius;

  /// Width of the seek indicator line.
  final double seekIndicatorWidth;

  const WaveformStyle({
    this.baseColor = const Color(0xFFBDBDBD),
    this.highlightColor = const Color(0xFF2196F3),
    this.seekIndicatorColor = const Color(0xFF2196F3),
    this.barWidth = 2.0,
    this.barSpacing = 1.5,
    this.minBarHeight = 2.0,
    this.barCap = BarCap.round,
    this.seekIndicatorRadius = 4.0,
    this.seekIndicatorWidth = 1.5,
  });

  WaveformStyle copyWith({
    Color? baseColor,
    Color? highlightColor,
    Color? seekIndicatorColor,
    double? barWidth,
    double? barSpacing,
    double? minBarHeight,
    BarCap? barCap,
    double? seekIndicatorRadius,
    double? seekIndicatorWidth,
  }) {
    return WaveformStyle(
      baseColor: baseColor ?? this.baseColor,
      highlightColor: highlightColor ?? this.highlightColor,
      seekIndicatorColor: seekIndicatorColor ?? this.seekIndicatorColor,
      barWidth: barWidth ?? this.barWidth,
      barSpacing: barSpacing ?? this.barSpacing,
      minBarHeight: minBarHeight ?? this.minBarHeight,
      barCap: barCap ?? this.barCap,
      seekIndicatorRadius: seekIndicatorRadius ?? this.seekIndicatorRadius,
      seekIndicatorWidth: seekIndicatorWidth ?? this.seekIndicatorWidth,
    );
  }
}
