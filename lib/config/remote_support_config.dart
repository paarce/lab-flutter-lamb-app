/// Datos de la ayuda a distancia que se comparten con quien ayuda
class RemoteSupportConfig {
  RemoteSupportConfig._();

  /// Dirección del visor web donde quien ayuda escribe el código de sesión
  static const String viewerUrl = 'https://lamb-dev-36c91.web.app';

  /// Cómo se dice el código en voz alta: dígito a dígito ("2, 3, 8, 9, 6, 7")
  static String spokenCode(String sessionCode) =>
      'Código de sesión: ${sessionCode.split('').join(', ')}';

  /// Mensaje de WhatsApp con el código ya escrito (solo falta tocar enviar)
  static String codeMessage(String sessionCode) =>
      'Necesito ayuda con mi teléfono. Entra en $viewerUrl y escribe este código: $sessionCode';
}
