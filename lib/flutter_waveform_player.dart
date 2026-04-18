/// # Flutter Waveform Player
///
/// A fully self-contained Flutter package for displaying **interactive audio
/// waveform visualizations** with built-in playback controls.
///
/// ## Features
///
/// - 🎵 **Auto-download & cache** — just provide a URL, handles the rest.
/// - 📊 **Real waveform extraction** — powered by FFmpeg (not random bars).
/// - 🎨 **Fully customisable** — colors, bar shape, sizes, seek indicator.
/// - advancement **Seek gestures** — tap or drag on the waveform to seek.
/// - advancement **Play/pause button** — built-in or bring your own via [playButtonBuilder].
/// - ⏱️ **Time labels** — optional position / duration display.
///
/// ## Quick Start
///
/// ```dart
/// import 'package:flutter_waveform_player/flutter_waveform_player.dart';
///
/// final controller = WaveformController(bars: 80);
///
/// // In your widget tree:
/// WaveformPlayer(controller: controller);
///
/// // Load audio (downloads, extracts waveform, and plays):
/// controller.load('https://example.com/audio.mp3');
///
/// // Pre-load without auto-playing:
/// controller.load('https://example.com/audio.mp3', autoPlay: false);
/// ```
///
/// ## Exported Classes
///
/// - [WaveformPlayer] — the main widget.
/// - [WaveformController] — manages audio + waveform state.
/// - [WaveformStyle] — visual configuration (colors, sizes, caps).
/// - [WaveformPainter] — the [CustomPainter] (for advanced customisation).
/// - [AudioPlaybackStatus] — enum for playback state.
library;

export 'src/waveform_audio_service.dart' show AudioPlaybackStatus;
export 'src/waveform_controller.dart';
export 'src/waveform_painter.dart';
export 'src/waveform_player.dart';
export 'src/waveform_style.dart';
