import 'package:flutter/material.dart';

import 'waveform_style.dart';

// ──────────────────────────────────────────────────────────────────────────────
// WaveformPainter
// ──────────────────────────────────────────────────────────────────────────────

/// A [CustomPainter] that renders an audio waveform visualization.
///
/// The painting consists of three passes:
///
/// 1. **Base bars** — all amplitude bars drawn in [WaveformStyle.baseColor].
/// 2. **Highlighted bars** — the played portion, clipped to [progress] width,
///    drawn in [WaveformStyle.highlightColor].
/// 3. **Seek indicator** — an optional vertical line + dot at the current
///    seek position, only visible when [showSeekIndicator] is `true`.
///
/// Each bar is centered vertically and its height is derived from the
/// corresponding value in [amplitudes] (0.0–1.0), scaled to the widget height.
class WaveformPainter extends CustomPainter {
  /// The amplitude data. Each value should be between 0.0 and 1.0.
  final List<double> amplitudes;

  /// The playback/display progress from 0.0 to 1.0.
  final double progress;

  /// Visual style configuration.
  final WaveformStyle style;

  /// Whether to show the seek indicator (vertical line + dot).
  final bool showSeekIndicator;

  WaveformPainter({
    required this.amplitudes,
    required this.progress,
    required this.style,
    this.showSeekIndicator = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final int len = amplitudes.length;
    if (len == 0) return;

    final double totalSlotWidth = size.width / len;
    final double effectiveBarWidth = style.barWidth.clamp(1.0, totalSlotWidth);
    final double centerY = size.height / 2;
    final strokeCap = style.barCap == BarCap.round
        ? StrokeCap.round
        : StrokeCap.square;

    final basePaint = Paint()
      ..color = style.baseColor
      ..strokeWidth = effectiveBarWidth
      ..strokeCap = strokeCap;

    final highlightPaint = Paint()
      ..color = style.highlightColor
      ..strokeWidth = effectiveBarWidth
      ..strokeCap = strokeCap;

    // --- Pass 1: Draw all bars in base color ---
    for (int i = 0; i < len; i++) {
      final double x = (totalSlotWidth / 2) + (i * totalSlotWidth);
      final double barHeight = (amplitudes[i] * size.height).clamp(
        style.minBarHeight,
        size.height,
      );

      canvas.drawLine(
        Offset(x, centerY - barHeight / 2),
        Offset(x, centerY + barHeight / 2),
        basePaint,
      );
    }

    // --- Pass 2: Clip & draw highlighted portion ---
    final double highlightWidth = size.width * progress;

    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, highlightWidth, size.height));

    for (int i = 0; i < len; i++) {
      final double x = (totalSlotWidth / 2) + (i * totalSlotWidth);
      final double barHeight = (amplitudes[i] * size.height).clamp(
        style.minBarHeight,
        size.height,
      );

      canvas.drawLine(
        Offset(x, centerY - barHeight / 2),
        Offset(x, centerY + barHeight / 2),
        highlightPaint,
      );
    }

    canvas.restore();

    // --- Pass 3: Seek indicator ---
    if (showSeekIndicator && progress > 0.0 && progress < 1.0) {
      final indicatorX = highlightWidth;

      // Vertical line
      final linePaint = Paint()
        ..color = style.seekIndicatorColor
        ..strokeWidth = style.seekIndicatorWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(indicatorX, 0),
        Offset(indicatorX, size.height),
        linePaint,
      );

      // Circle dot at center
      final dotPaint = Paint()
        ..color = style.seekIndicatorColor
        ..style = PaintingStyle.fill;

      canvas.drawCircle(
        Offset(indicatorX, centerY),
        style.seekIndicatorRadius,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant WaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.amplitudes != amplitudes ||
        oldDelegate.showSeekIndicator != showSeekIndicator;
  }
}
