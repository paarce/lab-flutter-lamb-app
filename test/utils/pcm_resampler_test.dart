import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/utils/pcm_resampler.dart';

Uint8List _pcm(List<int> samples) {
  final data = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    data.setInt16(i * 2, samples[i], Endian.little);
  }
  return data.buffer.asUint8List();
}

List<int> _samples(Uint8List bytes) {
  final view = ByteData.sublistView(bytes);
  return [for (var i = 0; i < bytes.length; i += 2) view.getInt16(i, Endian.little)];
}

void main() {
  test('misma frecuencia: no cambia el audio', () {
    final input = _pcm([1, 2, 3, 4]);
    final out = PcmResampler(sourceRate: 16000, targetRate: 16000).process(input);
    expect(_samples(out), [1, 2, 3, 4]);
  });

  test('48k -> 16k: una de cada tres muestras (promedio)', () {
    final r = PcmResampler(sourceRate: 48000, targetRate: 16000);
    final out = r.process(_pcm([3, 6, 9, 12, 15, 18]));
    expect(_samples(out), [6, 15]);
  });

  test('fragmentos partidos dan el mismo resultado que uno entero', () {
    final all = List<int>.generate(4800, (i) => (i * 7) % 2000 - 1000);
    final whole = PcmResampler(sourceRate: 48000, targetRate: 16000)
        .process(_pcm(all));
    final r = PcmResampler(sourceRate: 48000, targetRate: 16000);
    final parts = <int>[];
    for (var i = 0; i < all.length; i += 1000) {
      parts.addAll(_samples(r.process(_pcm(all.sublist(i, (i + 1000).clamp(0, all.length))))));
    }
    expect(parts, _samples(whole));
    expect(parts.length, 1600);
  });

  test('44.1k -> 16k produce la duración correcta', () {
    final r = PcmResampler(sourceRate: 44100, targetRate: 16000);
    final out = r.process(_pcm(List.filled(44100, 100)));
    expect((_samples(out).length - 16000).abs() <= 1, isTrue);
  });
}
