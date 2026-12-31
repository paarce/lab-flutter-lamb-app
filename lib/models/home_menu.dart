import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import 'command.dart';

/// Menú numerado de la pantalla principal (Funcionalidad 3.1)
///
/// Funciona como el menú de una centralita telefónica: "toca 1 y luego 3"
/// lleva siempre al mismo sitio. Por eso este archivo es la **fuente única**
/// del menú: los botones, lo que se lee al entrar en una opción, el tutorial
/// y los listados de comandos por voz salen de aquí. Si se cambia el orden o
/// se añade una opción, la voz y la pantalla siguen diciendo lo mismo.
///
/// Los números son la posición (1, 2, 3...): no reordenar sin actualizar la
/// documentación para familiares (`.claude/docs/FUNCIONALIDAD_3.1_MENU_PRINCIPAL.md`).

/// Acción que ejecuta un botón (lo mismo que el comando de voz equivalente)
class MenuAction {
  /// Texto del botón
  final String label;

  /// Etiqueta para TalkBack si [label] no basta (ej. "Bajar" → "Bajar volumen")
  final String? semanticLabel;

  final IconData icon;
  final CommandType command;

  /// Sugerencia para TalkBack ("Toca dos veces para...")
  final String hint;

  /// Frase que el usuario puede decir para lo mismo
  final String voicePhrase;

  const MenuAction({
    required this.label,
    this.semanticLabel,
    required this.icon,
    required this.command,
    required this.hint,
    required this.voicePhrase,
  });

  String get accessibleLabel => semanticLabel ?? label;
}

/// Opción numerada dentro de una categoría.
///
/// Normalmente tiene una sola acción. Puede tener varias en la misma fila
/// (ej. "1 · Volumen de la voz": Bajar / Subir), para no añadir un tercer
/// nivel de menú.
class MenuEntry {
  final String? _label;
  final IconData? _icon;
  final List<MenuAction> _actions;

  /// Acción única (la etiqueta y el icono salen de ella)
  final MenuAction? _single;

  /// Fila con varias acciones bajo un mismo número
  const MenuEntry({
    required String label,
    required IconData icon,
    required List<MenuAction> actions,
  })  : _label = label,
        _icon = icon,
        _actions = actions,
        _single = null;

  /// Entrada con una sola acción (el caso habitual)
  const MenuEntry.single(MenuAction action)
      : _label = null,
        _icon = null,
        _actions = const [],
        _single = action;

  List<MenuAction> get allActions {
    final single = _single;
    return single != null ? [single] : _actions;
  }
  String get displayLabel => _single?.label ?? _label!;
  IconData get displayIcon => _single?.icon ?? _icon!;
  bool get isSingleAction => allActions.length == 1;
}

/// Opción de la pantalla principal (1 · Asistencia, 2 · Información...)
class MenuCategory {
  final String label;
  final IconData icon;

  /// Color de fondo con texto blanco. Contraste >= 4.5:1 (lo comprueba un test).
  final Color color;

  final List<MenuEntry> entries;

  /// Frases de voz sin botón propio, que se mencionan al listar los comandos
  /// ("chat de María")
  final List<String> extraVoicePhrases;

  /// Nombre de la pantalla en las estadísticas de uso: `Menu_Salud`, `Menu_Configuracion`...
  /// (sin acentos ni espacios; todas serían `MenuCategoryScreen` si no)
  String get analyticsScreenName {
    final clean = label
        .replaceAll(RegExp('[áàä]'), 'a')
        .replaceAll(RegExp('[éèë]'), 'e')
        .replaceAll(RegExp('[íìï]'), 'i')
        .replaceAll(RegExp('[óòö]'), 'o')
        .replaceAll(RegExp('[úùü]'), 'u')
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    return 'Menu_${clean[0].toUpperCase()}${clean.substring(1)}';
  }

  const MenuCategory({
    required this.label,
    required this.icon,
    required this.color,
    required this.entries,
    this.extraVoicePhrases = const [],
  });

  /// "compartir pantalla, tutorial y leer mis fotos"
  String get contentsSummary =>
      HomeMenu.joinSpanish(entries.map((e) => e.displayLabel.toLowerCase()));
}

class HomeMenu {
  // Los colores viven en `lib/config/app_colors.dart` (un único sitio)

  /// Volumen mínimo de la voz de la app: "Silencio" no baja de aquí para que
  /// el usuario siga oyendo las confirmaciones.
  static const double minVoiceVolume = 0.1;

  static const List<MenuCategory> categories = [
    MenuCategory(
      label: 'Asistencia',
      icon: Icons.support_agent,
      color: AppColors.assistance,
      entries: [
        // Primera: es lo que se hará cada mañana y debe ser lo más fácil de encontrar
        MenuEntry.single(MenuAction(
          label: 'Ponme al día',
          icon: Icons.wb_sunny,
          command: CommandType.startTheDay,
          hint: 'Toca dos veces para que te diga la hora y la fecha',
          voicePhrase: 'ponme al día',
        )),
        MenuEntry.single(MenuAction(
          label: 'Compartir pantalla',
          icon: Icons.screen_share,
          command: CommandType.shareScreen,
          hint: 'Toca dos veces para que un familiar vea tu pantalla y te ayude',
          voicePhrase: 'compartir pantalla',
        )),
        MenuEntry.single(MenuAction(
          label: 'Tutorial',
          icon: Icons.school,
          command: CommandType.playTutorial,
          hint: 'Toca dos veces para escuchar cómo se usa la aplicación',
          voicePhrase: 'tutorial',
        )),
        MenuEntry.single(MenuAction(
          label: 'Leer mis fotos',
          icon: Icons.photo_library,
          command: CommandType.openImageReader,
          hint: 'Toca dos veces para ver tus fotos y escuchar lo que contienen',
          voicePhrase: 'leer mis fotos',
        )),
        MenuEntry.single(MenuAction(
          label: 'Buscar en YouTube',
          icon: Icons.smart_display,
          command: CommandType.searchOnApp,
          hint: 'Toca dos veces y di qué quieres ver. Se abrirá YouTube con esa búsqueda',
          voicePhrase: 'busca en YouTube',
        )),
      ],
    ),
    MenuCategory(
      label: 'Información',
      icon: Icons.info_outline,
      color: AppColors.information,
      entries: [
        MenuEntry.single(MenuAction(
          label: 'Qué hora es',
          icon: Icons.access_time,
          command: CommandType.getTime,
          hint: 'Toca dos veces para escuchar la hora',
          voicePhrase: 'qué hora es',
        )),
        MenuEntry.single(MenuAction(
          label: 'Qué día es hoy',
          icon: Icons.calendar_today,
          command: CommandType.getDate,
          hint: 'Toca dos veces para escuchar la fecha de hoy',
          voicePhrase: 'qué día es hoy',
        )),
        MenuEntry.single(MenuAction(
          label: 'Batería',
          icon: Icons.battery_full,
          command: CommandType.getBatteryLevel,
          hint: 'Toca dos veces para escuchar cuánta batería queda',
          voicePhrase: 'cuánta batería tengo',
        )),
        MenuEntry.single(MenuAction(
          label: 'Qué puedo decir',
          icon: Icons.record_voice_over,
          command: CommandType.listCommands,
          hint: 'Toca dos veces para escuchar qué le puedes pedir a la app por voz',
          voicePhrase: 'comandos disponibles',
        )),
      ],
    ),
    MenuCategory(
      label: 'WhatsApp',
      icon: Icons.chat,
      color: AppColors.whatsapp,
      entries: [
        MenuEntry.single(MenuAction(
          label: 'Abrir WhatsApp',
          icon: Icons.chat,
          command: CommandType.openWhatsApp,
          hint: 'Toca dos veces para abrir WhatsApp',
          voicePhrase: 'abrir WhatsApp',
        )),
        MenuEntry.single(MenuAction(
          label: 'Mis contactos',
          icon: Icons.people,
          command: CommandType.openWhatsAppContacts,
          hint: 'Toca dos veces para ver tus chats recientes y buscar '
              'en tu agenda el chat que quieres abrir',
          voicePhrase: 'mis contactos',
        )),
        // Al final, para no mover los números que ya se conocen
        MenuEntry.single(MenuAction(
          label: 'Chats sin leer',
          icon: Icons.mark_chat_unread,
          command: CommandType.whatsAppUnread,
          hint: 'Toca dos veces para que te diga de qué chats de WhatsApp tienes '
              'mensajes sin leer hoy. Abrirá WhatsApp unos segundos',
          voicePhrase: 'chats sin leer',
        )),
        // Arregla un filtro de WhatsApp que se haya quedado puesto
        MenuEntry.single(MenuAction(
          label: 'WhatsApp con todos los chats',
          icon: Icons.forum,
          command: CommandType.openWhatsAppAll,
          hint: 'Toca dos veces para abrir WhatsApp mostrando todos los chats, sin ningún filtro',
          voicePhrase: 'abre WhatsApp todos',
        )),
      ],
      // Con un contacto favorito guardado, se abre su chat directamente
      extraVoicePhrases: [
        'chat de María',
        'hablar con Juan',
        'mensaje a Pedro',
      ],
    ),
    MenuCategory(
      label: 'Configuración',
      icon: Icons.settings,
      color: AppColors.settings,
      entries: [
        // Primera opción a propósito: pasa a menudo (el teléfono no recupera la señal al
        // salir del wifi) y tiene que ser lo más fácil de encontrar
        MenuEntry.single(MenuAction(
          label: 'Reiniciar datos móviles',
          icon: Icons.signal_cellular_alt,
          command: CommandType.resetMobileData,
          hint: 'Toca dos veces para apagar y volver a encender los datos móviles '
              'y recuperar la señal. No toques el teléfono mientras lo hace',
          voicePhrase: 'resetea los datos móviles',
        )),
        MenuEntry(
          label: 'Volumen de la voz',
          icon: Icons.volume_up,
          actions: [
            MenuAction(
              label: 'Bajar',
              semanticLabel: 'Bajar volumen',
              icon: Icons.volume_down,
              command: CommandType.adjustVolumeDown,
              hint: 'Toca dos veces para bajar el volumen de la voz',
              voicePhrase: 'bajar volumen',
            ),
            MenuAction(
              label: 'Subir',
              semanticLabel: 'Subir volumen',
              icon: Icons.volume_up,
              command: CommandType.adjustVolumeUp,
              hint: 'Toca dos veces para subir el volumen de la voz',
              voicePhrase: 'subir volumen',
            ),
          ],
        ),
        MenuEntry.single(MenuAction(
          label: 'Volumen máximo',
          icon: Icons.campaign,
          command: CommandType.setVolumeMax,
          hint: 'Toca dos veces para poner la voz al máximo',
          voicePhrase: 'volumen al máximo',
        )),
        MenuEntry.single(MenuAction(
          label: 'Silencio',
          icon: Icons.volume_mute,
          command: CommandType.setVolumeMin,
          hint: 'Toca dos veces para bajar la voz al mínimo. '
              'Seguirás oyendo los avisos importantes',
          voicePhrase: 'silencio',
        )),
        MenuEntry.single(MenuAction(
          label: 'Alto contraste',
          icon: Icons.contrast,
          command: CommandType.toggleContrast,
          hint: 'Toca dos veces para cambiar los colores de la pantalla',
          voicePhrase: 'alto contraste',
        )),
        MenuEntry(
          label: 'Velocidad de la voz',
          icon: Icons.speed,
          actions: [
            MenuAction(
              label: 'Más lenta',
              semanticLabel: 'Voz más lenta',
              icon: Icons.slow_motion_video,
              command: CommandType.decreaseSpeechSpeed,
              hint: 'Toca dos veces para que la voz hable más despacio',
              voicePhrase: 'habla más despacio',
            ),
            MenuAction(
              label: 'Más rápida',
              semanticLabel: 'Voz más rápida',
              icon: Icons.fast_forward,
              command: CommandType.increaseSpeechSpeed,
              hint: 'Toca dos veces para que la voz hable más rápido',
              voicePhrase: 'habla más rápido',
            ),
          ],
        ),
        // Al final, para no mover los números que ya se conocen
        MenuEntry(
          label: 'Actualizar la app',
          icon: Icons.system_update,
          actions: [
            MenuAction(
              label: 'Buscar',
              semanticLabel: 'Buscar actualización',
              icon: Icons.search,
              command: CommandType.checkAppUpdate,
              hint: 'Toca dos veces para saber si hay una versión nueva de la aplicación',
              voicePhrase: 'busca actualizaciones',
            ),
            MenuAction(
              label: 'Instalar',
              semanticLabel: 'Instalar actualización',
              icon: Icons.download,
              command: CommandType.installAppUpdate,
              hint: 'Toca dos veces para instalar la versión nueva. No toques el '
                  'teléfono mientras lo hace; la aplicación se cerrará sola',
              voicePhrase: 'actualiza la app',
            ),
          ],
        ),
      ],
    ),
    // 5.ª a propósito: no mueve ningún número de los que el usuario ya conoce
    MenuCategory(
      label: 'Salud',
      icon: Icons.medical_services,
      color: AppColors.health,
      entries: [
        MenuEntry.single(MenuAction(
          label: 'Leer informe o receta',
          icon: Icons.description,
          command: CommandType.readHealthDocument,
          hint: 'Toca dos veces para hacer una foto a un informe médico o una '
              'receta y escuchar lo que pone',
          voicePhrase: 'lee el informe',
        )),
        MenuEntry.single(MenuAction(
          label: 'Leer medicina',
          icon: Icons.medication,
          command: CommandType.readMedicine,
          hint: 'Toca dos veces para hacer una foto a una caja, un frasco o un '
              'blíster y escuchar lo que pone',
          voicePhrase: 'qué medicina es esta',
        )),
        MenuEntry.single(MenuAction(
          label: 'Mis fotos de salud',
          icon: Icons.photo_album,
          command: CommandType.openHealthPhotos,
          hint: 'Toca dos veces para volver a leer los informes, recetas y '
              'medicinas que guardaste',
          voicePhrase: 'mis fotos de salud',
        )),
      ],
      extraVoicePhrases: [
        'lee la receta',
        'mis medicinas',
      ],
    ),
  ];

  // ========================================
  // Textos hablados (TTS), generados desde el menú
  // ========================================

  /// "1, Asistencia. 2, Información. 3, WhatsApp. 4, Configuración."
  ///
  /// Cada número va precedido de **"Opción"**: dicho en voz alta, un "1" suelto
  /// tras una pausa se oye pegado al final de la frase anterior ("...abrir
  /// WhatsApp, uno") y parece que el número va detrás de la opción.
  static String get spokenOverview => [
        for (var i = 0; i < categories.length; i++)
          'Opción ${i + 1}, ${categories[i].label}.',
      ].join(' ');

  /// Lo que se lee al entrar en una opción:
  /// "Asistencia. Hay 3 opciones. Opción 1, compartir pantalla. Opción 2,
  /// tutorial. Opción 3, leer mis fotos."
  static String spokenCategory(MenuCategory category) {
    final count = category.entries.length;
    final items = [
      for (var i = 0; i < count; i++)
        'Opción ${i + 1}, ${category.entries[i].displayLabel.toLowerCase()}.',
    ];
    final how = count == 1 ? 'Hay una opción.' : 'Hay $count opciones.';
    return '${category.label}. $how ${items.join(' ')}';
  }

  /// Listado de comandos de voz de una opción ("comandos de asistencia")
  static String spokenVoiceCommands(MenuCategory category) {
    final number = categories.indexOf(category) + 1;
    final buffer = StringBuffer(
      'Opción $number del menú, ${category.label}. '
      'Puedes tocar el número o decirme: ',
    );
    final phrases = [
      for (final entry in category.entries)
        for (final action in entry.allActions) '"${action.voicePhrase}"',
      for (final phrase in category.extraVoicePhrases) '"$phrase"',
    ];
    buffer.write('${joinSpanish(phrases)}.');
    return buffer.toString();
  }

  /// Cómo llegar con el menú a un comando: "toca 1 y luego 3"
  static String? pathTo(CommandType command) {
    for (var c = 0; c < categories.length; c++) {
      final entries = categories[c].entries;
      for (var e = 0; e < entries.length; e++) {
        if (entries[e].allActions.any((a) => a.command == command)) {
          return 'toca ${c + 1} y luego ${e + 1}';
        }
      }
    }
    return null;
  }

  /// Une con comas y "y" final: "a, b y c"
  static String joinSpanish(Iterable<String> parts) {
    final list = parts.toList();
    if (list.isEmpty) return '';
    if (list.length == 1) return list.first;
    return '${list.sublist(0, list.length - 1).join(', ')} y ${list.last}';
  }
}
