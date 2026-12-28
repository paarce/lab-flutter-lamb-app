/// Datos de la ayuda a distancia que se comparten con quien ayuda
class RemoteSupportConfig {
  RemoteSupportConfig._();

  /// Dirección del visor web donde quien ayuda escribe el código de sesión
  static const String viewerUrl = 'https://lamb-dev-36c91.web.app';

  /// Mensaje de WhatsApp con el código ya escrito (solo falta tocar enviar)
  static String codeMessage(String sessionCode) =>
      'Necesito ayuda con mi teléfono. Entra en $viewerUrl y escribe este código: $sessionCode';
}
