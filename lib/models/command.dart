/// Tipos de comandos de voz soportados
enum CommandType {
  /// "solicitar ayuda" → Muestra tutorial/lista de comandos
  requestHelp,

  /// "compartir pantalla" → Abre control remoto (compartir pantalla)
  shareScreen,

  /// "manda el código a María" → abre el chat con el código de la sesión de
  /// Compartir pantalla ya escrito (parámetro `contact`)
  sendSessionCode,

  /// "repite el código" → dice otra vez el código de la sesión de Compartir pantalla
  repeatSessionCode,

  /// "termina la sesión" / "deja de compartir" → termina Compartir pantalla
  endShareSession,

  /// "abrir WhatsApp" → Abre WhatsApp
  openWhatsApp,

  /// "mis contactos de WhatsApp" → Abre la pantalla de contactos favoritos
  openWhatsAppContacts,

  /// "leer mis fotos" → Abre el lector de imágenes de la galería
  openImageReader,

  /// "lee el informe" / "lee la receta" → cámara guiada + lectura (Salud, 13.1)
  readHealthDocument,

  /// "qué medicina es esta" / "lee la medicina" → cámara guiada + lectura (Salud, 13.2)
  readMedicine,

  /// "mis fotos de salud" / "mis medicinas" → lector de fotos con los álbumes de Salud (13.3)
  openHealthPhotos,

  /// "alto contraste" → Cambia tema
  toggleContrast,

  /// "subir volumen" → Incrementa volumen TTS
  adjustVolumeUp,

  /// "bajar volumen" → Decrementa volumen TTS
  adjustVolumeDown,

  /// "volumen al máximo" → Establece volumen TTS a 100%
  setVolumeMax,

  /// "volumen al mínimo" / "silencio" → Establece volumen TTS a 0%
  setVolumeMin,

  /// "habla más despacio" → Baja la velocidad de la voz
  decreaseSpeechSpeed,

  /// "habla más rápido" → Sube la velocidad de la voz
  increaseSpeechSpeed,

  /// "volumen al X%" → Establece volumen TTS a porcentaje específico
  setVolumePercentage,

  /// "tutorial" → Reproduce guía de uso de la app
  playTutorial,

  /// "comandos disponibles" → Intro de categorías por TTS
  listCommands,

  /// "todos los comandos" → Lista completa de todos los comandos por TTS
  listAllCommands,

  // Categorías de comandos (para TTS por categoría)

  /// "comandos de asistencia" → Lista comandos de asistencia
  listCategoryAssistance,

  /// "comandos de whatsapp" → Lista comandos de WhatsApp
  listCategoryWhatsapp,

  /// "comandos de volumen" → Lista comandos de volumen
  listCategoryVolume,

  /// "comandos de información" → Lista comandos de información del sistema
  listCategoryInfo,

  /// "comandos de ajustes" → Lista comandos de ajustes
  listCategorySettings,

  /// "comandos de salud" → Lista comandos de salud
  listCategoryHealth,

  /// "cancelar" → Detiene listening
  cancel,

  // Sistema (3 comandos nuevos)

  /// "qué hora es" → Obtiene hora actual
  getTime,

  /// "qué día es hoy" → Obtiene fecha actual
  getDate,

  /// "cuánta batería tengo" → Obtiene nivel de batería
  getBatteryLevel,

  /// "busca en YouTube recetas de arepas" → abre esa app con la búsqueda hecha.
  /// Parámetros: `app` (id del destino) y `query` (puede faltar: se pregunta)
  searchOnApp,
  /// "abre WhatsApp todos" → abre WhatsApp con el filtro "Todos" (arregla un filtro olvidado)
  openWhatsAppAll,

  /// "chats sin leer" / "quién me ha escrito" → qué chats de WhatsApp tienen mensajes sin leer hoy
  whatsAppUnread,

  /// "ponme al día" / "buenos días" → saludo, hora y fecha (y más adelante, chats sin leer)
  startTheDay,

  /// "abre la opción 4" / "opción 4, 1" → pulsa esa opción del menú que se está viendo.
  /// Parámetro `path`: lista de números (categoría, opción, botón), relativa al nivel actual
  openMenuOption,

  /// "busca actualizaciones" / "hay una versión nueva" → dice si hay una versión nueva de lamb
  checkAppUpdate,

  /// "actualiza la app" / "instala la actualización" → descarga e instala la versión nueva
  installAppUpdate,

  /// "resetea los datos móviles" → Apaga y vuelve a encender los datos móviles
  resetMobileData,

  // Social (2 comandos limitados)

  /// "gracias" → Respuesta a agradecimiento
  thankYou,

  /// "adiós" → Respuesta a despedida
  goodbye,

  // Rechazo de conversaciones

  /// Saludo sin objetivo claro
  conversationRejected,

  /// No reconocido
  unknown,
}

/// Comando de voz reconocido con metadata
class VoiceCommand {
  /// Tipo de comando identificado
  final CommandType type;

  /// Texto original reconocido por STT
  final String originalText;

  /// Momento en que se reconoció el comando
  final DateTime timestamp;

  /// Parámetros opcionales del comando (para comandos con argumentos)
  final Map<String, dynamic>? parameters;

  const VoiceCommand({
    required this.type,
    required this.originalText,
    required this.timestamp,
    this.parameters,
  });

  /// Crea un comando con timestamp actual
  factory VoiceCommand.now({
    required CommandType type,
    required String originalText,
    Map<String, dynamic>? parameters,
  }) {
    return VoiceCommand(
      type: type,
      originalText: originalText,
      timestamp: DateTime.now(),
      parameters: parameters,
    );
  }

  @override
  String toString() {
    return 'VoiceCommand(type: $type, text: "$originalText", timestamp: $timestamp)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is VoiceCommand &&
        other.type == type &&
        other.originalText == originalText;
  }

  @override
  int get hashCode => type.hashCode ^ originalText.hashCode;
}
