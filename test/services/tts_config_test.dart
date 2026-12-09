import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/services/tts/tts_config.dart';

void main() {
  group('TTSConfig.speed (0.5 is the normal speed on Android AND iOS)', () {
    test('the default is never faster than normal', () {
      // flutter_tts multiplica por 2 en Android y en iOS 1.0 es el máximo: con
      // speed = 1.0 la voz iba al doble de velocidad
      expect(TTSConfig.speed, lessThanOrEqualTo(0.5));
    });

    test('the default is a bit slower than normal (older users)', () {
      expect(TTSConfig.speed, lessThan(0.5));
      expect(TTSConfig.speed, greaterThanOrEqualTo(TTSConfig.minSpeed));
    });

    test('the allowed range includes the normal speed and stays below the maximum',
        () {
      expect(TTSConfig.minSpeed, lessThan(0.5));
      expect(TTSConfig.maxSpeed, greaterThan(0.5));
      expect(TTSConfig.maxSpeed, lessThan(1.0),
          reason: '1.0 is the platform maximum: too fast to understand');
    });

    test('levels go from 1 (slowest) to speedLevels (fastest)', () {
      expect(TTSConfig.speedLevel(TTSConfig.minSpeed), 1);
      expect(TTSConfig.speedLevel(TTSConfig.maxSpeed), TTSConfig.speedLevels);
      expect(TTSConfig.speedLevels, 11);
    });

    test('the default is one of the levels', () {
      final level = TTSConfig.speedLevel(TTSConfig.speed);
      final reconstructed =
          TTSConfig.minSpeed + (level - 1) * TTSConfig.speedStep;
      expect(reconstructed, closeTo(TTSConfig.speed, 0.001));
    });
  });
}
