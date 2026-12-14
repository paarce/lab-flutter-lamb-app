import '../services/ocr/on_device_text_recognizer.dart';

/// Lectura básica sin internet (Funcionalidad 13.5): el texto que reconoce el
/// teléfono, **tal cual**, sin completar ni corregir nada.
///
/// Decidido con el usuario (12 dic 2026):
/// - Siempre, cada vez, un aviso **antes** de leer nada ([warning]).
/// - Una palabra dudosa se dice como dudosa; nunca se rellena.
/// - Sin preguntas ni explicaciones hasta que haya conexión.
class OfflineReading {
  /// Se dice antes de leer nada, cada vez
  static const warning = 'No tengo internet. Voy a leerte solo el texto que reconozco en la foto. '
      'Puede que no sea fiable y que falten o sobren palabras. '
      'Confírmalo con tu médico o farmacéutico.';

  /// Sin texto reconocido. No se pide repetir la foto: sin internet el
  /// reconocimiento es limitado y repetir solo frustraría (14 dic 2026)
  static const noText = 'No tengo internet y no he podido leer el texto de esta foto. '
      'Cuando vuelva la conexión, toca Leer con internet y te la leo.';

  static const closing = 'Esta lectura puede tener errores. Cuando haya internet, toca Leer con internet.';

  /// Confianza por debajo de la cual una palabra se marca como dudosa
  static const double doubtfulBelow = 0.5;

  /// Por debajo de estas letras no se considera que haya texto
  static const int minCharacters = 3;

  /// Líneas tal como se muestran (las dudosas entre paréntesis)
  final List<String> lines;

  const OfflineReading(this.lines);

  factory OfflineReading.fromPage(OcrPage page) {
    if (page.characterCount < minCharacters) return const OfflineReading([]);
    return OfflineReading([
      for (final line in page.lines)
        if (line.text.trim().isNotEmpty)
          (line.words.isEmpty ? [line.text.trim()] : [for (final w in line.words) _mark(w)]).join(' '),
    ]);
  }

  static String _mark(OcrWord word) {
    final confidence = word.confidence;
    if (confidence != null && confidence < doubtfulBelow) return '(dudosa: ${word.text})';
    return word.text;
  }

  bool get hasText => lines.isNotEmpty;

  /// Texto en pantalla
  String get displayText => lines.join('\n');

  /// Lo que se dice: aviso, texto (unidades dichas como se leen) y cierre
  String get spokenText {
    if (!hasText) return noText;
    final body = lines.map((l) => _sentence(spokenUnits(l))).join(' ');
    return '$warning $body $closing';
  }

  static String _sentence(String line) {
    final trimmed = line.trim();
    return RegExp(r'[.!?:;,]$').hasMatch(trimmed) ? trimmed : '$trimmed.';
  }

  /// "500mg" → "500 miligramos": el sintetizador diría "eme ge". Solo detrás
  /// de un número, para no cambiar palabras.
  static String spokenUnits(String text) {
    const units = {
      'mg': 'miligramos',
      'mcg': 'microgramos',
      'µg': 'microgramos',
      'ml': 'mililitros',
      'g': 'gramos',
      'kg': 'kilos',
      'ui': 'unidades',
      '%': 'por ciento',
    };
    return text.replaceAllMapped(
      RegExp(r'(\d)\s*(mcg|µg|mg|ml|kg|ui|g|%)(?![\p{L}])', caseSensitive: false, unicode: true),
      (m) => '${m[1]} ${units[m[2]!.toLowerCase()]}',
    );
  }
}
