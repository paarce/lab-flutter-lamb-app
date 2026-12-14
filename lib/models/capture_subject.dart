/// Qué se va a fotografiar con la cámara guiada (Funcionalidad 13.0)
///
/// La cámara guiada no sabe nada de salud: solo usa estos textos para explicar
/// cómo colocar el objeto. Otras funcionalidades pueden definir los suyos
/// (cartas, facturas, etiquetas de comida...).
class CaptureSubject {
  /// Identificador estable (registro, tests)
  final String id;

  /// Título de la pantalla de la cámara
  final String title;

  /// Lo que se dice al abrir la cámara: cómo colocar el objeto y qué hacer
  final String intro;

  const CaptureSubject({
    required this.id,
    required this.title,
    required this.intro,
  });

  /// Papel: informe médico, receta, análisis
  static const document = CaptureSubject(
    id: 'document',
    title: 'Foto del informe o receta',
    intro: 'Pon el papel sobre una mesa con buena luz y sujeta el móvil encima, '
        'a un palmo, con el papel entero en la pantalla. Te iré diciendo cómo se ve. '
        'Cuando esté bien, toca el botón grande de abajo.',
  );

  /// Envase de medicina: caja, frasco, blíster, jarabe, gotas
  static const medicine = CaptureSubject(
    id: 'medicine',
    title: 'Foto de la medicina',
    intro: 'Sujeta la medicina a un palmo del móvil, con la parte escrita hacia la cámara. '
        'Te iré diciendo cómo se ve. Cuando esté bien, toca el botón grande de abajo.',
  );
}
