import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

// ──────────────────────────────────────────────────────────────────────────────
// Playback Status
// ──────────────────────────────────────────────────────────────────────────────

/// Represents the current playback state of the audio player.
///
/// Used by [WaveformController] to expose status to the UI layer.
enum AudioPlaybackStatus {
  /// No audio source is loaded, or playback has completed.
  idle,

  /// Audio is actively playing.
  playing,

  /// Audio is paused and can be resumed.
  paused,

  /// Audio is loading, buffering, or being downloaded.
  loading,
}

// ──────────────────────────────────────────────────────────────────────────────
// Audio Service (internal)
// ──────────────────────────────────────────────────────────────────────────────

/// Internal service that orchestrates downloading, caching, waveform
/// extraction (via FFmpeg), and audio playback (via just_audio).
///
/// **This class is not part of the public API.** Consumers should interact
/// exclusively through [WaveformController].
///
/// ## Architecture
///
/// ```
/// Network URL → download & cache → local file
///                                      ↓
///                             ┌────────┴────────┐
///                             │  FFmpeg (PCM)    │  → waveform amplitudes
///                             │  just_audio      │  → playback streams
///                             └─────────────────┘
/// ```
class WaveformAudioService {
  /// Creates a new [WaveformAudioService] instance.
  WaveformAudioService();

  /// The underlying audio player from the `just_audio` package.
  final _audioPlayer = AudioPlayer();

  /// HTTP client used for downloading remote audio files.
  final _dio = Dio();

  /// Token used to cancel an in-progress download if a new load is requested.
  CancelToken? _cancelToken;

  // ── Caches ──

  /// In-memory cache: maps `"$url-$bars"` → extracted amplitude data.
  final Map<String, List<double>> _waveformCache = {};

  /// In-memory cache: maps a remote URL → its downloaded local file path.
  final Map<String, String> _fileCache = {};

  // ── Broadcast Streams ──
  // These streams allow [WaveformController] to reactively observe state
  // changes without tight coupling.

  final _waveformController = StreamController<List<double>>.broadcast();
  final _waveformLoadingController = StreamController<bool>.broadcast();
  final _playbackStatusController =
      StreamController<AudioPlaybackStatus>.broadcast();
  final _errorController = StreamController<String?>.broadcast();

  // ── Public Stream Accessors ──

  /// Emits the current playback position as it changes.
  Stream<Duration> get positionStream => _audioPlayer.positionStream;

  /// Emits the total duration once the audio source is loaded.
  Stream<Duration?> get durationStream => _audioPlayer.durationStream;

  /// Emits the full [PlayerState] (playing + processingState) on changes.
  Stream<PlayerState> get playerStateStream => _audioPlayer.playerStateStream;

  /// Emits newly extracted waveform amplitude data.
  Stream<List<double>> get waveformStream => _waveformController.stream;

  /// Emits `true` while the waveform is being extracted, `false` when done.
  Stream<bool> get waveformLoadingStream => _waveformLoadingController.stream;

  /// Emits [AudioPlaybackStatus] whenever playback state changes.
  Stream<AudioPlaybackStatus> get playbackStatusStream =>
      _playbackStatusController.stream;

  /// Emits error messages, or `null` to clear previous errors.
  Stream<String?> get errorStream => _errorController.stream;

  // ── Synchronous Accessors ──

  /// The current playback position (synchronous snapshot).
  Duration get position => _audioPlayer.position;

  /// The total audio duration, or `null` if not yet known.
  Duration? get duration => _audioPlayer.duration;

  /// Whether the audio player is currently playing.
  bool get isPlaying => _audioPlayer.playerState.playing;

  // ── Public Methods ──

  /// Loads an audio source, extracts its waveform, and optionally begins
  /// playback.
  ///
  /// **Parameters:**
  /// - [url] — A network URL or local file path pointing to an audio file.
  /// - [bars] — The number of amplitude bars to extract (default: 80).
  /// - [isLocal] — Set to `true` if [url] is already a local file path.
  /// - [autoPlay] — If `true` (default), playback starts immediately after
  ///   loading. If `false`, the audio is prepared but remains paused.
  ///
  /// **Flow:**
  /// 1. Stops any current playback.
  /// 2. Resolves the local file path (downloads if necessary).
  /// 3. Starts waveform extraction in the background (non-blocking).
  /// 4. Sets the audio source on the player and plays (or pauses).
  Future<void> loadAndPlay(
    String url, {
    int bars = 80,
    bool isLocal = false,
    bool autoPlay = true,
  }) async {
    try {
      // Stop any current playback
      if (_audioPlayer.playerState.playing) {
        await _audioPlayer.stop();
      }

      _playbackStatusController.add(AudioPlaybackStatus.loading);
      _waveformLoadingController.add(true);
      _waveformController.add([]);
      _errorController.add(null);

      // Resolve local file path
      String localPath;
      if (isLocal) {
        localPath = url;
      } else {
        localPath = await _resolveLocalPath(url);
      }

      // Extract waveform (async, non-blocking)
      _loadWaveform(url, bars, localPath);

      // Load and play audio
      await _audioPlayer.setFilePath(localPath);
      if (autoPlay) {
        _playbackStatusController.add(AudioPlaybackStatus.playing);
        await _audioPlayer.play();
      } else {
        _playbackStatusController.add(AudioPlaybackStatus.paused);
      }
    } catch (e) {
      _playbackStatusController.add(AudioPlaybackStatus.idle);
      _waveformLoadingController.add(false);
      _errorController.add(e.toString());
      debugPrint('WaveformAudioService.loadAndPlay error: $e');
      rethrow;
    }
  }

  /// Resumes audio playback and emits [AudioPlaybackStatus.playing].
  Future<void> play() async {
    await _audioPlayer.play();
    _playbackStatusController.add(AudioPlaybackStatus.playing);
  }

  /// Pauses audio playback and emits [AudioPlaybackStatus.paused].
  Future<void> pause() async {
    await _audioPlayer.pause();
    _playbackStatusController.add(AudioPlaybackStatus.paused);
  }

  /// Stops audio playback, resets to the beginning, and emits
  /// [AudioPlaybackStatus.idle].
  Future<void> stop() async {
    await _audioPlayer.stop();
    _playbackStatusController.add(AudioPlaybackStatus.idle);
  }

  /// Seeks the audio player to the given [position].
  Future<void> seek(Duration position) => _audioPlayer.seek(position);

  /// Releases all resources: cancels downloads, closes streams, and disposes
  /// the audio player. Must be called when the service is no longer needed.
  void dispose() {
    _cancelToken?.cancel();
    _dio.close();
    _audioPlayer.dispose();
    _waveformController.close();
    _waveformLoadingController.close();
    _playbackStatusController.close();
    _errorController.close();
  }

  // ── Private Helpers ──

  /// Resolves a remote [url] to a local file path.
  ///
  /// Returns the cached path if the file was previously downloaded. Otherwise,
  /// downloads the file to a temporary directory and caches the path.
  Future<String> _resolveLocalPath(String url) async {
    // Check in-memory cache
    if (_fileCache.containsKey(url)) {
      final cached = _fileCache[url]!;
      if (File(cached).existsSync()) return cached;
    }

    final tempDir = await getTemporaryDirectory();
    final uniqueId = url.hashCode;
    final audioPath = '${tempDir.path}/wfp_$uniqueId.mp3';
    final audioFile = File(audioPath);

    if (await audioFile.exists()) {
      _fileCache[url] = audioPath;
      return audioPath;
    }

    // Download
    _cancelToken = CancelToken();
    await _dio.download(
      url,
      audioPath,
      cancelToken: _cancelToken,
      options: Options(responseType: ResponseType.bytes),
    );
    _cancelToken = null;

    _fileCache[url] = audioPath;
    return audioPath;
  }

  /// Loads waveform data for the given [url], using the cache when available.
  ///
  /// This runs asynchronously and emits the result via [waveformStream].
  /// On failure, an empty list is emitted so the UI can still render.
  Future<void> _loadWaveform(String url, int bars, String localPath) async {
    try {
      final cacheKey = '$url-$bars';
      List<double> waveform;

      if (_waveformCache.containsKey(cacheKey)) {
        waveform = _waveformCache[cacheKey]!;
      } else {
        waveform = await _extractWaveform(url, bars, localPath);
        _waveformCache[cacheKey] = waveform;
      }

      _waveformController.add(waveform);
    } catch (e) {
      debugPrint('Waveform extraction error: $e');
      _waveformController.add([]);
    } finally {
      _waveformLoadingController.add(false);
    }
  }

  /// Extracts waveform amplitude data from an audio file using FFmpeg.
  ///
  /// **Process:**
  /// 1. Converts the audio file to raw PCM (signed 16-bit LE, mono, 44.1 kHz).
  /// 2. Divides the PCM samples into [bars] equal segments.
  /// 3. Computes the peak amplitude (0.0–1.0) for each segment.
  /// 4. Cleans up the temporary PCM file.
  ///
  /// Returns a list of [bars] normalised amplitude values.
  Future<List<double>> _extractWaveform(
    String url,
    int bars,
    String audioPath,
  ) async {
    final tempDir = await getTemporaryDirectory();
    final uniqueId = url.hashCode;
    final pcmPath = '${tempDir.path}/wfp_$uniqueId.pcm';
    final pcmFile = File(pcmPath);
    if (await pcmFile.exists()) await pcmFile.delete();

    final command =
        '-i $audioPath -f s16le -acodec pcm_s16le -ac 1 -ar 44100 $pcmPath';
    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();

    if (!ReturnCode.isSuccess(returnCode)) {
      debugPrint('FFmpeg extraction failed: $returnCode');
      return List.generate(bars, (_) => 0.0);
    }

    List<double> amplitudes = [];
    try {
      final pcmBytes = await pcmFile.readAsBytes();
      final int sampleCount = pcmBytes.length ~/ 2;
      if (sampleCount == 0) return List.generate(bars, (_) => 0.0);

      int samplesPerBar = sampleCount ~/ bars;
      if (samplesPerBar == 0) samplesPerBar = 1;

      for (int bar = 0; bar < bars; bar++) {
        final start = bar * samplesPerBar;
        final end = (bar == bars - 1) ? sampleCount : (bar + 1) * samplesPerBar;
        double maxAmp = 0.0;

        for (int i = start; i < end; i++) {
          final byteIndex = i * 2;
          if (byteIndex + 1 < pcmBytes.length) {
            final sample = pcmBytes.buffer.asByteData().getInt16(
              byteIndex,
              Endian.little,
            );
            final amp = sample.abs() / 32768.0;
            if (amp > maxAmp) maxAmp = amp;
          }
        }
        amplitudes.add(maxAmp);
      }
    } catch (e) {
      debugPrint('Error reading PCM file: $e');
      amplitudes = List.generate(bars, (_) => 0.0);
    }

    if (await pcmFile.exists()) await pcmFile.delete();
    return amplitudes;
  }
}
