import 'dart:typed_data';

/// Convierte audio PCM 16-bit little-endian mono de una frecuencia a otra
/// (por ejemplo 48 000 Hz -> 16 000 Hz) promediando las muestras que caen en
/// cada tramo de salida (filtro simple que evita el aliasing al reducir).
///
/// Es con estado: mantiene las muestras sobrantes entre fragmentos, así que
/// hay que usar UNA instancia por grabación y llamar a [process] en orden.
///
/// Por qué existe: en iOS `mic_stream` no garantiza la frecuencia pedida y
/// entrega 48 kHz aunque se pidan 16 kHz. Si ese audio se declara como 16 kHz
/// suena 3 veces más lento y grave, y el STT no lo entiende.
class PcmResampler {
  PcmResampler({required this.sourceRate, required this.targetRate})
      : _ratio = sourceRate / targetRate;

  final int sourceRate;
  final int targetRate;
  final double _ratio;
  final List<int> _buffer = [];
  double _position = 0;

  bool get isPassthrough => sourceRate == targetRate;

  Uint8List process(Uint8List input) {
    final evenLength = (input.length ~/ 2) * 2;
    if (isPassthrough) {
      return evenLength == input.length
          ? input
          : Uint8List.sublistView(input, 0, evenLength);
    }

    final view = ByteData.sublistView(input, 0, evenLength);
    for (var i = 0; i < evenLength; i += 2) {
      _buffer.add(view.getInt16(i, Endian.little));
    }

    final output = <int>[];
    while (_position + _ratio <= _buffer.length) {
      final start = _position.floor();
      final end = (_position + _ratio).ceil();
      var sum = 0;
      for (var i = start; i < end; i++) {
        sum += _buffer[i];
      }
      output.add((sum / (end - start)).round());
      _position += _ratio;
    }

    final consumed = _position.floor();
    _buffer.removeRange(0, consumed);
    _position -= consumed;

    final bytes = ByteData(output.length * 2);
    for (var i = 0; i < output.length; i++) {
      bytes.setInt16(i * 2, output[i].clamp(-32768, 32767), Endian.little);
    }
    return bytes.buffer.asUint8List();
  }
}
