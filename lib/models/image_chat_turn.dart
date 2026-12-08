/// Un turno de conversación sobre una foto: pregunta por voz + respuesta de la IA
///
/// Vive solo en memoria (se borra al salir del lector de fotos).
class ImageChatTurn {
  /// Pregunta transcrita (STT)
  final String question;

  /// Respuesta lista para TTS
  final String answer;

  const ImageChatTurn({required this.question, required this.answer});

  @override
  String toString() => 'ImageChatTurn(q: "$question", a: "$answer")';
}
