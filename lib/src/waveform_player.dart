import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'waveform_controller.dart';
import 'waveform_painter.dart';
import 'waveform_style.dart';

/// Formats a [Duration] into "M:SS".
String _formatDuration(Duration d) {
  final m = d.inMinutes.remainder(60);
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// A self-contained audio waveform player widget.
///
/// Provide a [WaveformController] and it handles everything:
/// displaying the waveform, play/pause button, time labels, and seek gestures.
///
/// **Simple usage — just provide a URL:**
/// ```dart
/// final controller = WaveformController();
///
/// // In your widget:
/// WaveformPlayer(controller: controller);
///
/// // To play:
/// controller.load('https://example.com/audio.mp3');
/// ```
class WaveformPlayer extends StatefulWidget {
  /// The controller that manages audio and waveform state.
  final WaveformController controller;

  /// Visual style configuration for the waveform bars.
  final WaveformStyle style;

  /// Whether to show the play/pause button.
  final bool showPlayButton;

  /// Whether to show the time labels (position / duration).
  final bool showTimeLabels;

  /// Whether to show the seek indicator (line + dot) during drag.
  final bool showSeekIndicator;

  /// Whether to trigger haptic feedback on drag start.
  final bool enableHapticFeedback;

  /// Height of the waveform visualization.
  final double height;

  /// Custom play button icon. Defaults to a filled play/pause icon.
  final Widget Function(BuildContext context, bool isPlaying)? playButtonBuilder;

  /// Text style for time labels.
  final TextStyle? timeLabelStyle;

  /// A placeholder widget shown while the waveform is loading.
  final Widget? loadingPlaceholder;

  /// Padding around the entire player.
  final EdgeInsetsGeometry? padding;

  /// Decoration for the player container.
  final BoxDecoration? decoration;

  /// Called when seek ends (after drag or tap). Receives progress 0.0–1.0.
  /// Only needed if you want to handle seek externally — by default the
  /// controller handles seeking automatically.
  final ValueChanged<double>? onSeekEnd;

  const WaveformPlayer({
    super.key,
    required this.controller,
    this.style = const WaveformStyle(),
    this.showPlayButton = true,
    this.showTimeLabels = true,
    this.showSeekIndicator = true,
    this.enableHapticFeedback = true,
    this.height = 40.0,
    this.playButtonBuilder,
    this.timeLabelStyle,
    this.loadingPlaceholder,
    this.padding,
    this.decoration,
    this.onSeekEnd,
  });

  @override
  State<WaveformPlayer> createState() => _WaveformPlayerState();
}

class _WaveformPlayerState extends State<WaveformPlayer> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant WaveformPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  double _progressFromDx(double dx, double totalWidth) {
    if (totalWidth <= 0) return 0.0;
    return (dx / totalWidth).clamp(0.0, 1.0);
  }

  void _handleTapDown(TapDownDetails details, double totalWidth) {
    final progress = _progressFromDx(details.localPosition.dx, totalWidth);
    widget.controller.startSeek();
    widget.controller.updateSeek(progress);
    final finalProgress = widget.controller.endSeek();

    if (widget.enableHapticFeedback) HapticFeedback.lightImpact();

    if (widget.onSeekEnd != null) {
      widget.onSeekEnd!(finalProgress);
    } else {
      widget.controller.seekToProgress(finalProgress);
    }
  }

  void _handleDragStart(DragStartDetails details, double totalWidth) {
    final progress = _progressFromDx(details.localPosition.dx, totalWidth);
    widget.controller.startSeek();
    widget.controller.updateSeek(progress);
    if (widget.enableHapticFeedback) HapticFeedback.lightImpact();
  }

  void _handleDragUpdate(DragUpdateDetails details, double totalWidth) {
    final progress = _progressFromDx(details.localPosition.dx, totalWidth);
    widget.controller.updateSeek(progress);
  }

  void _handleDragEnd(DragEndDetails details) {
    final finalProgress = widget.controller.endSeek();

    if (widget.onSeekEnd != null) {
      widget.onSeekEnd!(finalProgress);
    } else {
      widget.controller.seekToProgress(finalProgress);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);
    final labelStyle = widget.timeLabelStyle ??
        theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontSize: 10,
        );

    return Container(
      padding: widget.padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: widget.decoration,
      child: Row(
        children: [
          // --- Play/Pause button ---
          if (widget.showPlayButton) ...[
            _buildPlayButton(controller, theme),
            const SizedBox(width: 8),
          ],

          // --- Left time label ---
          if (widget.showTimeLabels)
            Text(_formatDuration(controller.position), style: labelStyle),

          if (widget.showTimeLabels) const SizedBox(width: 8),

          // --- Waveform ---
          Expanded(child: _buildWaveformArea(controller)),

          if (widget.showTimeLabels) const SizedBox(width: 8),

          // --- Right time label ---
          if (widget.showTimeLabels)
            Text(_formatDuration(controller.duration), style: labelStyle),
        ],
      ),
    );
  }

  Widget _buildPlayButton(WaveformController controller, ThemeData theme) {
    if (widget.playButtonBuilder != null) {
      return GestureDetector(
        onTap: controller.togglePlayPause,
        child: widget.playButtonBuilder!(context, controller.isPlaying),
      );
    }

    if (controller.isLoading) {
      return SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: widget.style.highlightColor,
        ),
      );
    }

    return GestureDetector(
      onTap: controller.togglePlayPause,
      child: Icon(
        controller.isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
        size: 28,
        color: widget.style.highlightColor,
      ),
    );
  }

  Widget _buildWaveformArea(WaveformController controller) {
    final amplitudes = controller.waveform;

    // Loading state
    if (controller.isWaveformLoading && amplitudes.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: widget.loadingPlaceholder ??
            CustomPaint(
              painter: WaveformPainter(
                amplitudes: List.generate(80, (i) => 0.2 + 0.3 * (i % 5) / 5),
                progress: 0.0,
                style: widget.style.copyWith(
                  baseColor: widget.style.baseColor.withValues(alpha: 0.3),
                ),
              ),
              size: Size.infinite,
            ),
      );
    }

    // Empty state
    if (amplitudes.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: CustomPaint(
          painter: WaveformPainter(
            amplitudes: List.generate(80, (_) => 0.05),
            progress: 0.0,
            style: widget.style,
          ),
          size: Size.infinite,
        ),
      );
    }

    // Active waveform
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          return GestureDetector(
            onTapDown: (d) => _handleTapDown(d, totalWidth),
            onHorizontalDragStart: (d) => _handleDragStart(d, totalWidth),
            onHorizontalDragUpdate: (d) => _handleDragUpdate(d, totalWidth),
            onHorizontalDragEnd: _handleDragEnd,
            child: Container(
              color: Colors.transparent,
              child: CustomPaint(
                painter: WaveformPainter(
                  amplitudes: amplitudes,
                  progress: controller.displayProgress,
                  style: widget.style,
                  showSeekIndicator:
                      widget.showSeekIndicator && controller.isSeeking,
                ),
                size: Size(totalWidth, widget.height),
              ),
            ),
          );
        },
      ),
    );
  }
}
