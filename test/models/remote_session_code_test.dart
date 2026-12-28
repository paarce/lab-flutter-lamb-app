import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/remote_session.dart';

void main() {
  test('el código tiene 6 dígitos del 2 al 9 (sin 0 ni 1, que se confunden)', () {
    for (var i = 0; i < 500; i++) {
      expect(RemoteSession.generateSessionCode(), matches(RegExp(r'^[2-9]{6}$')));
    }
  });

  test('hay variedad real: no se repite un puñado de códigos (antes solo había 8)', () {
    final codes = {for (var i = 0; i < 2000; i++) RemoteSession.generateSessionCode()};
    // 8^6 = 262.144 posibles: en 2000 intentos casi todos son distintos
    expect(codes.length, greaterThan(1900));
  });

  test('todas las posiciones usan los 8 dígitos', () {
    final seen = List.generate(6, (_) => <String>{});
    for (var i = 0; i < 2000; i++) {
      final code = RemoteSession.generateSessionCode();
      for (var p = 0; p < 6; p++) {
        seen[p].add(code[p]);
      }
    }
    for (final digits in seen) {
      expect(digits.length, 8);
    }
  });
}
