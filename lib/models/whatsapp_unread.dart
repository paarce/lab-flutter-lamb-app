/// Chats de WhatsApp con mensajes sin leer (Funcionalidad 14)
///
/// De WhatsApp solo sale el **nombre**, la **hora** y el **número** de cada fila:
/// nunca el texto de los mensajes.
library;

/// Una fila de la lista de chats con el filtro "No leídos"
class UnreadChat {
  /// Contacto o grupo
  final String name;

  /// Lo que muestra WhatsApp a la derecha: "10:23", "Ayer", "lunes", "12/12/2026"
  final String whenText;

  /// Mensajes sin leer; 0 si WhatsApp no da el número (solo un punto verde)
  final int count;

  const UnreadChat({required this.name, required this.whenText, this.count = 0});

  factory UnreadChat.fromMap(Map<Object?, Object?> map) => UnreadChat(
        name: (map['name'] as String?)?.trim() ?? '',
        whenText: (map['when'] as String?)?.trim() ?? '',
        count: (map['count'] as num?)?.toInt() ?? 0,
      );

  @override
  String toString() => 'UnreadChat($name, $whenText, $count)';
}

/// Cuándo es el último mensaje de un chat
enum ChatDay {
  /// Hoy (WhatsApp muestra la hora)
  today,

  /// Ayer, un día de la semana o una fecha
  earlier,

  /// No se reconoce el formato (otro idioma de WhatsApp)
  unknown,
}

class ChatDayParser {
  ChatDayParser._();

  static final _time = RegExp(r'^\d{1,2}[:.]\d{2}(\s?[ap]\.?\s?m\.?)?$');
  static final _date = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{2,4})$');

  static final _longDate = RegExp(r'^(\d{1,2})\s+de\s+([a-záéíóúñ]+)(?:\s+de\s+(\d{4}))?$');

  static const _months = {
    'enero': 1, 'febrero': 2, 'marzo': 3, 'abril': 4, 'mayo': 5, 'junio': 6, 'julio': 7,
    'agosto': 8, 'septiembre': 9, 'setiembre': 9, 'octubre': 10, 'noviembre': 11, 'diciembre': 12,
  };

  static const _today = {'hoy', 'today', 'hoje', "aujourd'hui", 'heute', 'oggi'};

  static const _earlier = {
    'ayer', 'yesterday', 'ontem', 'hier', 'gestern', 'ieri',
    'lunes', 'martes', 'miércoles', 'miercoles', 'jueves', 'viernes', 'sábado', 'sabado', 'domingo',
    'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday',
    'segunda-feira', 'terça-feira', 'quarta-feira', 'quinta-feira', 'sexta-feira',
  };

  /// WhatsApp pone la hora en los chats de hoy; "Ayer", el día de la semana o la
  /// fecha en los demás.
  static ChatDay classify(String whenText, DateTime now) {
    final text = whenText
        .toLowerCase()
        .replaceAll(RegExp('[  ]'), ' ')
        .trim();
    if (text.isEmpty) return ChatDay.unknown;
    if (_time.hasMatch(text) || _today.contains(text)) return ChatDay.today;
    if (_earlier.contains(text)) return ChatDay.earlier;

    // "5 de diciembre de 2026" (así se ve la fecha de un chat antiguo)
    final long = _longDate.firstMatch(text);
    if (long != null) {
      final month = _months[long.group(2)!];
      if (month != null) {
        final year = long.group(3) == null ? now.year : int.parse(long.group(3)!);
        final day = int.parse(long.group(1)!);
        return (year == now.year && month == now.month && day == now.day) ? ChatDay.today : ChatDay.earlier;
      }
    }

    final date = _date.firstMatch(text);
    if (date != null) {
      final a = int.parse(date.group(1)!);
      final b = int.parse(date.group(2)!);
      var year = int.parse(date.group(3)!);
      if (year < 100) year += 2000;
      // Día/mes o mes/día según el teléfono: si de cualquiera de las dos formas
      // sale hoy, es hoy
      final isToday = year == now.year &&
          ((a == now.day && b == now.month) || (a == now.month && b == now.day));
      return isToday ? ChatDay.today : ChatDay.earlier;
    }
    return ChatDay.unknown;
  }
}

/// Por qué no se pudo leer la lista
enum WhatsAppUnreadResult {
  ok,

  /// El servicio de accesibilidad no está activado
  serviceOff,

  notInstalled,

  /// WhatsApp instalado pero sin configurar (sin número)
  notRegistered,

  /// El teléfono está bloqueado
  locked,

  /// No encontró el filtro "No leídos" (otro idioma o una versión sin filtro)
  filterNotFound,

  /// No llegó a la lista de chats
  listNotFound,

  timeout,

  /// Ya había una lectura en marcha
  busy,

  /// iPhone
  unsupported,
}

/// Lo que devolvió una lectura
class WhatsAppUnreadReading {
  final WhatsAppUnreadResult result;
  final List<UnreadChat> chats;

  /// WhatsApp quedó con el filtro "Todos" elegido (comprobado). Debe ser siempre `true`: si es
  /// `false`, el usuario tiene que saberlo y poder arreglarlo ("abre WhatsApp todos").
  final bool filterRestored;

  const WhatsAppUnreadReading(this.result, [this.chats = const [], this.filterRestored = true]);
}

/// Qué se dice de los chats leídos
class UnreadSummary {
  /// Máximo de chats que se nombran (decidido con el usuario)
  static const int maxChats = 5;

  /// Chats de hoy, del más reciente al más antiguo (como los ordena WhatsApp)
  final List<UnreadChat> today;

  /// Cuántos chats sin leer son de días anteriores
  final int earlierCount;

  /// Chats cuyo día no se pudo saber
  final int unknownCount;

  const UnreadSummary({required this.today, required this.earlierCount, required this.unknownCount});

  factory UnreadSummary.of(List<UnreadChat> chats, DateTime now) {
    final today = <UnreadChat>[];
    var earlier = 0;
    var unknown = 0;
    for (final chat in chats) {
      switch (ChatDayParser.classify(chat.whenText, now)) {
        case ChatDay.today:
          today.add(chat);
        case ChatDay.earlier:
          earlier++;
        case ChatDay.unknown:
          unknown++;
      }
    }
    return UnreadSummary(today: today, earlierCount: earlier, unknownCount: unknown);
  }

  /// Nombre apto para la voz: sin emojis ni símbolos (el sintetizador los deletrea)
  static String spokenName(String name) {
    final cleaned = name
        .replaceAll(RegExp(r"[^\p{L}\p{N}\s.,'-]", unicode: true), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? 'un chat' : cleaned;
  }

  /// La frase para la voz. Una sola, para no cortarse a sí misma.
  ///
  /// [lookedAtAll]: la lectura vio todo lo que había (si fue cortada por el
  /// límite de filas, se avisa de que puede haber más).
  String spoken({bool lookedAtAll = true}) {
    if (today.isEmpty && unknownCount > 0 && earlierCount == 0) {
      // No se supo el día de ninguno: mejor decirlo que afirmar "hoy"
      return 'Tienes mensajes sin leer, pero no he podido saber de qué día son.';
    }
    if (today.isEmpty) {
      return earlierCount > 0
          ? 'No tienes mensajes sin leer de hoy en WhatsApp. Tienes algunos de días anteriores.'
          : 'No tienes mensajes sin leer en WhatsApp.';
    }

    // Cuántos chats y sus nombres, nada más: decir también el número de mensajes de cada
    // uno alargaba mucho la frase (14 dic 2026, prueba real)
    final named = today.take(maxChats).map((c) => spokenName(c.name)).toList();
    final list = named.length == 1
        ? named.first
        : '${named.sublist(0, named.length - 1).join(', ')} y ${named.last}';

    // Si la lectura se cortó por el límite de filas, puede haber más de los que se contaron
    final prefix = lookedAtAll ? '' : 'al menos ';
    final chats = today.length == 1 ? '${prefix}un chat' : '$prefix${today.length} chats';

    return today.length > maxChats
        ? 'Hoy tienes mensajes sin leer de $chats. Los más recientes son: $list.'
        : 'Hoy tienes mensajes sin leer de $chats: $list.';
  }
}
