import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_waveform_player/flutter_waveform_player.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WaveformController seek gestures', () {
    late WaveformController controller;

    setUp(() {
      controller = WaveformController();
    });

    tearDown(() {
      controller.dispose();
    });

    test('initial state is idle with empty waveform', () {
      expect(controller.waveform, isEmpty);
      expect(controller.position, Duration.zero);
      expect(controller.duration, Duration.zero);
      expect(controller.isSeeking, false);
      expect(controller.playbackProgress, 0.0);
      expect(controller.playbackStatus, AudioPlaybackStatus.idle);
      expect(controller.currentUrl, isNull);
    });

    test('setWaveform updates data', () {
      controller.setWaveform([0.1, 0.5, 0.9]);
      expect(controller.waveform, [0.1, 0.5, 0.9]);
    });

    test('manual position/duration updates work', () {
      controller.updateDuration(const Duration(seconds: 10));
      controller.updatePosition(const Duration(seconds: 5));
      expect(controller.playbackProgress, 0.5);
    });

    test('seek workflow updates displayProgress', () {
      controller.updateDuration(const Duration(seconds: 10));
      controller.updatePosition(const Duration(seconds: 2));

      controller.startSeek();
      expect(controller.isSeeking, true);
      expect(controller.displayProgress, 0.2);

      controller.updateSeek(0.7);
      expect(controller.displayProgress, 0.7);

      final result = controller.endSeek();
      expect(result, 0.7);
      expect(controller.isSeeking, false);
    });

    test('updateSeek clamps to 0.0-1.0', () {
      controller.startSeek();
      controller.updateSeek(-0.5);
      expect(controller.seekProgress, 0.0);
      controller.updateSeek(1.5);
      expect(controller.seekProgress, 1.0);
      controller.endSeek();
    });
  });
}
