import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'waveform_audio_service.dart';

// ──────────────────────────────────────────────────────────────────────────────
// WaveformController
// ──────────────────────────────────────────────────────────────────────────────

/// The main public controller for the waveform player package.
///
/// [WaveformController] manages **waveform data**, **audio playback**, and
/// **seek state**. It wraps the internal [WaveformAudioService] and exposes a
/// simple, reactive API via [ChangeNotifier].
///
/// ## Quick Start
///
/// ```dart
/// // 1. Create a controller (optionally specify the number of bars).
/// final controller = WaveformController(bars: 80);
///
/// // 2. Load an audio source — waveform extraction happens automatically.
/// await controller.load('https://example.com/audio.mp3');
///
/// // 3. Use it in a widget.
/// WaveformPlayer(controller: controller);
///
/// // 4. Don't forget to dispose when done.
/// controller.dispose();
/// ```
///
/// ## Features
///
/// - **Auto-download & cache** — network URLs are downloaded once and reused.
/// - **Waveform extraction** — powered by FFmpeg, runs in the background.
/// - **Seek gestures** — built-in helpers for drag-to-seek in the UI.
/// - **Reactive** — all state changes trigger [notifyListeners], so
///   [ListenableBuilder] or [AnimatedBuilder] will rebuild automatically.
class WaveformController extends ChangeNotifier {
  /// Creates a [WaveformController].
  ///
  /// [bars] — the number of amplitude bars to extract from the audio waveform.
  /// A higher value provides more visual detail but takes slightly longer to
  /// compute. Typical values range from 40 to 120.
  WaveformController({int bars = 80}) : _bars = bars {
    _service = WaveformAudioService();
    _subscribeToStreams();
  }

  late final WaveformAudioService _service;
  final int _bars;

  // ── Internal State ──

  /// The extracted waveform amplitude values (each 0.0–1.0).
  List<double> _waveform = [];

  /// Current playback position reported by the audio player.
  Duration _position = Duration.zero;

  /// Total duration of the loaded audio.
  Duration _duration = Duration.zero;

  /// Whether the user is currently performing a seek gesture.
  bool _isSeeking = false;

  /// The visual seek position (0.0–1.0) while dragging.
  double _seekProgress = 0.0;

  /// Whether waveform extraction is still in progress.
  bool _isWaveformLoading = false;

  /// The current playback status.
  AudioPlaybackStatus _playbackStatus = AudioPlaybackStatus.idle;

  /// The last error message, if any.
  String? _error;

  /// The URL of the currently loaded audio source.
  String? _currentUrl;

  // ── Stream Subscriptions ──
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<List<double>>? _waveformSub;
  StreamSubscription<bool>? _waveformLoadingSub;
  StreamSubscription<String?>? _errorSub;

  // ── Public Getters ──

  /// The waveform amplitude data (values between 0.0 and 1.0).
  List<double> get waveform => _waveform;

  /// Current playback position.
  Duration get position => _position;

  /// Total duration of the audio.
  Duration get duration => _duration;

  /// Whether the user is currently dragging to seek.
  bool get isSeeking => _isSeeking;

  /// The visual seek progress (0.0–1.0) while the user is dragging.
  double get seekProgress => _seekProgress;

  /// Whether the waveform is still being extracted.
  bool get isWaveformLoading => _isWaveformLoading;

  /// Current playback status.
  AudioPlaybackStatus get playbackStatus => _playbackStatus;

  /// Whether audio is currently playing.
  bool get isPlaying => _playbackStatus == AudioPlaybackStatus.playing;

  /// Whether audio is currently loading.
  bool get isLoading => _playbackStatus == AudioPlaybackStatus.loading;

  /// The last error message, or null.
  String? get error => _error;

  /// The currently loaded audio URL.
  String? get currentUrl => _currentUrl;

  /// The actual playback progress (0.0–1.0) based on [position] / [duration].
  double get playbackProgress {
    if (_duration.inMilliseconds <= 0) return 0.0;
    return (_position.inMilliseconds / _duration.inMilliseconds).clamp(
      0.0,
      1.0,
    );
  }

  /// The progress value to display — uses [seekProgress] while seeking,
  /// otherwise [playbackProgress].
  double get displayProgress => _isSeeking ? _seekProgress : playbackProgress;

  // ── Public Methods ──

  /// Loads an audio source and optionally starts playback.
  ///
  /// This method:
  /// 1. Downloads the audio file if [url] is a network URL (cached on disk).
  /// 2. Extracts waveform amplitude data in the background via FFmpeg.
  /// 3. Prepares the audio player for playback.
  /// 4. Starts playing if [autoPlay] is `true` (default).
  ///
  /// **Parameters:**
  /// - [url] — A network URL or local file path to an audio file.
  /// - [isLocal] — Set to `true` if [url] is already a local file path.
  /// - [autoPlay] — If `false`, the audio is prepared but not played.
  ///   The waveform is still extracted and displayed.
  Future<void> load(
    String url, {
    bool isLocal = false,
    bool autoPlay = true,
  }) async {
    _currentUrl = url;
    _error = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _waveform = [];
    _isWaveformLoading = true;
    _playbackStatus = AudioPlaybackStatus.loading;
    notifyListeners();

    try {
      await _service.loadAndPlay(
        url,
        bars: _bars,
        isLocal: isLocal,
        autoPlay: autoPlay,
      );
    } catch (e) {
      _error = e.toString();
      _playbackStatus = AudioPlaybackStatus.idle;
      _isWaveformLoading = false;
      notifyListeners();
    }
  }

  /// Toggles between play and pause states.
  ///
  /// - **Playing** → pauses.
  /// - **Paused** → resumes.
  /// - **Idle** (with a previously loaded URL) → reloads and plays from start.
  Future<void> togglePlayPause() async {
    if (_playbackStatus == AudioPlaybackStatus.playing) {
      await _service.pause();
    } else if (_playbackStatus == AudioPlaybackStatus.paused) {
      await _service.play();
    } else if (_playbackStatus == AudioPlaybackStatus.idle &&
        _currentUrl != null) {
      // Replay from start — reload the audio source
      await load(_currentUrl!);
    }
  }

  /// Play audio.
  Future<void> play() => _service.play();

  /// Pause audio.
  Future<void> pause() => _service.pause();

  /// Stop audio and reset to idle.
  Future<void> stop() => _service.stop();

  /// Seek to a specific position.
  Future<void> seekTo(Duration position) => _service.seek(position);

  /// Seek to a progress value (0.0–1.0).
  Future<void> seekToProgress(double progress) {
    final target = _duration * progress.clamp(0.0, 1.0);
    return _service.seek(target);
  }

  // ── Seek Gesture Helpers ──
  // These are called internally by [WaveformPlayer] to manage drag-to-seek.

  /// Called when the user starts a seek gesture (drag or tap).
  /// Captures the current playback progress as the starting point.
  void startSeek() {
    _isSeeking = true;
    _seekProgress = playbackProgress;
    notifyListeners();
  }

  /// Called internally when the user drags to a new position.
  void updateSeek(double progress) {
    _seekProgress = progress.clamp(0.0, 1.0);
    notifyListeners();
  }

  /// Called internally when the user finishes dragging.
  /// Returns the final seek progress (0.0–1.0).
  double endSeek() {
    _isSeeking = false;
    final result = _seekProgress;
    notifyListeners();
    return result;
  }

  /// Set waveform data manually (if you have pre-computed data).
  void setWaveform(List<double> data) {
    _waveform = data;
    notifyListeners();
  }

  /// Update position manually (for external audio player integration).
  void updatePosition(Duration position) {
    _position = position;
    if (!_isSeeking) notifyListeners();
  }

  /// Update duration manually (for external audio player integration).
  void updateDuration(Duration duration) {
    _duration = duration;
    notifyListeners();
  }

  /// Reset to initial state and stop playback.
  Future<void> reset() async {
    await _service.stop();
    _waveform = [];
    _position = Duration.zero;
    _duration = Duration.zero;
    _isSeeking = false;
    _seekProgress = 0.0;
    _isWaveformLoading = false;
    _playbackStatus = AudioPlaybackStatus.idle;
    _error = null;
    _currentUrl = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _durationSub?.cancel();
    _playerStateSub?.cancel();
    _waveformSub?.cancel();
    _waveformLoadingSub?.cancel();
    _errorSub?.cancel();
    _service.dispose();
    super.dispose();
  }

  // ── Private ──

  /// Subscribes to all streams from the internal [WaveformAudioService].
  ///
  /// Maps low-level player events to the controller's reactive state and
  /// calls [notifyListeners] so the UI rebuilds automatically.
  void _subscribeToStreams() {
    _positionSub = _service.positionStream.listen((pos) {
      _position = pos;
      if (!_isSeeking) notifyListeners();
    });

    _durationSub = _service.durationStream.listen((dur) {
      _duration = dur ?? Duration.zero;
      notifyListeners();
    });

    _playerStateSub = _service.playerStateStream.listen((state) {
      switch (state.processingState) {
        case ProcessingState.loading:
        case ProcessingState.buffering:
          _playbackStatus = AudioPlaybackStatus.loading;
          break;
        case ProcessingState.ready:
          _playbackStatus = state.playing
              ? AudioPlaybackStatus.playing
              : AudioPlaybackStatus.paused;
          break;
        case ProcessingState.completed:
          _playbackStatus = AudioPlaybackStatus.idle;
          _position = Duration.zero;
          break;
        case ProcessingState.idle:
          break;
      }
      notifyListeners();
    });

    _waveformSub = _service.waveformStream.listen((data) {
      _waveform = data;
      notifyListeners();
    });

    _waveformLoadingSub = _service.waveformLoadingStream.listen((loading) {
      _isWaveformLoading = loading;
      notifyListeners();
    });

    _errorSub = _service.errorStream.listen((err) {
      _error = err;
      if (err != null) notifyListeners();
    });
  }
}
