import 'command.dart';

/// Una función de la app tal como se cuenta en las estadísticas de uso
class Feature {
  const Feature(this.area, this.name);

  /// Zona de la app: `telefono`, `salud`, `whatsapp`, `informacion`, `asistencia`, `actualizar`
  final String area;

  /// Nombre estable y legible (`volumen_subir`, `salud_medicina`...). No cambia aunque
  /// cambie el nombre del comando en el código.
  final String name;
}

/// Para qué sirve cada comando, en palabras de quien mira las estadísticas
/// ("¿se usan los ajustes del teléfono? ¿se leen medicinas?").
///
/// Un test obliga a decidir qué pasa con cada comando nuevo: o tiene función aquí, o se
/// declara en [ignored] (no es una función: cancelar, dar las gracias...).
class FeatureCatalog {
  FeatureCatalog._();

  static const _byCommand = <CommandType, Feature>{
    // Ajustes del teléfono
    CommandType.adjustVolumeUp: Feature('telefono', 'volumen_subir'),
    CommandType.adjustVolumeDown: Feature('telefono', 'volumen_bajar'),
    CommandType.setVolumeMax: Feature('telefono', 'volumen_maximo'),
    CommandType.setVolumeMin: Feature('telefono', 'volumen_minimo'),
    CommandType.setVolumePercentage: Feature('telefono', 'volumen_porcentaje'),
    CommandType.toggleContrast: Feature('telefono', 'contraste'),
    CommandType.decreaseSpeechSpeed: Feature('telefono', 'voz_mas_lenta'),
    CommandType.increaseSpeechSpeed: Feature('telefono', 'voz_mas_rapida'),
    CommandType.resetMobileData: Feature('telefono', 'datos_moviles_reiniciar'),

    // Salud
    CommandType.readMedicine: Feature('salud', 'salud_medicina'),
    CommandType.readHealthDocument: Feature('salud', 'salud_informe'),
    CommandType.openHealthPhotos: Feature('salud', 'salud_fotos_guardadas'),

    // WhatsApp
    CommandType.openWhatsApp: Feature('whatsapp', 'whatsapp_abrir_o_chat'),
    CommandType.openWhatsAppContacts: Feature('whatsapp', 'whatsapp_contactos'),
    CommandType.whatsAppUnread: Feature('whatsapp', 'whatsapp_sin_leer'),
    CommandType.openWhatsAppAll: Feature('whatsapp', 'whatsapp_todos_los_chats'),
    CommandType.sendSessionCode: Feature('whatsapp', 'whatsapp_mandar_codigo'),

    // Información
    CommandType.getTime: Feature('informacion', 'hora'),
    CommandType.getDate: Feature('informacion', 'fecha'),
    CommandType.getBatteryLevel: Feature('informacion', 'bateria'),

    // Asistencia
    CommandType.startTheDay: Feature('asistencia', 'ponme_al_dia'),
    CommandType.shareScreen: Feature('asistencia', 'compartir_pantalla'),
    CommandType.repeatSessionCode: Feature('asistencia', 'compartir_repetir_codigo'),
    CommandType.endShareSession: Feature('asistencia', 'compartir_terminar'),
    CommandType.playTutorial: Feature('asistencia', 'tutorial'),
    CommandType.openImageReader: Feature('asistencia', 'lector_de_fotos'),
    CommandType.searchOnApp: Feature('asistencia', 'buscar_en_app'),
    CommandType.requestHelp: Feature('asistencia', 'ayuda'),
    CommandType.listCommands: Feature('asistencia', 'lista_de_comandos'),
    CommandType.listAllCommands: Feature('asistencia', 'lista_de_comandos'),
    CommandType.listCategoryAssistance: Feature('asistencia', 'lista_de_comandos'),
    CommandType.listCategoryWhatsapp: Feature('asistencia', 'lista_de_comandos'),
    CommandType.listCategoryVolume: Feature('asistencia', 'lista_de_comandos'),
    CommandType.listCategoryInfo: Feature('asistencia', 'lista_de_comandos'),
    CommandType.listCategorySettings: Feature('asistencia', 'lista_de_comandos'),
    CommandType.listCategoryHealth: Feature('asistencia', 'lista_de_comandos'),
    CommandType.openMenuOption: Feature('asistencia', 'menu_por_numero'),

    // Actualizar la app
    CommandType.checkAppUpdate: Feature('actualizar', 'actualizar_buscar'),
    CommandType.installAppUpdate: Feature('actualizar', 'actualizar_instalar'),
  };

  /// No son una función de la app: no cuentan como "uso" (se ven en `voice_result`)
  static const ignored = <CommandType>{
    CommandType.cancel,
    CommandType.thankYou,
    CommandType.goodbye,
    CommandType.conversationRejected,
    CommandType.unknown,
  };

  /// La función de un comando, o `null` si no es una función
  static Feature? of(CommandType type) => _byCommand[type];
}
