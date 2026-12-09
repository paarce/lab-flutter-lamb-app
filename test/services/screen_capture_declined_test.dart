import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/services/webrtc_service.dart';

void main() {
  group('ScreenCaptureDeclinedException.matches', () {
    test('reconoce el "Cancelar" del aviso del sistema (flutter_webrtc Android)', () {
      expect(
        ScreenCaptureDeclinedException.matches(Exception(
          "Unable to getDisplayMedia: screenRequestPermissions(): "
          "User didn't give permission to capture the screen.",
        )),
        isTrue,
      );
    });

    test('otros errores siguen siendo errores', () {
      expect(
        ScreenCaptureDeclinedException.matches(Exception('Failed to get display media stream')),
        isFalse,
      );
      expect(
        ScreenCaptureDeclinedException.matches(Exception('Network unreachable')),
        isFalse,
      );
    });
  });
}
