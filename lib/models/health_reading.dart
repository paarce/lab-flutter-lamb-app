import 'dart:convert';

import 'capture_subject.dart';

/// Qué se lee en Salud (Funcionalidad 13)
enum HealthSubject {
  /// Informe médico, receta o análisis (13.1)
  document,

  /// Caja, frasco, blíster, jarabe o gotas (13.2)
  medicine,
}

extension HealthSubjectX on HealthSubject {
  /// Título de la pantalla
  String get title => switch (this) {
        HealthSubject.document => 'Informe o receta',
        HealthSubject.medicine => 'Medicina',
      };

  /// "Para leer [informes y recetas] necesitas internet"
  String get spokenPlural => switch (this) {
        HealthSubject.document => 'informes y recetas',
        HealthSubject.medicine => 'medicinas',
      };

  /// Lo que se dice al abrir (antes de la cámara)
  String get openingMessage => switch (this) {
        HealthSubject.document => 'Vamos a hacer una foto al informe o la receta.',
        HealthSubject.medicine => 'Vamos a hacer una foto a la medicina.',
      };

  CaptureSubject get captureSubject => switch (this) {
        HealthSubject.document => CaptureSubject.document,
        HealthSubject.medicine => CaptureSubject.medicine,
      };
}

/// Qué tipo de papel o envase ha visto la IA
enum HealthDocKind {
  report,
  prescription,
  labResults,
  medicine,
  other;

  static HealthDocKind fromWire(String? value) => switch (value?.trim().toLowerCase()) {
        'report' => HealthDocKind.report,
        'prescription' => HealthDocKind.prescription,
        'lab_results' => HealthDocKind.labResults,
        'medicine' => HealthDocKind.medicine,
        _ => HealthDocKind.other,
      };

  String get wireName => switch (this) {
        HealthDocKind.report => 'report',
        HealthDocKind.prescription => 'prescription',
        HealthDocKind.labResults => 'lab_results',
        HealthDocKind.medicine => 'medicine',
        HealthDocKind.other => 'other',
      };

  /// Etiqueta en pantalla
  String get label => switch (this) {
        HealthDocKind.report => 'Informe médico',
        HealthDocKind.prescription => 'Receta',
        HealthDocKind.labResults => 'Análisis',
        HealthDocKind.medicine => 'Medicina',
        HealthDocKind.other => 'Lectura',
      };

  /// Frase fija con la que termina siempre la lectura (la app no es un
  /// producto sanitario: remite al médico o al farmacéutico)
  String get closing => switch (this) {
        HealthDocKind.medicine || HealthDocKind.prescription => 'Confírmalo con tu médico o farmacéutico.',
        _ => 'Si tienes dudas, coméntalo con tu médico.',
      };
}

/// Por qué no se ha podido leer la foto. El texto de ayuda es fijo (no lo
/// escribe la IA) para que el consejo sea siempre el mismo y claro.
enum ReadingProblem {
  blurry,
  dark,
  glare,
  cutTop,
  cutBottom,
  cutLeft,
  cutRight,
  tooFar,
  tooClose,
  rotated,
  otherSide,
  handwriting,
  notFound,
  unknown;

  static ReadingProblem? fromWire(String? value) => switch (value?.trim().toLowerCase()) {
        null || '' || 'none' => null,
        'blurry' => ReadingProblem.blurry,
        'dark' => ReadingProblem.dark,
        'glare' => ReadingProblem.glare,
        'cut_top' => ReadingProblem.cutTop,
        'cut_bottom' => ReadingProblem.cutBottom,
        'cut_left' => ReadingProblem.cutLeft,
        'cut_right' => ReadingProblem.cutRight,
        'too_far' => ReadingProblem.tooFar,
        'too_close' => ReadingProblem.tooClose,
        'rotated' => ReadingProblem.rotated,
        'other_side' => ReadingProblem.otherSide,
        'handwriting' => ReadingProblem.handwriting,
        'not_found' => ReadingProblem.notFound,
        _ => ReadingProblem.unknown,
      };

  /// Qué hacer para la siguiente foto
  String get guidance => switch (this) {
        ReadingProblem.blurry => 'Está borroso. Mantén el móvil quieto; si puedes, apoya los codos en la mesa.',
        ReadingProblem.dark => 'Hay poca luz. Enciende la linterna o acércate a una ventana.',
        ReadingProblem.glare => 'Hay un reflejo de luz encima de las letras. Inclina un poco el papel o la caja.',
        ReadingProblem.cutTop => 'Se corta por arriba. Aleja un poco el móvil o muévelo hacia arriba.',
        ReadingProblem.cutBottom => 'Se corta por abajo. Aleja un poco el móvil o muévelo hacia abajo.',
        ReadingProblem.cutLeft => 'Se corta por la izquierda. Aleja un poco el móvil o muévelo hacia la izquierda.',
        ReadingProblem.cutRight => 'Se corta por la derecha. Aleja un poco el móvil o muévelo hacia la derecha.',
        ReadingProblem.tooFar => 'Está demasiado lejos y las letras se ven pequeñas. Acerca el móvil.',
        ReadingProblem.tooClose => 'Está demasiado cerca. Aleja un poco el móvil.',
        ReadingProblem.rotated => 'Está girado. Pon el papel o la caja derechos delante del móvil.',
        ReadingProblem.otherSide => 'No veo el nombre. Gira la caja o el frasco para que se vea la parte escrita.',
        ReadingProblem.handwriting =>
          'Está escrito a mano y no lo puedo leer con seguridad. Pide ayuda en la farmacia o a un familiar.',
        ReadingProblem.notFound => 'No veo nada escrito. Apunta la cámara al papel o a la caja.',
        ReadingProblem.unknown => 'Prueba a hacer otra foto con más luz y el móvil quieto.',
      };
}

/// Resultado de leer una foto de Salud con IA (13.1 / 13.2)
class HealthReading {
  /// Se ha podido leer lo importante con seguridad
  final bool legible;

  /// Por qué no se lee (solo si [legible] es false)
  final ReadingProblem? problem;

  final HealthDocKind kind;

  /// Lo que pone, tal cual, listo para TTS. Si no es legible, no se usa: nunca
  /// se lee en voz alta una lectura dudosa.
  final String text;

  const HealthReading({
    required this.legible,
    required this.kind,
    required this.text,
    this.problem,
  });

  /// Lo que se dice en voz alta y se muestra
  String get spokenText {
    if (!legible) {
      final reason = (problem ?? ReadingProblem.unknown).guidance;
      return 'No se lee bien. $reason Toca Otra foto para intentarlo de nuevo.';
    }
    final closing = kind.closing;
    if (text.toLowerCase().contains(closing.toLowerCase())) return text;
    return '$text $closing';
  }

  /// Lo que la IA devolvió (para las preguntas posteriores)
  String toWireJson() => jsonEncode({
        'legible': legible,
        'problem': 'none',
        'kind': kind.wireName,
        'text': text,
      });

  /// Interpreta la respuesta de la IA:
  /// `{"legible": bool, "problem": "...", "kind": "...", "text": "..."}`.
  ///
  /// A diferencia del lector de fotos, si no hay JSON válido NO se lee el
  /// texto suelto: se trata como "no se lee bien". Un error aquí puede hacer
  /// daño (nombre o dosis de una medicina).
  ///
  /// Devuelve `null` si la respuesta está vacía.
  static HealthReading? fromModelResponse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start != -1 && end > start) {
      try {
        final decoded = jsonDecode(trimmed.substring(start, end + 1));
        if (decoded is Map<String, dynamic>) {
          final text = cleanForSpeech(decoded['text']?.toString() ?? '');
          final legible = decoded['legible'] == true && text.isNotEmpty;
          return HealthReading(
            legible: legible,
            problem: legible
                ? null
                : (ReadingProblem.fromWire(decoded['problem']?.toString()) ?? ReadingProblem.unknown),
            kind: HealthDocKind.fromWire(decoded['kind']?.toString()),
            text: text,
          );
        }
      } on FormatException {
        // Sigue abajo: se trata como no legible
      }
    }
    return const HealthReading(
      legible: false,
      problem: ReadingProblem.unknown,
      kind: HealthDocKind.other,
      text: '',
    );
  }

  /// Quita marcas de markdown que el TTS leería en voz alta
  static String cleanForSpeech(String text) => text
      .replaceAll(RegExp(r'```[a-zA-Z]*'), '')
      .replaceAll(RegExp(r'[*_#`]'), '')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  @override
  String toString() => 'HealthReading(legible: $legible, problem: $problem, kind: $kind)';
}
