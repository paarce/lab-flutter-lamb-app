import 'package:flutter/foundation.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/search_destination.dart';

/// Parser simple de lenguaje natural basado en keywords
///
/// Reconoce comandos de voz usando coincidencia de palabras clave.
/// Prioridad: cancel > comandos específicos > unknown
class NLPParser {
  // Keywords para cada tipo de comando
  static const _helpKeywords = [
    'ayuda',
    'solicitar ayuda',
    'necesito ayuda',
    'ayúdame',
    'auxilio',
  ];

  static const _shareScreenKeywords = [
    'compartir pantalla',
    'comparte pantalla',
    'compartir mi pantalla',
    'share screen',
    'enseñar pantalla',
    'enseña pantalla',
    'mostrar pantalla',
    'muestra pantalla',
    'control remoto',
    'acceso remoto',
  ];

  /// "manda el código a María", "mándale el código de la sesión a Juan por
  /// WhatsApp", "pásale a mi hija el código". Contacto opcional (lo pregunta).
  static final _sendSessionCodePattern = RegExp(
    r'\b(?:m[aá]nda|env[ií]a|p[aá]sa|comp[aá]rte|comparte|dale|dile)\w*\s+'
    r'(?:a\s+(?<before>.+?)\s+)?'
    r'(?:el|ese|este|mi)\s+c[oó]digo(?:\s+de(?:\s+la)?\s+sesi[oó]n)?'
    r'(?:\s+por\s+whatsapp)?'
    r'(?:\s+(?:a|con|para)\s+(?<after>.+?))?[\s.!?]*$',
  );

  /// "repite el código", "dime el código otra vez", "cuál es el código"
  static final _repeatSessionCodePattern = RegExp(
    r'\b(?:rep[ií]t\w*|d[ií]me|d[ií]game|d[ií]ctame|cu[aá]l\s+es|lee\w*|escuchar|otra\s+vez)\b.*\bc[oó]digo\b'
    r'|\bc[oó]digo\b.*\botra\s+vez\b',
  );

  /// "termina la sesión", "deja de compartir la pantalla"
  static final _endShareSessionPattern = RegExp(
    r'\b(?:termin\w*|cierr\w*|finaliz\w*)\s+(?:la\s+|esta\s+|mi\s+)?sesi[oó]n\b'
    r'|\bdej\w*\s+de\s+compartir\b'
    r'|\bpar\w*\s+de\s+compartir\b'
    r'|\bno\s+compartas\b',
  );

  static const _whatsappKeywords = [
    'whatsapp',
    'abrir whatsapp',
    'abre whatsapp',
    'abrime whatsapp',
    'whats',
  ];

  /// Pantalla de contactos favoritos de WhatsApp
  static const _whatsappContactsKeywords = [
    'mis contactos',
    'contactos de whatsapp',
    'contactos favoritos',
    'agregar contacto',
    'anadir contacto',
    'añadir contacto',
  ];

  static const _imageReaderKeywords = [
    'leer fotos',
    'leer mis fotos',
    'lee mis fotos',
    'leer foto',
    'ver fotos',
    'ver mis fotos',
    'mis fotos',
    'abrir fotos',
    'abre fotos',
    'abrir galería',
    'abre galería',
    'galería',
    'galeria',
    'leer imagen',
    'leer imágenes',
    'ver imágenes',
  ];

  static const _contrastKeywords = [
    'contraste',
    'alto contraste',
    'activar contraste',
    'cambiar contraste',
  ];

  static const _cancelWords = {
    'cancelar', 'cancela', 'cancele', 'detener', 'detente', 'detén', 'parar', 'para', 'pare', 'basta',
  };

  /// "cancela", "detente", "para". Palabras enteras: antes se buscaba dentro de
  /// cada palabra ("reparar" o "preparar" contienen "parar"). Y "para" también es
  /// la preposición de "para compartir pantalla": solo cancela si casi no hay más
  /// ("para", "para ya").
  static bool _isCancel(String normalized) {
    final words = normalized
        .replaceAll(RegExp(r'[^\p{L}\s]', unicode: true), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    for (final word in words) {
      if (!_cancelWords.contains(word)) continue;
      if (word == 'para') {
        if (words.length <= 2) return true;
        continue;
      }
      return true;
    }
    return false;
  }

  /// Velocidad de la voz de la app (no el volumen)
  static const _speechSlowerKeywords = [
    'más despacio',
    'mas despacio',
    'habla despacio',
    'más lento',
    'mas lento',
    'habla más lento',
    'voz más lenta',
    'voz mas lenta',
  ];

  static const _speechFasterKeywords = [
    'más rápido',
    'mas rápido',
    'mas rapido',
    'más rapido',
    'habla rápido',
    'habla rapido',
    'voz más rápida',
    'voz mas rapida',
  ];

  static const _volumeUpKeywords = [
    'subir volumen',
    'sube volumen',
    'aumentar volumen',
    'aumenta volumen',
    'aumentar el volumen',
    'aumenta el volumen',
    'más volumen',
    'volumen arriba',
    'subir el volumen',
    'sube el volumen',
    'sube más el volumen',
    'subir más el volumen',
  ];

  static const _volumeDownKeywords = [
    'bajar volumen',
    'baja volumen',
    'disminuir volumen',
    'disminuye volumen',
    'disminuir el volumen',
    'disminuye el volumen',
    'menos volumen',
    'volumen abajo',
    'bajar el volumen',
    'baja el volumen',
    'baja más el volumen',
    'bajar más el volumen',
  ];

  static const _volumeMaxKeywords = [
    'volumen al máximo',
    'volumen máximo',
    'pon el volumen al máximo',
    'pon volumen al máximo',
    'sube el volumen al máximo',
    'volumen alto',
    'máximo volumen',
    'volumen completo',
  ];

  static const _volumeMinKeywords = [
    'volumen al mínimo',
    'volumen mínimo',
    'pon el volumen al mínimo',
    'pon volumen al mínimo',
    'silencio',
    'silenciar',
    'pon en silencio',
    'volumen cero',
    'sin volumen',
    'quitar volumen',
  ];

  static const _tutorialKeywords = [
    'tutorial',
    'guía',
    'instrucciones',
    'cómo usar',
    'cómo funciona',
    'explícame',
    'enséñame',
  ];

  static const _listCommandsKeywords = [
    'qué puedo decir',
    'comandos disponibles',
    'qué comandos hay',
    'lista de comandos',
    'qué puedo hacer',
    'comandos',
  ];

  // Lista completa de comandos
  static const _listAllCommandsKeywords = [
    'todos los comandos',
    'lista completa',
    'todos',
  ];

  // Categorías de comandos (prefijo "comandos de" para evitar conflictos)
  static const _categoryAssistanceKeywords = [
    'comandos de asistencia',
    'comandos asistencia',
  ];

  static const _categoryWhatsappKeywords = [
    'comandos de whatsapp',
    'comandos whatsapp',
  ];

  static const _categoryVolumeKeywords = [
    'comandos de volumen',
    'comandos volumen',
  ];

  static const _categoryInfoKeywords = [
    'comandos de información',
    'comandos información',
    'comandos de info',
    'comandos info',
  ];

  static const _categoryHealthKeywords = [
    'comandos de salud',
    'comandos salud',
  ];

  static const _categorySettingsKeywords = [
    'comandos de ajustes',
    'comandos ajustes',
    'comandos de configuración',
    'comandos configuración',
  ];

  // Sistema (NUEVO)
  static const _timeKeywords = [
    'qué hora es',
    'qué hora',
    'hora',
    'dime la hora',
  ];

  static const _dateKeywords = [
    'qué día es hoy',
    'qué día es',
    'fecha',
    'día de hoy',
    'fecha de hoy',
  ];

  static const _batteryKeywords = [
    'cuánta batería',
    'nivel de batería',
    'batería',
    'pila',
    'cuánta pila',
  ];

  // Social (LIMITADO - NUEVO)
  static const _thankYouKeywords = [
    'gracias',
    'muchas gracias',
    'te agradezco',
  ];

  static const _goodbyeKeywords = [
    'adiós',
    'chau',
    'chao',
    'hasta luego',
    'nos vemos',
  ];

  // Saludos sin objetivo (detectar para rechazar)
  static const _greetingKeywords = [
    'hola',
    'buenas tardes',
    'buenas noches',
  ];

  /// "ponme al día", "buenos días", "empezar el día", "resumen del día"...
  ///
  /// "Buenos días" lanza la rutina en vez de rechazarse como conversación. Las
  /// otras fórmulas de saludo (hola, buenas tardes/noches) siguen siendo un saludo
  /// amable que enseña la frase estándar.
  static final _startTheDayPattern = RegExp(
    r'pon(?:me|nos)\s+(?:al|el)\s+d[ií]a|buenos\s+d[ií]as|buen\s+d[ií]a'
    r'|(?:empe\w*|empie\w*|comenz\w*|comien\w*|inici\w*)\s+(?:el|mi)\s+d[ií]a'
    r'|resumen\s+del\s+d[ií]a|qu[eé]\s+hay\s+de\s+nuevo',
  );

  // ---- "abre la opción 4", "opción 4, 1", "la segunda opción" ----

  static const _numberWords = {
    'uno': 1, 'una': 1, 'un': 1, 'primero': 1, 'primera': 1,
    'dos': 2, 'segundo': 2, 'segunda': 2,
    'tres': 3, 'tercero': 3, 'tercera': 3,
    'cuatro': 4, 'cuarto': 4, 'cuarta': 4,
    'cinco': 5, 'quinto': 5, 'quinta': 5,
    'seis': 6, 'sexto': 6, 'sexta': 6,
    'siete': 7, 'séptimo': 7, 'séptima': 7, 'septimo': 7, 'septima': 7,
    'ocho': 8, 'octavo': 8, 'octava': 8,
    'nueve': 9, 'noveno': 9, 'novena': 9,
  };

  static const _numberToken = r'\b(?:\d{1,3}|uno|una|un|dos|tres|cuatro|cinco|seis|siete|ocho|nueve'
      r'|primer[oa]|segund[oa]|tercer[oa]|cuart[oa]|quint[oa]|sext[oa]|s[eé]ptim[oa]|octav[oa]|noven[oa])\b';

  /// Entre dos números: "y", "luego", "después", "punto", una coma, un guion...
  static const _connector = r'(?:[\s,.\-]|y|luego|despu[eé]s|entonces|punto|coma|la|el|en|opci[oó]n|n[uú]mero|bot[oó]n)*';

  /// Con la palabra "opción": "opción 4", "opción 4 y luego 1", "la opción cuatro uno"
  static final _menuKeywordPattern = RegExp(
    r'(?:opci[oó]n(?:es)?|n[uú]mero|bot[oó]n)\s+(' + _numberToken + r'(?:' + _connector + _numberToken + r')*)',
  );

  /// Ordinal delante: "la segunda opción", "la primera"
  static final _menuOrdinalPattern = RegExp(r'\b(?:la|el)\s+(primer[oa]|segund[oa]|tercer[oa]|cuart[oa]|quint[oa]|sext[oa]|s[eé]ptim[oa]|octav[oa]|noven[oa])\s+opci[oó]n');

  /// Sin la palabra "opción", con un verbo: "abre el 4 y luego el 1", "pulsa la 2"
  static final _menuVerbPattern = RegExp(
    r'\b(?:abre|abrir|[aá]brela|pulsa|pulsar|toca|tocar|elige|elegir|selecciona|seleccionar|entra\s+(?:en|a)|ve\s+a|ir\s+a|vete\s+a)'
    r'\s+(?:en\s+|a\s+)?(?:la\s+|el\s+)?(' + _numberToken + r'(?:' + _connector + _numberToken + r')*)\s*$',
  );

  /// Números de una frase de menú: [4, 1]. Vacío si no es una orden de menú.
  /// Máximo 3 niveles (categoría, opción, botón).
  static List<int> parseMenuPath(String normalized) {
    final ordinal = _menuOrdinalPattern.firstMatch(normalized);
    if (ordinal != null) return [_numberWords[ordinal.group(1)!]!];

    final match = _menuKeywordPattern.firstMatch(normalized) ?? _menuVerbPattern.firstMatch(normalized);
    if (match == null) return const [];

    final numbers = <int>[];
    for (final token in RegExp(_numberToken).allMatches(match.group(1)!)) {
      final text = token.group(0)!;
      final word = _numberWords[text];
      if (word != null) {
        numbers.add(word);
      } else if (text.length > 1 && !text.contains('0')) {
        // El reconocedor a veces junta los números: "41" por "cuatro, uno"
        numbers.addAll(text.split('').map(int.parse));
      } else {
        numbers.add(int.parse(text));
      }
    }
    if (numbers.isEmpty || numbers.length > 3 || numbers.any((n) => n < 1)) return const [];
    return numbers;
  }

  /// "abre WhatsApp todos", "whatsapp todos los chats", "quita el filtro de whatsapp", "arregla whatsapp"
  static final _whatsAppAllPattern = RegExp(
    r'whatsapp\s+(?:en\s+)?(?:todos|todo)\b'
    r'|(?:todos\s+los\s+chats|todas\s+las\s+conversaciones)'
    r'|(?:quita|quitar|borra|borrar|elimina|desactiva)\w*\s+(?:el\s+)?filtro'
    r'|(?:arregla|arreglar|repara|reparar|restablece|restablecer)\w*\s+(?:el\s+)?(?:whatsapp|filtro)',
  );

  /// "chats sin leer", "mensajes sin leer de WhatsApp", "quién me ha escrito" (Funcionalidad 14)
  static final _whatsAppUnreadPattern = RegExp(
    r'qui[eé]n(?:es)?\s+me\s+(?:ha|han)\s+escrito'
    r'|alguien\s+me\s+(?:ha\s+)?escrito'
    r'|tengo\s+(?:algún\s+)?mensaje'
    // "qué me han escrito", "quién me escribió", "de quién son las notificaciones pendientes"
    r'|qu[eé]\s+me\s+(?:han|ha)\s+(?:escrito|mandado|enviado)'
    r'|qui[eé]n(?:es)?\s+me\s+(?:escribi[oó]|escribe|mand[oó]|ha\s+mandado)'
    r'|notificaci[oó]n(?:es)?\s+(?:pendientes?\s+)?(?:de|del|en)\s+(?:mi\s+)?(?:whats?app|wasap|g[uü]asap)'
    r'|notificaci[oó]n(?:es)?(?:\s+\S+){0,3}\s+pendientes?'
    r'|mensajes?(?:\s+\S+){0,2}\s+pendientes?'
    r'|mensajes?\s+nuevos?'
    // "léeme los chats que tengo pendientes" (el reconocimiento a veces quita la "s":
    // "leme los chat que tengo pendiente"), "los chats nuevos", "cuántos chats tengo"
    r'|chats?(?:\s+\S+){0,3}\s+pendientes?'
    r'|chats?\s+nuevos?'
    r'|cu[aá]ntos\s+(?:chats|mensajes)\s+tengo'
    r'|algo\s+nuevo\s+en\s+(?:mi\s+)?(?:whats?app|wasap|g[uü]asap)'
    r'|(?:me\s+)?(?:han|ha)\s+escrito\s+(?:hoy|por\s+whatsapp)'
    // "revisa mis whatsapps", "mira los chats", "comprueba mis mensajes"
    r'|(?:revisa|revisar|mira|mirar|comprueba|comprobar|chequea|chequear)\w*\s+'
    r'(?:mis\s+|los\s+|las\s+|el\s+|mi\s+)?(?:whats?apps?|wasaps?|guasaps?|g[uü]asaps?|mensajes|chats|conversaciones)',
  );

  /// "sin leer" / "no leídos" / "por leer": junto a cualquier palabra de WhatsApp, en el orden que sea
  /// ("revisa mis WhatsApps sin leer", "qué chats tengo sin leer", "los no leídos de whatsapp")
  static final _unreadWord = RegExp(
      r'sin\s+leer|no\s+(?:(?:he|hemos|tengo)\s+)?le[ií]d[oa]s?|por\s+leer|pendientes?\s+de\s+leer');
  static final _whatsAppContext =
      RegExp(r'whats?app|wasap|g[uü]asap|watsap|mensajes?|chats?|conversaci|grupos?');

  /// Palabras que indican que se pide un chat o una llamada (no un comando del sistema)
  static final _chatWord = RegExp(r'\b(?:chat|mensaje|whats?app|wasap|llam\w*|ubic\w*|ubíc\w*|conversaci\w*)');

  static bool _isWhatsAppUnread(String normalized) =>
      (_unreadWord.hasMatch(normalized) && _whatsAppContext.hasMatch(normalized)) ||
      _whatsAppUnreadPattern.hasMatch(normalized);

  /// "actualiza la app", "instala la actualización", "pon la versión nueva"
  static final _installAppUpdatePattern = RegExp(
    r'(?:actualiz\w*|instal\w*|pon\w*|descarg\w*)\s+(?:la\s+|esta\s+|mi\s+)?'
    r'(?:app|aplicaci[oó]n|lamb|actualizaci[oó]n|(?:nueva\s+)?versi[oó]n(?:\s+nueva)?)',
  );

  /// "busca actualizaciones", "hay una versión nueva", "tengo la última versión"
  static final _checkAppUpdatePattern = RegExp(
    r'busca\w*\s+(?:una\s+|alguna\s+)?(?:actualizaci[oó]n|actualizaciones|versi[oó]n\s+nueva|nueva\s+versi[oó]n)'
    r'|hay\s+(?:alguna\s+|una\s+)?(?:actualizaci[oó]n|actualizaciones|versi[oó]n\s+nueva|nueva\s+versi[oó]n)'
    r'|(?:tengo|tienes)\s+(?:la\s+)?[uú]ltima\s+versi[oó]n'
    r'|(?:comprueba|revisa|mira)\w*\s+(?:si\s+hay\s+)?(?:actualizaciones?|versi[oó]n\s+nueva)',
  );

  /// "mis fotos de salud", "mis medicinas", "lee mis recetas": las fotos de Salud
  /// guardadas (13.3). Va antes que leer una medicina con la cámara: "mis" +
  /// plural son las guardadas.
  static final _healthPhotosPattern = RegExp(
    r'\bmis\s+(?:fotos\s+de\s+(?:salud|(?:las\s+|los\s+)?(?:medicinas|informes|recetas|an[aá]lisis))'
    r'|medicinas|medicamentos|informes|recetas|an[aá]lisis)\b',
  );

  // ---- Salud: medicinas e informes dichos de muchas formas (13.1 / 13.2) ----
  //
  // No hay registros de voz de Salud todavía: las frases salen de cómo se habla
  // (el usuario es de Venezuela: "remedio", "récipe") y de pedidos como "quiero identificar
  // una medicina", "no leo bien la medicina, ayúdame" o "quiero que me expliques un informe".

  /// Lo que se puede fotografiar para leer: caja, frasco, pastilla...
  static const _medNoun =
      r'(?:medicinas?|medicamentos?|medicaci[oó]n|remedios?|pastill\S*|p[ií]ldoras?|tabletas?|comprimidos?|'
      r'c[aá]psulas?|jarabes?|gotas|gotitas|frasc\S*|bl[ií]ster\S*|ampollas?|pomadas?|inyecci\S+|caja\s+de\s+\S+|(?:la\s+)?caja)';

  /// Artículo o posesivo opcional ("la", "mi", "esta", "un"...)
  static const _det = r'(?:(?:el|la|los|las|un|una|este|esta|estos|estas|ese|esa|mi|mis|tu|su)\s+)?';

  /// Informes, recetas, análisis...
  static const _docNoun =
      r'(?:informes?(?:\s+m[eé]dic\S*)?|recetas?(?:\s+m[eé]dica)?|r[eé]cipes?|an[aá]lisis(?:\s+de\s+\S+)?|'
      r'resultados?\s+de\s+(?:laboratorio|an[aá]lisis|ex[aá]menes?)|ex[aá]menes\s+(?:m[eé]dicos|de\s+\S+)|'
      r'[oó]rdenes?\s+m[eé]dicas?|documentos?\s+m[eé]dicos?|historia\s+cl[ií]nica|diagn[oó]stico|'
      r'papel(?:es)?\s+(?:del|de\s+la|que\s+me\s+(?:dio|dieron|mand\S+|puso\S*))\s*(?:m[eé]dic\S*|doctor\S*|hospital|cl[ií]nica|laboratorio)?)';

  /// Verbo de hacer una foto: "tomarle una foto a", "hazle una foto", "fotografía"
  static const _photoOf =
      r'(?:(?:tom\S*|hac\S*|sac\S*|tir\S*|echa\S*)\s+(?:una\s+|la\s+|otra\s+)?(?:foto|fotograf\S*)'
      r'|(?:foto|fotograf\S*))(?:\s+\S+){0,2}?\s+(?:a|al|de|del|para)\s+';

  /// "no leo bien", "no puedo leer", "no veo bien la letra de", "no entiendo"
  static const _cantRead =
      r'no\s+(?:leo|veo|alcanzo\s+a\s+leer|puedo\s+leer|logro\s+leer|entiendo|se\s+lee)(?:\s+(?:bien|nada|casi\s+nada|muy\s+bien))?'
      r'(?:\s+(?:la\s+letra|lo\s+que\s+(?:dice|pone)))?(?:\s+(?:de|del|en))?\s+';

  /// "ayúdame con / a leer / a entender"
  static const _helpWith = r'ay[uú]d\S*(?:\s+\S+){0,2}?\s+(?:con|a\s+leer|a\s+entender|a\s+identificar|a\s+reconocer|en)\s+';

  /// Pedir que se explique o se entienda lo que dice. Se lee tal cual; el comando lo marca
  /// para avisar de que no se puede explicar (regla de oro de Salud: no se dan consejos).
  static final _explainWord = RegExp(
    r'\bexpl\S*|\binterpret\S*|\btraduc\S*|\bentender\b|\bsignific\S*|\bquiere\s+decir\b',
  );

  /// "qué dicen mis análisis", "quiero entender mis análisis", "no entiendo mis recetas": con
  /// "mis" y un plural, pero es leer lo que se tiene delante, no abrir las fotos guardadas
  static final _wantsToReadOrUnderstand = RegExp(
    r'qu[eé]\s+(?:dice|dicen|pone|ponen|significa|significan)|\bexpl\S*|\bentender\b|\binterpret\S*|\bno\s+(?:leo|veo|entiendo)\b',
  );

  /// "qué medicina es esta", "lee la caja de pastillas", "identifícame esta pastilla",
  /// "quiero tomarle la foto a mi medicina", "no leo bien la medicina, ayúdame",
  /// "para qué sirve esta pastilla", "cómo se toma esta medicina" (Salud, 13.2). Abre la
  /// cámara guiada; la lectura solo dice lo que pone el envase.
  static final _readMedicinePattern = RegExp(
    // leer / identificar / reconocer / explicar / decir qué es: + la medicina
    r'\b(?:l[eé]e\S*|lea|leer|identif[ií]c\S*|reconoc\S*|expl\S*|descifr\S*)\s+' + _det + _medNoun +
    r'|qu[eé]\s+(?:' + _medNoun + r')\s+(?:es|son)\b'
    r'|qu[eé]\s+(?:es|son|dice|dicen|pone|ponen)\s+' + _det + _medNoun +
    r'|(?:dime|d[ií]game|cu[eé]ntame)\s+qu[eé]\s+(?:es|dice|pone)\s+' + _det + _medNoun +
    r'|para\s+qu[eé]\s+(?:sirve|sirven|es|son)\s+' + _det + _medNoun +
    r'|(?:c[oó]mo|cu[aá]ndo|cu[aá]nto|cu[aá]ntas?|cu[aá]ntos?)\s+(?:se\s+)?(?:toma|tomo|tomar|debo\s+tomar|tengo\s+que\s+tomar)\S*\s+' + _det + _medNoun +
    r'|(?:cu[aá]ntas?|cu[aá]ntos?)\s+' + _medNoun + r'\s+(?:debo|tengo\s+que|puedo|se\s+toman|se\s+deben)\b'
    r'|quiero\s+(?:identificar|reconocer|saber\s+qu[eé]\s+es)\s+' + _det + _medNoun +
    r'|\bfotograf\S*\s+' + _det + _medNoun +
    r'|' + _photoOf + _det + _medNoun +
    r'|' + _cantRead + _det + _medNoun +
    r'|' + _helpWith + _det + _medNoun,
  );

  /// "lee el informe", "léeme la receta", "quiero que me expliques un informe médico",
  /// "no entiendo mis análisis", "qué me puso el médico en el papel" (Salud, 13.1)
  static final _readHealthDocumentPattern = RegExp(
    r'\b(?:l[eé]e\S*|lea|leer|expl\S*|interpret\S*|traduc\S*|descifr\S*)\s+' + _det + _docNoun +
    r'|\b(?:l[eé]e\S*|lea|leer)\s+' + _det + r'resultados?\b' +
    r'|qu[eé]\s+(?:dice|dicen|pone|ponen|significa|significan|quiere\s+decir)\s+' + _det + _docNoun +
    r'|(?:dime|d[ií]game|cu[eé]ntame)\s+qu[eé]\s+(?:dice|dicen|pone|ponen)\s+' + _det + _docNoun +
    r'|qu[eé]\s+me\s+(?:ha\s+|han\s+)?(?:puesto|puso|mandado|mand[oó]|recetado|recet[oó]|escrito|escribi[oó]|dicho|dijo)\s+(?:el\s+|la\s+)?(?:m[eé]dic\S*|doctor\S*)'
    r'|quiero\s+(?:saber|ver|entender|que\s+me\s+(?:leas|expliques|digas|ayudes\s+a\s+entender))\s+(?:qu[eé]\s+(?:dice|pone)\s+)?' + _det + _docNoun +
    r'|\bfotograf\S*\s+' + _det + _docNoun +
    r'|' + _photoOf + _det + _docNoun +
    r'|' + _cantRead + _det + _docNoun +
    r'|' + _helpWith + _det + _docNoun,
  );

  /// "reinicia / resetea / reconecta los datos (móviles) / el internet / la señal",
  /// "apaga y enciende los datos"
  static final _resetMobileDataPattern = RegExp(
    r'(?:reinicia\w*|reinicie\w*|resete\w*|reconect\w*|refresc\w*)\s+'
    r'(?:(?:los|mis|el|la|mi|tus|tu)\s+)?(?:datos|internet|señal|senal|conexión|conexion)'
    r'|(?:apaga\w*|apagar|desactiva\w*)\s+y\s+(?:enciende\w*|prende\w*|activa\w*|encender|prender)'
    r'\s+(?:los\s+|mis\s+)?datos',
  );

  /// "busca en YouTube recetas de arepas", "pon en youtube música", "busca vídeos de..."
  /// (el nombre de la app sale de [SearchDestinations]). Grupo 1: lo que se busca.
  static final _searchOnAppPattern = RegExp(
    r'(?:busca\w*|pon\w*|encuentra\w*|quiero\s+ver)\s+(?:en|por)\s+'
    '(?:${SearchDestinations.namesPattern})\\b\\s*(.*)',
  );

  /// "busca vídeos de recetas": sin decir la app, se asume la primera (YouTube)
  static final _searchVideosPattern = RegExp(
    r'(?:busca\w*|pon\w*|encuentra\w*)\s+v[ií]deos?\s+(?:de|sobre)\s+(.+)',
  );

  /// Solo el nombre de la app ("youtube", "abre youtube"): se pregunta qué buscar
  static final _openAppPattern = RegExp(
    r'^(?:(?:abre|abrir|pon|poner|ve\s+a|ir\s+a)\s+)?(?:' +
        SearchDestinations.namesPattern +
        r')\s*\W*$',
  );

  static VoiceCommand? _parseSearchOnApp(String normalized, String original) {
    final search = _searchOnAppPattern.firstMatch(normalized);
    if (search != null) {
      final destination = SearchDestinations.mentionedIn(normalized) ?? SearchDestinations.all.first;
      final query = cleanSearchQuery(search.group(1));
      return VoiceCommand.now(
        type: CommandType.searchOnApp,
        originalText: original,
        parameters: {'app': destination.id, if (query.isNotEmpty) 'query': query},
      );
    }
    final videos = _searchVideosPattern.firstMatch(normalized);
    if (videos != null) {
      final query = cleanSearchQuery(videos.group(1));
      if (query.isNotEmpty) {
        return VoiceCommand.now(
          type: CommandType.searchOnApp,
          originalText: original,
          parameters: {'app': SearchDestinations.all.first.id, 'query': query},
        );
      }
    }
    if (_openAppPattern.hasMatch(normalized)) {
      final destination = SearchDestinations.mentionedIn(normalized) ?? SearchDestinations.all.first;
      return VoiceCommand.now(
        type: CommandType.searchOnApp,
        originalText: original,
        parameters: {'app': destination.id},
      );
    }
    return null;
  }

  /// ¿Es solo una orden de cancelar? ("cancelar", "no", "nada"). Distinto de
  /// [parse]: allí "para" dentro de una frase ("recetas para cenar") ya cancela.
  static bool isCancelOnly(String text) {
    final t = cleanSearchQuery(text).toLowerCase();
    return const ['cancelar', 'cancela', 'detener', 'parar', 'para', 'no', 'nada', 'déjalo', 'olvídalo']
        .contains(t);
  }

  /// Deja un texto de búsqueda limpio: sin la puntuación que añade la transcripción
  /// ni el "por favor" final.
  static String cleanSearchQuery(String? text) {
    var q = (text ?? '')
        .replaceAll(RegExp(r'[.,;:!?¿¡"“”«»]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    q = q
        .replaceFirst(RegExp(r'\s+por favor$', caseSensitive: false), '')
        .replaceFirst(RegExp(r'^por favor\s+', caseSensitive: false), '')
        .trim();
    return q;
  }

  /// Parsea texto reconocido por STT y retorna el comando identificado
  ///
  /// [recognizedText] Texto transcrito por el servicio de STT
  ///
  /// Retorna [VoiceCommand] con tipo identificado y texto original
  static VoiceCommand parse(String recognizedText) {
    final normalized = recognizedText.toLowerCase().trim();

    // DEBUG: Mostrar texto normalizado
    debugPrint('🔎 [NLPParser] Parsing: "$normalized"');

    // Prioridad 0: buscar en otra app ("busca en YouTube ..."). Va antes que todo lo
    // demás: lo que se busca puede contener cualquier palabra clave ("para",
    // "hora", "batería"...) y no debe confundirse con otro comando.
    final search = _parseSearchOnApp(normalized, recognizedText);
    if (search != null) return search;

    // Prioridad 0: "abre la opción 4 1": navega el menú según dónde esté el usuario.
    // Antes que todo lo demás: los números no deben confundirse con volumen, etc.
    final menuPath = parseMenuPath(normalized);
    if (menuPath.isNotEmpty) {
      return VoiceCommand.now(
        type: CommandType.openMenuOption,
        originalText: recognizedText,
        parameters: {'path': menuPath},
      );
    }

    // Prioridad 0a: mandar el código de Compartir pantalla a un contacto. Antes que
    // "WhatsApp" y que los comandos de chat.
    final sendCode = _sendSessionCodePattern.firstMatch(normalized);
    if (sendCode != null) {
      final name = _cleanContactName(sendCode.namedGroup('after') ?? sendCode.namedGroup('before'));
      return VoiceCommand.now(
        type: CommandType.sendSessionCode,
        originalText: recognizedText,
        parameters: name == null ? null : {'contact': name},
      );
    }

    // Prioridad 0a: repetir el código de Compartir pantalla ("repite el código")
    if (_repeatSessionCodePattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.repeatSessionCode,
        originalText: recognizedText,
      );
    }

    // Prioridad 0a: terminar Compartir pantalla ("termina la sesión")
    if (_endShareSessionPattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.endShareSession,
        originalText: recognizedText,
      );
    }

    // Prioridad 0a: WhatsApp con todos los chats (antes que "WhatsApp" a secas y que "chats sin leer").
    if (_whatsAppAllPattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.openWhatsAppAll,
        originalText: recognizedText,
      );
    }

    // Prioridad 0a: chats de WhatsApp sin leer. Antes que "WhatsApp" a secas (que
    // abre la aplicación) y que cancelar.
    if (_isWhatsAppUnread(normalized)) {
      return VoiceCommand.now(
        type: CommandType.whatsAppUnread,
        originalText: recognizedText,
      );
    }

    // Prioridad 0a: actualizar lamb. Instalar antes que buscar ("instala la actualización").
    if (_installAppUpdatePattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.installAppUpdate,
        originalText: recognizedText,
      );
    }
    if (_checkAppUpdatePattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.checkAppUpdate,
        originalText: recognizedText,
      );
    }

    // Prioridad 0b: Salud ("qué medicina es esta", "lee la receta"). Antes de
    // cancelar ("para qué sirve esta pastilla" contiene "para") y del lector de
    // fotos: aquí se hace la foto en el momento con la cámara guiada.
    if (_healthPhotosPattern.hasMatch(normalized) && !_wantsToReadOrUnderstand.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.openHealthPhotos,
        originalText: recognizedText,
      );
    }
    // "Explícame...": se lee tal cual y se avisa de que no se puede explicar (`explain`)
    final wantsExplanation = _explainWord.hasMatch(normalized);
    if (_readMedicinePattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.readMedicine,
        originalText: recognizedText,
        parameters: wantsExplanation ? {'explain': true} : null,
      );
    }
    if (_readHealthDocumentPattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.readHealthDocument,
        originalText: recognizedText,
        parameters: wantsExplanation ? {'explain': true} : null,
      );
    }

    // Prioridad 1: Comando cancelar (puede interrumpir otros comandos)
    if (_isCancel(normalized)) {
      return VoiceCommand.now(
        type: CommandType.cancel,
        originalText: recognizedText,
      );
    }

    // Prioridad 1a: pedir un chat o una llamada por el nombre ("abre el chat de Pilar",
    // "ubícame a Pilar", "llama a Pilar por WhatsApp"). Antes que los comandos del
    // sistema, que buscan palabras sueltas dentro de otras: "Pilar" contiene "pila"
    // (batería) y dejaba a ese contacto inalcanzable.
    if (_chatWord.hasMatch(normalized)) {
      final chatContact = _extractContactName(normalized);
      if (chatContact != null) {
        return VoiceCommand.now(
          type: CommandType.openWhatsApp,
          originalText: recognizedText,
          parameters: {'contact': chatContact},
        );
      }
    }

    // Prioridad 1a: "ponme al día" / "buenos días". Va antes que hora y fecha: la
    // rutina las incluye, y el comando de hora salta con cualquier frase que
    // contenga "hora" (también "ahora").
    if (_startTheDayPattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.startTheDay,
        originalText: recognizedText,
      );
    }

    // Prioridad 1b: reiniciar los datos móviles ("resetea los datos móviles").
    // Va antes que los de sistema: no comparte palabras con ellos y es un
    // comando que hace falta justo cuando no hay internet (lo entiende este
    // parser local, sin la IA de respaldo).
    if (_resetMobileDataPattern.hasMatch(normalized)) {
      return VoiceCommand.now(
        type: CommandType.resetMobileData,
        originalText: recognizedText,
      );
    }

    // Prioridad 2: Comandos de Sistema (NUEVO)
    if (_matchesAny(normalized, _timeKeywords)) {
      return VoiceCommand.now(
        type: CommandType.getTime,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _dateKeywords)) {
      return VoiceCommand.now(
        type: CommandType.getDate,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _batteryKeywords)) {
      return VoiceCommand.now(
        type: CommandType.getBatteryLevel,
        originalText: recognizedText,
      );
    }

    // Prioridad 3: Respuestas Sociales (LIMITADO - NUEVO)
    if (_matchesAny(normalized, _thankYouKeywords)) {
      return VoiceCommand.now(
        type: CommandType.thankYou,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _goodbyeKeywords)) {
      return VoiceCommand.now(
        type: CommandType.goodbye,
        originalText: recognizedText,
      );
    }

    // Prioridad 4: Contraste
    if (_matchesAny(normalized, _contrastKeywords)) {
      return VoiceCommand.now(
        type: CommandType.toggleContrast,
        originalText: recognizedText,
      );
    }

    // Prioridad 5: Volumen
    // Sub-prioridad 5a: Comandos absolutos (máximo/mínimo antes que incrementales)
    if (_matchesAny(normalized, _volumeMaxKeywords)) {
      return VoiceCommand.now(
        type: CommandType.setVolumeMax,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _volumeMinKeywords)) {
      return VoiceCommand.now(
        type: CommandType.setVolumeMin,
        originalText: recognizedText,
      );
    }

    // Sub-prioridad 5b: Porcentaje específico (antes que incrementales)
    final percentageMatch = _parseVolumePercentage(normalized);
    if (percentageMatch != null) {
      return VoiceCommand.now(
        type: CommandType.setVolumePercentage,
        originalText: recognizedText,
        parameters: {'percentage': percentageMatch},
      );
    }

    // Sub-prioridad 5c: Comandos incrementales
    // Velocidad de la voz (antes del volumen: "más rápido" no es "más fuerte")
    if (_matchesAny(normalized, _speechSlowerKeywords)) {
      return VoiceCommand.now(
        type: CommandType.decreaseSpeechSpeed,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _speechFasterKeywords)) {
      return VoiceCommand.now(
        type: CommandType.increaseSpeechSpeed,
        originalText: recognizedText,
      );
    }

    if (_matchesAny(normalized, _volumeUpKeywords)) {
      return VoiceCommand.now(
        type: CommandType.adjustVolumeUp,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _volumeDownKeywords)) {
      return VoiceCommand.now(
        type: CommandType.adjustVolumeDown,
        originalText: recognizedText,
      );
    }

    // Prioridad 6: Tutorial
    if (_matchesAny(normalized, _tutorialKeywords)) {
      return VoiceCommand.now(
        type: CommandType.playTutorial,
        originalText: recognizedText,
      );
    }

    // Prioridad 7: Listar comandos por categoría (antes de listCommands genérico)
    // 7a: Todos los comandos (lista completa)
    if (_matchesAny(normalized, _listAllCommandsKeywords)) {
      return VoiceCommand.now(
        type: CommandType.listAllCommands,
        originalText: recognizedText,
      );
    }

    // 7b: Categorías específicas (antes de "comandos" genérico)
    if (_matchesAny(normalized, _categoryAssistanceKeywords)) {
      return VoiceCommand.now(
        type: CommandType.listCategoryAssistance,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _categoryWhatsappKeywords)) {
      return VoiceCommand.now(
        type: CommandType.listCategoryWhatsapp,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _categoryVolumeKeywords)) {
      return VoiceCommand.now(
        type: CommandType.listCategoryVolume,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _categoryInfoKeywords)) {
      return VoiceCommand.now(
        type: CommandType.listCategoryInfo,
        originalText: recognizedText,
      );
    }
    if (_matchesAny(normalized, _categoryHealthKeywords)) {
      return VoiceCommand.now(
        type: CommandType.listCategoryHealth,
        originalText: recognizedText,
      );
    }

    if (_matchesAny(normalized, _categorySettingsKeywords)) {
      return VoiceCommand.now(
        type: CommandType.listCategorySettings,
        originalText: recognizedText,
      );
    }

    // 7c: Intro de categorías (genérico)
    if (_matchesAny(normalized, _listCommandsKeywords)) {
      return VoiceCommand.now(
        type: CommandType.listCommands,
        originalText: recognizedText,
      );
    }

    // Prioridad 8: Compartir pantalla (antes de ayuda genérica)
    if (_matchesAny(normalized, _shareScreenKeywords)) {
      return VoiceCommand.now(
        type: CommandType.shareScreen,
        originalText: recognizedText,
      );
    }

    // Prioridad 9: Ayuda
    if (_matchesAny(normalized, _helpKeywords)) {
      return VoiceCommand.now(
        type: CommandType.requestHelp,
        originalText: recognizedText,
      );
    }

    // Prioridad 10: Lector de fotos (antes de WhatsApp para que
    // "ver fotos de whatsapp" abra la galería)
    if (_matchesAny(normalized, _imageReaderKeywords)) {
      return VoiceCommand.now(
        type: CommandType.openImageReader,
        originalText: recognizedText,
      );
    }

    // Prioridad 10a: Contactos de WhatsApp (antes de la regla general de
    // WhatsApp: "contactos de whatsapp" también contiene "whatsapp")
    if (_matchesAny(normalized, _whatsappContactsKeywords)) {
      return VoiceCommand.now(
        type: CommandType.openWhatsAppContacts,
        originalText: recognizedText,
      );
    }

    // Prioridad 10b: WhatsApp (con extracción del nombre del contacto)
    if (_matchesAny(normalized, _whatsappKeywords)) {
      // Try to extract contact name from the command
      final contactName = _extractContactName(normalized);

      return VoiceCommand.now(
        type: CommandType.openWhatsApp,
        originalText: recognizedText,
        parameters: contactName != null ? {'contact': contactName} : null,
      );
    }

    // Prioridad 10c: Comandos de chat con nombre de contacto (sin la palabra
    // "whatsapp"): "chat de María", "hablar con Juan"
    final chatContactName = _extractContactName(normalized);
    if (chatContactName != null) {
      return VoiceCommand.now(
        type: CommandType.openWhatsApp,
        originalText: recognizedText,
        parameters: {'contact': chatContactName},
      );
    }

    // Prioridad 11: Saludos sin objetivo (rechazar conversaciones)
    if (_matchesAny(normalized, _greetingKeywords)) {
      // DEBUG: Mostrar que se detectó saludo
      debugPrint('👋 [NLPParser] GREETING DETECTED: "$normalized" → conversationRejected');
      return VoiceCommand.now(
        type: CommandType.conversationRejected,
        originalText: recognizedText,
      );
    }

    // Prioridad 12: Comando no reconocido
    // DEBUG: Mostrar que no se reconoció nada
    debugPrint('❓ [NLPParser] NO MATCH: "$normalized" → unknown');
    return VoiceCommand.now(
      type: CommandType.unknown,
      originalText: recognizedText,
    );
  }

  /// Verifica si el texto contiene alguna de las keywords
  ///
  /// Usa coincidencia parcial (contains) para flexibilidad
  static bool _matchesAny(String text, List<String> keywords) {
    return keywords.any((keyword) {
      if (!text.contains(keyword)) return false;
      // Las palabras cortas sueltas ("pila", "hora", "hola") se buscaban dentro de otras:
      // "Pilar" contiene "pila" y "ahora" contiene "hora". Esas deben ser palabra entera
      // (con plural). Las frases y las palabras largas siguen buscándose como antes.
      if (keyword.contains(' ') || keyword.length > 5) return true;
      return RegExp('(?<![\\p{L}])${RegExp.escape(keyword)}(?:s|es)?(?![\\p{L}])', unicode: true).hasMatch(text);
    });
  }

  /// Extracts a contact name from chat-related commands
  ///
  /// Supported patterns:
  /// - "chat de María" → "María"
  /// - "hablar con Juan" → "Juan"
  /// - "mensaje a Pedro" → "Pedro"
  /// - "enviar mensaje a María" → "María"
  /// - "abrir chat de la abuela" → "la abuela"
  /// - "llamar a mamá por whatsapp" → "mamá"
  /// - "abrir chat Ángela Cordero" → "ángela cordero" (sin preposición)
  ///
  /// Sin internet este parser es lo único que entiende las frases (la IA de
  /// respaldo no está), así que conviene cubrir aquí las formas naturales.
  ///
  /// Returns the extracted contact name or null if not found
  /// Quita puntuación y frases de cortesía del nombre dicho tras "a ..."
  static String? _cleanContactName(String? raw) {
    if (raw == null) return null;
    var name = raw
        .replaceAll(RegExp(r'[.,;:!?¿¡"“”«»]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    for (final trailing in const [' por whatsapp', ' en whatsapp', ' por favor', ' ahora']) {
      if (name.endsWith(trailing)) name = name.substring(0, name.length - trailing.length).trim();
    }
    return name.isEmpty ? null : name;
  }

  static String? _extractContactName(String text) {
    // El reconocimiento a veces pone comillas ("el "chat" de Gilberd") y frases de
    // WhatsApp en medio ("llama a través de WhatsApp a Laura"): se quitan antes.
    text = text
        .replaceAll(RegExp(r'["“”«»]'), '')
        .replaceAll(
          RegExp(r'\b(?:a\s+trav[eé]s\s+de|utilizando|usando|mediante|por|en|con|desde|de)\s+whats?app\b'),
          ' ',
        )
        .replaceAll(RegExp(r'\s+'), ' ');
    // List of patterns that precede a contact name
    // Order matters: longer/more specific patterns first
    final patterns = [
      // --- "ubícame a María" es lo mismo que "mándale un mensaje a María" (lo dice así
      // el usuario); y otras formas naturales de pedir un chat ---
      'ubícame el chat de ',
      'ubicame el chat de ',
      'ubícame el chat con ',
      'ubicame el chat con ',
      'ubica el chat de ',
      'ubicar el chat de ',
      'ubícame la conversación de ',
      'ubícame la conversación con ',
      'ubícame a ',
      'ubicame a ',
      'ubícame al ',
      'ubica a ',
      'ubicar a ',
      'ubícalo a ',
      'ubícala a ',
      'ábreme el chat de ',
      'abreme el chat de ',
      'ábreme el chat con ',
      'abreme el chat con ',
      'abre mi chat de ',
      'abre mi chat con ',
      'abre mi chat ',
      'ábreme la conversación de ',
      'ábreme la conversación con ',
      'abre la conversación de ',
      'abre la conversación con ',
      'abrir la conversación de ',
      'abrir la conversación con ',
      'la conversación de ',
      'la conversación con ',
      'conversación de ',
      'conversación con ',
      'abre el whatsapp de ',
      'abrir el whatsapp de ',
      'abre whatsapp de ',
      'el whatsapp de ',
      'ponme el chat de ',
      'pon el chat de ',
      'ponme el chat con ',
      'checa el chat de ',
      'checa el chat con ',
      'revisa el chat de ',
      've al chat de ',
      'ir al chat de ',
      'muéstrame el chat de ',
      'muestrame el chat de ',
      'muestra el chat de ',
      'enviar un whatsapp a ',
      'enviarle un whatsapp a ',
      'mandarle un whatsapp a ',
      'mándale un whatsapp a ',
      'mandale un whatsapp a ',
      'mandarle un mensaje a ',
      'enviarle un mensaje a ',
      'háblale a ',
      'hablale a ',
      'hablarle a ',
      'llámame a ',
      'llamame a ',
      'llámale a ',
      'llamale a ',
      'llame a ',
      'ábreme a ',
      'abreme a ',
      'abre a ',
      'abrir a ',
      'pon a ',
      'ponme a ',
      'contacta con ',
      'contacta a ',
      'contactar con ',
      'busca a ',
      'búscame a ',
      'buscame a ',
      'buscar a ',
      'localiza a ',
      'localizar a ',
      'enviar un mensaje a ',
      'enviar mensaje a ',
      'enviale un mensaje a ',
      'envíale un mensaje a ',
      'mandar un mensaje a ',
      'manda un mensaje a ',
      'mándale un mensaje a ',
      'mandale un mensaje a ',
      'abrir el chat de ',
      'abrir el chat con ',
      'abre el chat de ',
      'abre el chat con ',
      'abrir chat de ',
      'abrir chat con ',
      'abre chat de ',
      'abre chat con ',
      'el chat de ',
      'el chat con ',
      'chat de ',
      'chat con ',
      'hablar con ',
      'habla con ',
      'mensaje a ',
      'mensaje para ',
      'llamar a ',
      'llama a ',
      'contactar a ',
      'escribir a ',
      'escribe a ',
      'escribirle a ',
      'escríbele a ',
      'escribele a ',
      // Sin preposición ("abrir chat Ángela Cordero"): van al final para que
      // "chat de María" siga quitando el "de"
      'abrir el chat ',
      'abre el chat ',
      'abrir chat ',
      'abre chat ',
      'el chat ',
      'chat ',
      'ubícame ',
      'ubicame ',
      'ubica ',
      'ubicar ',
    ];

    for (final pattern in patterns) {
      if (text.contains(pattern)) {
        final startIndex = text.indexOf(pattern) + pattern.length;
        // Solo la primera frase tras la orden: "abre el chat de Alberto. Solo Alberto, el primero"
        var rest = text.substring(startIndex);
        final firstSentence = rest.split(RegExp(r'[.!?]')).first;
        if (firstSentence.trim().isNotEmpty) rest = firstSentence;
        var contactName = rest
            .replaceAll(RegExp(r'[.,;:!?¿¡"“”«»]+'), ' ')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();

        // Remove trailing common words that aren't part of the name
        const trailingWords = [
          ' por whatsapp',
          ' en whatsapp',
          ' con whatsapp',
          ' por favor',
          ' ahora',
          ' ya',
          ' otra vez',
        ];
        var trimmed = true;
        while (trimmed) {
          trimmed = false;
          for (final trailing in trailingWords) {
            if (contactName.endsWith(trailing)) {
              contactName = contactName.substring(0, contactName.length - trailing.length).trim();
              trimmed = true;
            }
          }
        }

        // "el chat de WhatsApp" no nombra a nadie: es abrir WhatsApp
        const notNames = {'whatsapp', 'whats', 'wasap', 'el whatsapp', 'mi whatsapp'};
        if (notNames.contains(contactName)) return null;

        // Lo que sigue a "chat" no siempre es un nombre: "chat que tengo pendiente"
        final nameWords = contactName.split(' ');
        const questionStarts = {'que', 'cuantos', 'cuántos', 'cuantas', 'cuántas', 'sin', 'tengo', 'hay'};
        const notNameWords = {'tengo', 'pendiente', 'pendientes', 'leer', 'leído', 'leídos', 'nuevos', 'nuevas'};
        if (questionStarts.contains(nameWords.first) || nameWords.any(notNameWords.contains)) return null;

        // Only return if we have a meaningful name (at least 2 chars)
        if (contactName.length >= 2) {
          return contactName;
        }
      }
    }

    return null;
  }

  /// Intenta extraer un porcentaje específico del texto
  ///
  /// Patrones soportados:
  /// - "volumen al 50"
  /// - "pon el volumen al 50"
  /// - "volumen 50 por ciento"
  /// - "volumen en 30"
  /// - "pon volumen 70"
  ///
  /// Returns el porcentaje (0-100) si se encuentra, null si no
  static int? _parseVolumePercentage(String text) {
    // Patrones de regex para detectar porcentajes
    final patterns = [
      // "volumen al 50", "volumen en 50"
      RegExp(r'volumen\s+(?:al|en)\s+(\d+)'),

      // "pon el volumen al 50", "pon volumen en 30"
      RegExp(r'pon\s+(?:el\s+)?volumen\s+(?:al|en)\s+(\d+)'),

      // "volumen 50", "volumen 30 por ciento"
      RegExp(r'volumen\s+(\d+)\s*(?:por\s*ciento)?'),

      // "50 por ciento", "30 porciento"
      RegExp(r'(\d+)\s*por\s*ciento'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final value = int.tryParse(match.group(1)!);

        // Validar rango 0-100
        if (value != null && value >= 0 && value <= 100) {
          return value;
        }
      }
    }

    return null;
  }
}
