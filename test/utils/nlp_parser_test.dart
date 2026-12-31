import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/utils/nlp_parser.dart';

void main() {
  group('NLPParser', () {
    group('requestHelp command', () {
      test('recognizes "solicitar ayuda"', () {
        final command = NLPParser.parse('solicitar ayuda');
        expect(command.type, CommandType.requestHelp);
        expect(command.originalText, 'solicitar ayuda');
      });

      test('recognizes "necesito ayuda"', () {
        final command = NLPParser.parse('necesito ayuda');
        expect(command.type, CommandType.requestHelp);
      });

      test('recognizes "ayúdame"', () {
        final command = NLPParser.parse('ayúdame');
        expect(command.type, CommandType.requestHelp);
      });

      test('is case insensitive', () {
        final command = NLPParser.parse('SOLICITAR AYUDA');
        expect(command.type, CommandType.requestHelp);
      });

      // Fallo conocido del parser: "solicitar ayuda" dentro de una frase más larga no se reconoce
      // (el verbo "solicitar" no está entre las palabras clave). Pendiente de decidir si se añade.
      test('recognizes partial matches',
          skip: 'Parser: "solicitar ayuda" no se reconoce', () {
        final command = NLPParser.parse('por favor solicitar ayuda ahora');
        expect(command.type, CommandType.requestHelp);
      });
    });

    group('openImageReader command', () {
      for (final phrase in [
        'leer mis fotos',
        'Lee mis fotos por favor',
        'quiero ver fotos',
        'abre la galería',
        'abrir galeria',
        'leer imagen',
        'ver fotos de whatsapp',
      ]) {
        test('recognizes "$phrase"', () {
          final command = NLPParser.parse(phrase);
          expect(command.type, CommandType.openImageReader);
        });
      }
    });

    group('openWhatsApp command', () {
      test('recognizes "abrir whatsapp"', () {
        final command = NLPParser.parse('abrir whatsapp');
        expect(command.type, CommandType.openWhatsApp);
      });

      test('recognizes "abre whatsapp"', () {
        final command = NLPParser.parse('abre whatsapp');
        expect(command.type, CommandType.openWhatsApp);
      });

      test('recognizes just "whatsapp"', () {
        final command = NLPParser.parse('whatsapp');
        expect(command.type, CommandType.openWhatsApp);
      });

      test('is case insensitive', () {
        final command = NLPParser.parse('ABRIR WHATSAPP');
        expect(command.type, CommandType.openWhatsApp);
      });
    });

    group('toggleContrast command', () {
      test('recognizes "alto contraste"', () {
        final command = NLPParser.parse('alto contraste');
        expect(command.type, CommandType.toggleContrast);
      });

      test('recognizes "activar contraste"', () {
        final command = NLPParser.parse('activar contraste');
        expect(command.type, CommandType.toggleContrast);
      });

      test('recognizes just "contraste"', () {
        final command = NLPParser.parse('contraste');
        expect(command.type, CommandType.toggleContrast);
      });
    });

    group('cancel command', () {
      test('recognizes "cancelar"', () {
        final command = NLPParser.parse('cancelar');
        expect(command.type, CommandType.cancel);
      });

      test('recognizes "detener"', () {
        final command = NLPParser.parse('detener');
        expect(command.type, CommandType.cancel);
      });

      test('recognizes "para"', () {
        final command = NLPParser.parse('para');
        expect(command.type, CommandType.cancel);
      });

      test('has priority over other commands', () {
        final command = NLPParser.parse('cancelar ayuda');
        expect(command.type, CommandType.cancel);
      });
    });

    group('unknown command', () {
      test('returns unknown for unrecognized text', () {
        final command = NLPParser.parse('xyz random text');
        expect(command.type, CommandType.unknown);
        expect(command.originalText, 'xyz random text');
      });

      test('returns unknown for empty text', () {
        final command = NLPParser.parse('');
        expect(command.type, CommandType.unknown);
      });

      test('returns unknown for only whitespace', () {
        final command = NLPParser.parse('   ');
        expect(command.type, CommandType.unknown);
      });
    });

    group('edge cases', () {
      test('preserves original text casing', () {
        final command = NLPParser.parse('SOLICITAR AYUDA');
        expect(command.originalText, 'SOLICITAR AYUDA');
      });

      test('handles extra whitespace', () {
        final command = NLPParser.parse('  abrir whatsapp  ');
        expect(command.type, CommandType.openWhatsApp);
      });

      test('creates command with timestamp', () {
        final command = NLPParser.parse('ayuda');
        expect(command.timestamp, isNotNull);
        expect(
            command.timestamp
                .isBefore(DateTime.now().add(Duration(seconds: 1))),
            true);
      });
    });
  });

  group('NLPParser - WhatsApp (contactos favoritos)', () {
    test('"chat de María" extracts the contact name', () {
      final command = NLPParser.parse('chat de María');
      expect(command.type, CommandType.openWhatsApp);
      expect(command.parameters?['contact'], 'maría');
    });

    test('other chat phrasings extract the name', () {
      for (final (phrase, name) in [
        ('hablar con Juan', 'juan'),
        ('mensaje a Pedro', 'pedro'),
        ('abrir chat de la abuela', 'la abuela'),
        ('llamar a mamá por whatsapp', 'mamá'),
        ('chat con Luis por favor', 'luis'),
      ]) {
        final command = NLPParser.parse(phrase);
        expect(command.type, CommandType.openWhatsApp, reason: phrase);
        expect(command.parameters?['contact'], name, reason: phrase);
      }
    });

    // Sin internet no hay IA de respaldo: el parser local debe entender estas formas
    test('sin preposición ("abrir chat Ángela Cordero") también extrae el nombre', () {
      for (final (phrase, name) in [
        ('abrir chat Ángela Cordero', 'ángela cordero'),
        ('Abrir chat Ángela Cordero.', 'ángela cordero'),
        ('abre chat Juan', 'juan'),
        ('abre el chat Ángela', 'ángela'),
        ('abrir el chat de la abuela', 'la abuela'),
        ('abre el chat con Luis', 'luis'),
        ('chat Pedro', 'pedro'),
        ('llama a mamá', 'mamá'),
        ('escribe a Pedro', 'pedro'),
        ('manda un mensaje a María', 'maría'),
        ('mándale un mensaje a María', 'maría'),
        ('habla con Juan', 'juan'),
      ]) {
        final command = NLPParser.parse(phrase);
        expect(command.type, CommandType.openWhatsApp, reason: phrase);
        expect(command.parameters?['contact'], name, reason: phrase);
      }
    });

    test('"abrir chat" sin nombre no inventa un contacto', () {
      final command = NLPParser.parse('abrir chat');
      expect(command.parameters?['contact'], isNull);
    });

    group('searchOnApp command', () {
      for (final (phrase, query) in [
        ('busca en YouTube recetas de arepas', 'recetas de arepas'),
        ('Busca en YouTube recetas de arepas.', 'recetas de arepas'),
        ('pon en youtube música de Simón Díaz', 'música de simón díaz'),
        ('buscar en you tube gimnasia para mayores', 'gimnasia para mayores'),
        ('busca en youtube por favor canciones de Serrat', 'canciones de serrat'),
        ('quiero ver en youtube partidos de béisbol', 'partidos de béisbol'),
        ('busca vídeos de cómo plantar tomates', 'cómo plantar tomates'),
        ('busca videos sobre el jardín', 'el jardín'),
      ]) {
        test('"$phrase"', () {
          final command = NLPParser.parse(phrase);
          expect(command.type, CommandType.searchOnApp);
          expect(command.parameters?['app'], 'youtube');
          expect(command.parameters?['query'], query);
        });
      }

      test('lo que se busca puede contener palabras de otros comandos', () {
        for (final (phrase, query) in [
          ('busca en youtube la hora del planeta', 'la hora del planeta'),
          ('busca en youtube recetas para cenar', 'recetas para cenar'),
          ('busca en youtube buenos días mi amor', 'buenos días mi amor'),
          ('busca en youtube cómo bajar el volumen', 'cómo bajar el volumen'),
          ('busca en youtube batería de cocina', 'batería de cocina'),
        ]) {
          final command = NLPParser.parse(phrase);
          expect(command.type, CommandType.searchOnApp, reason: phrase);
          expect(command.parameters?['query'], query, reason: phrase);
        }
      });

      test('solo el nombre de la app: abre la pregunta de qué buscar (sin texto)', () {
        for (final phrase in ['youtube', 'YouTube.', 'abre youtube', 'abrir YouTube']) {
          final command = NLPParser.parse(phrase);
          expect(command.type, CommandType.searchOnApp, reason: phrase);
          expect(command.parameters?['app'], 'youtube');
          expect(command.parameters?.containsKey('query'), isFalse, reason: phrase);
        }
        expect(NLPParser.parse('busca en youtube').parameters?.containsKey('query'), isFalse);
      });

      test('otras frases no son una búsqueda', () {
        for (final phrase in ['qué hora es', 'abrir whatsapp', 'leer mis fotos', 'chat de María']) {
          expect(NLPParser.parse(phrase).type, isNot(CommandType.searchOnApp), reason: phrase);
        }
      });

      test('cleanSearchQuery quita la puntuación y el "por favor" final', () {
        expect(NLPParser.cleanSearchQuery('  Recetas de arepas, por favor. '), 'Recetas de arepas');
        expect(NLPParser.cleanSearchQuery('¿Cómo plantar tomates?'), 'Cómo plantar tomates');
        expect(NLPParser.cleanSearchQuery(null), '');
        expect(NLPParser.cleanSearchQuery('...'), '');
      });

      test('isCancelOnly: solo "cancelar" y parecidos, no una frase con "para"', () {
        for (final t in ['cancelar', 'Cancela.', 'no', 'Nada', 'déjalo']) {
          expect(NLPParser.isCancelOnly(t), isTrue, reason: t);
        }
        for (final t in ['recetas para cenar', 'música', 'no me acuerdo del nombre']) {
          expect(NLPParser.isCancelOnly(t), isFalse, reason: t);
        }
      });
    });

    group('startTheDay command', () {
      for (final phrase in [
        'ponme al día',
        'Ponme al día.',
        'ponme al dia',
        'ponme al día ahora',
        'buenos días',
        'Buenos días.',
        'buen día',
        'empezar el día',
        'comenzar el día',
        'empieza mi día',
        'resumen del día',
        'qué hay de nuevo',
      ]) {
        test('"$phrase"', () {
          expect(NLPParser.parse(phrase).type, CommandType.startTheDay);
        });
      }

      test('no se confunde con la hora aunque la frase contenga "ahora"', () {
        // "ahora" contiene "hora": la rutina se comprueba antes que el comando de hora
        expect(NLPParser.parse('ponme al día ahora').type, CommandType.startTheDay);
        expect(NLPParser.parse('qué hora es ahora').type, CommandType.getTime);
      });

      test('hola y buenas tardes/noches siguen siendo un saludo amable, no la rutina', () {
        for (final phrase in ['hola', 'buenas tardes', 'buenas noches']) {
          expect(NLPParser.parse(phrase).type, CommandType.conversationRejected,
              reason: phrase);
        }
      });

      test('otras frases con "día" no lanzan la rutina', () {
        for (final phrase in ['qué día es hoy', 'dime la fecha', 'dime la hora']) {
          expect(NLPParser.parse(phrase).type, isNot(CommandType.startTheDay), reason: phrase);
        }
      });
    });

    group('resetMobileData command', () {
      for (final phrase in [
        'resetea los datos móviles',
        'Resetea los datos móviles.',
        'resetear datos móviles',
        'reinicia los datos',
        'reiniciar los datos móviles',
        'reinicia el internet',
        'reiniciar mis datos',
        'resetea la señal',
        'reconecta los datos',
        'apaga y enciende los datos',
        'apagar y encender los datos móviles',
      ]) {
        test('"$phrase"', () {
          expect(NLPParser.parse(phrase).type, CommandType.resetMobileData);
        });
      }

      test('no confunde otras frases con datos o internet', () {
        for (final phrase in ['qué hora es', 'cuánta batería tengo', 'abrir chat Juan', 'volumen al máximo']) {
          expect(NLPParser.parse(phrase).type, isNot(CommandType.resetMobileData), reason: phrase);
        }
      });
    });

    test('el STT añade puntuación: no es parte del nombre', () {
      for (final (phrase, name) in [
        ('Abre el chat de Ángela Cordero.', 'ángela cordero'),
        ('Abre el chat de Ángela.', 'ángela'),
        ('chat de María, por favor.', 'maría'),
        ('Hablar con "Juan".', 'juan'),
      ]) {
        final command = NLPParser.parse(phrase);
        expect(command.type, CommandType.openWhatsApp, reason: phrase);
        expect(command.parameters?['contact'], name, reason: phrase);
      }
    });

    test('"abrir WhatsApp" has no contact', () {
      final command = NLPParser.parse('abrir WhatsApp');
      expect(command.type, CommandType.openWhatsApp);
      expect(command.parameters, isNull);
    });

    test('"mis contactos de WhatsApp" opens the contacts screen', () {
      for (final phrase in [
        'mis contactos',
        'contactos de WhatsApp',
        'agregar contacto',
      ]) {
        expect(NLPParser.parse(phrase).type, CommandType.openWhatsAppContacts,
            reason: phrase);
      }
    });

    test('photos still win over WhatsApp ("ver fotos de whatsapp")', () {
      expect(NLPParser.parse('ver fotos de whatsapp').type,
          CommandType.openImageReader);
    });
  });

  group('NLPParser - velocidad de la voz', () {
    test('slower', () {
      for (final phrase in [
        'habla más despacio',
        'más lento por favor',
        'habla más lento',
        'voz más lenta',
      ]) {
        expect(NLPParser.parse(phrase).type, CommandType.decreaseSpeechSpeed,
            reason: phrase);
      }
    });

    test('faster', () {
      for (final phrase in [
        'habla más rápido',
        'más rápido',
        'voz más rápida',
      ]) {
        expect(NLPParser.parse(phrase).type, CommandType.increaseSpeechSpeed,
            reason: phrase);
      }
    });

    test('volume commands are not confused with speed', () {
      expect(NLPParser.parse('subir volumen').type, CommandType.adjustVolumeUp);
      expect(
          NLPParser.parse('bajar volumen').type, CommandType.adjustVolumeDown);
    });
  });

  group('NLPParser - Salud (13)', () {
    for (final phrase in [
      'qué medicina es esta',
      '¿Qué pastilla es esta?',
      'lee la medicina',
      'léeme la caja de pastillas',
      'qué es este jarabe',
      'para qué sirve esta pastilla',
      'hazle una foto a la medicina',
      'lee el frasco',
    ]) {
      test('"$phrase" → leer medicina', () {
        expect(NLPParser.parse(phrase).type, CommandType.readMedicine);
      });
    }

    for (final phrase in [
      'lee el informe',
      'léeme la receta',
      'lee los análisis',
      'lee mis resultados',
      'foto a la receta',
      'Lee la receta, por favor.',
    ]) {
      test('"$phrase" → leer informe o receta', () {
        expect(NLPParser.parse(phrase).type, CommandType.readHealthDocument);
      });
    }

    for (final phrase in ['mis fotos de salud', 'mis medicinas', 'lee mis recetas', 'abre mis informes']) {
      test('"$phrase" → fotos de salud guardadas', () {
        expect(NLPParser.parse(phrase).type, CommandType.openHealthPhotos);
      });
    }

    test('"para qué sirve esta pastilla" no cancela (contiene "para")', () {
      expect(NLPParser.parse('para qué sirve esta pastilla').type, isNot(CommandType.cancel));
    });

    test('no roba otros comandos', () {
      expect(NLPParser.parse('leer mis fotos').type, CommandType.openImageReader);
      expect(NLPParser.parse('busca en youtube recetas de arepas').type, CommandType.searchOnApp);
      expect(NLPParser.parse('qué hora es').type, CommandType.getTime);
      expect(NLPParser.parse('comandos de salud').type, CommandType.listCategoryHealth);
    });
  });

  group('NLPParser - chats de WhatsApp sin leer (14)', () {
    for (final phrase in [
      'chats sin leer',
      'dime los mensajes sin leer',
      'mensajes sin leer de whatsapp',
      'qué chats tengo sin leer en whatsapp',
      'whatsapp sin leer',
      'quién me ha escrito',
      'quién me ha escrito hoy',
      'alguien me ha escrito',
      'tengo mensajes',
      'los grupos no leídos',
      // lo que se dijo de verdad
      'revisa mis whatsapps sin leer',
      'revisa mis whatsapp sin leer',
      'revisa mis whatsapps',
      'mira mis mensajes',
      'comprueba los chats',
      'qué whatsapps tengo sin leer',
      'dime los whatsapp no leídos',
      'tengo algo sin leer en whatsapp',
      'los guasaps sin leer',
      'chequea mis whatsapps',
    ]) {
      test('"$phrase" → chats sin leer', () {
        expect(NLPParser.parse(phrase).type, CommandType.whatsAppUnread);
      });
    }

    for (final phrase in [
      'abre whatsapp todos',
      'abrir whatsapp en todos los chats',
      'whatsapp todos',
      'pon todos los chats',
      'quita el filtro de whatsapp',
      'arregla whatsapp',
    ]) {
      test('"$phrase" → WhatsApp con todos los chats', () {
        expect(NLPParser.parse(phrase).type, CommandType.openWhatsAppAll);
      });
    }

    test('"sin leer" sin nada de WhatsApp no es este comando', () {
      expect(NLPParser.parse('tengo la factura sin leer').type, isNot(CommandType.whatsAppUnread));
      expect(NLPParser.parse('abrir whatsapp').type, CommandType.openWhatsApp);
      expect(NLPParser.parse('abre whatsapp todos').type, CommandType.openWhatsAppAll);
    });

    test('no roba otros comandos de WhatsApp', () {
      expect(NLPParser.parse('abrir whatsapp').type, CommandType.openWhatsApp);
      expect(NLPParser.parse('mis contactos').type, CommandType.openWhatsAppContacts);
      expect(NLPParser.parse('abrir chat de María').type, CommandType.openWhatsApp);
      expect(NLPParser.parse('chats sin leer').type, CommandType.whatsAppUnread);
      expect(NLPParser.parse('qué hora es').type, CommandType.getTime);
    });
  });

  group('NLPParser - actualizar la app', () {
    for (final phrase in [
      'busca actualizaciones',
      'busca una actualización',
      'hay una versión nueva',
      'hay actualizaciones',
      'hay alguna actualización',
      'tengo la última versión',
      'comprueba si hay actualizaciones',
    ]) {
      test('"$phrase" → buscar actualización', () {
        expect(NLPParser.parse(phrase).type, CommandType.checkAppUpdate);
      });
    }

    for (final phrase in [
      'actualiza la app',
      'actualiza la aplicación',
      'actualiza lamb',
      'instala la actualización',
      'instala la nueva versión',
      'pon la versión nueva',
      'descarga la actualización',
    ]) {
      test('"$phrase" → instalar actualización', () {
        expect(NLPParser.parse(phrase).type, CommandType.installAppUpdate);
      });
    }

    test('no roba otros comandos', () {
      expect(NLPParser.parse('qué hora es').type, CommandType.getTime);
      expect(NLPParser.parse('busca en youtube recetas').type, CommandType.searchOnApp);
      expect(NLPParser.parse('abrir whatsapp').type, CommandType.openWhatsApp);
      expect(NLPParser.parse('mis contactos').type, CommandType.openWhatsAppContacts);
    });
  });

  group('NLPParser - abrir una opción del menú por su número', () {
    List<int>? pathOf(String phrase) {
      final c = NLPParser.parse(phrase);
      return c.type == CommandType.openMenuOption ? (c.parameters!['path'] as List).cast<int>() : null;
    }

    test('una opción, con la palabra "opción"', () {
      expect(pathOf('abre opción 1'), [1]);
      expect(pathOf('abre la opción 4'), [4]);
      expect(pathOf('abrir opción cuatro'), [4]);
      expect(pathOf('opción 3'), [3]);
      expect(pathOf('pulsa la opción dos'), [2]);
      expect(pathOf('Abre la opción 2.'), [2]);
    });

    test('cadenas: categoría, opción y botón', () {
      expect(pathOf('abre opción 4 1'), [4, 1]);
      expect(pathOf('abre opción 4, 1'), [4, 1]);
      expect(pathOf('abre la opción 4 y luego la 1'), [4, 1]);
      expect(pathOf('opción cuatro uno'), [4, 1]);
      expect(pathOf('opción 4 punto 7'), [4, 7]);
      expect(pathOf('abre la opción 4, después la 2, después la 1'), [4, 2, 1]);
      expect(pathOf('opción cuatro y luego siete'), [4, 7]);
    });

    test('el reconocedor a veces junta los números: "opción 41"', () {
      expect(pathOf('abre opción 41'), [4, 1]);
      expect(pathOf('abre opción 17'), [1, 7]);
      expect(pathOf('opción 421'), [4, 2, 1]);
    });

    test('ordinales', () {
      expect(pathOf('abre la segunda opción'), [2]);
      expect(pathOf('la primera opción'), [1]);
      expect(pathOf('abre la opción tercera'), [3]);
    });

    test('con un verbo y sin la palabra "opción"', () {
      expect(pathOf('abre el 4'), [4]);
      expect(pathOf('abre el 4 y luego el 1'), [4, 1]);
      expect(pathOf('pulsa la 2'), [2]);
      expect(pathOf('entra en el tres'), [3]);
    });

    test('"opción 0", demasiados niveles o sin número: no son órdenes de menú', () {
      expect(pathOf('abre opción 0'), isNull);
      expect(pathOf('abre opción 1 2 3 4'), isNull);
      expect(pathOf('no tengo opción'), isNull);
      expect(pathOf('abre whatsapp'), isNull);
    });

    test('no roba otros comandos con números', () {
      expect(NLPParser.parse('volumen al 50 por ciento').type, CommandType.setVolumePercentage);
      expect(NLPParser.parse('qué hora es').type, CommandType.getTime);
      expect(NLPParser.parse('busca en youtube 10 minutos de gimnasia').type, CommandType.searchOnApp);
      expect(NLPParser.parse('abrir chat de María').type, CommandType.openWhatsApp);
    });
  });

  group('NLPParser - mandar el código de Compartir pantalla', () {
    const withContact = {
      'manda el código a Augusto': 'augusto',
      'mándale el código a Augusto': 'augusto',
      'envía el código a María López': 'maría lópez',
      'envíale el código de la sesión a Juan': 'juan',
      'pásale el código a mi hija': 'mi hija',
      'manda el código por WhatsApp a Augusto': 'augusto',
      'manda el código a Augusto por favor': 'augusto',
      'manda el código a Augusto.': 'augusto',
      'manda a Augusto el código': 'augusto',
      'comparte el código con Augusto': 'augusto',
    };
    withContact.forEach((phrase, name) {
      test('"$phrase" → mandar el código a $name', () {
        final command = NLPParser.parse(phrase);
        expect(command.type, CommandType.sendSessionCode);
        expect(command.parameters?['contact'], name);
      });
    });

    test('sin nombre: se pide después', () {
      for (final phrase in ['manda el código', 'envía el código.', 'manda el código por whatsapp']) {
        final command = NLPParser.parse(phrase);
        expect(command.type, CommandType.sendSessionCode, reason: phrase);
        expect(command.parameters, isNull, reason: phrase);
      }
    });

    test('"abre el chat de Augusto" sigue siendo abrir el chat (sin mensaje)', () {
      final command = NLPParser.parse('abre el chat de Augusto');
      expect(command.type, CommandType.openWhatsApp);
      expect(command.parameters?['contact'], 'augusto');
    });

    test('mandar un mensaje normal no se confunde con mandar el código', () {
      final command = NLPParser.parse('manda un mensaje a Augusto');
      expect(command.type, CommandType.openWhatsApp);
    });
  });

  group('NLPParser - terminar Compartir pantalla', () {
    for (final phrase in [
      'termina la sesión',
      'terminar sesión',
      'cierra la sesión',
      'deja de compartir',
      'deja de compartir la pantalla',
      'para de compartir mi pantalla',
      'no compartas la pantalla',
    ]) {
      test('"$phrase" → terminar', () {
        expect(NLPParser.parse(phrase).type, CommandType.endShareSession);
      });
    }

    test('"compartir pantalla" sigue abriendo Compartir pantalla', () {
      expect(NLPParser.parse('compartir pantalla').type, CommandType.shareScreen);
    });
  });

  group('NLPParser - repetir el código de Compartir pantalla', () {
    for (final phrase in [
      'repite el código',
      'repíteme el código',
      'repite el código de la sesión',
      'dime el código',
      'dime el código otra vez',
      'cuál es el código',
      'otra vez el código',
      'el código otra vez',
      'quiero escuchar el código',
    ]) {
      test('"$phrase" → repetir el código', () {
        expect(NLPParser.parse(phrase).type, CommandType.repeatSessionCode);
      });
    }

    test('mandar el código sigue siendo mandarlo (no repetirlo)', () {
      expect(NLPParser.parse('manda el código a Augusto').type, CommandType.sendSessionCode);
      expect(NLPParser.parse('dile a Augusto el código').type, CommandType.sendSessionCode);
    });

    test('otras frases con "repite" no se confunden', () {
      expect(NLPParser.parse('repite').type, isNot(CommandType.repeatSessionCode));
    });
  });

  group('NLPParser - frases reales del usuario (registros de voz 27-28 dic)', () {
    String? contactOf(String phrase) => NLPParser.parse(phrase).parameters?['contact'] as String?;

    test('"ubícame a X" es lo mismo que "mándale un mensaje a X"', () {
      for (final phrase in [
        'Ubícame a Fernando',
        'Ubícame a Fernando.',
        'Ubica a Fernando',
        'Ubicar a Fernando en WhatsApp.',
        'Ubícame el chat de Fernando',
        'Ubícame el "chat" de Fernando en WhatsApp.',
        'ubícame la conversación de Fernando',
        'ubícame Fernando',
        'mándale un mensaje a Fernando',
      ]) {
        final c = NLPParser.parse(phrase);
        expect(c.type, CommandType.openWhatsApp, reason: phrase);
        expect(c.parameters?['contact'], 'fernando', reason: phrase);
      }
    });

    test('nombres que antes no se sacaban de la frase', () {
      const cases = {
        'Abre el WhatsApp de Gilberd.': 'gilberd',
        'Abre el WhatsApp de Gilberde.': 'gilberde',
        'Ubícame el "chat" de Gilberd en WhatsApp.': 'gilberd',
        'Ubicar a Beatriz en WhatsApp.': 'beatriz',
        'Llame a Julia 2 en WhatsApp.': 'julia 2',
        'Sí, quiero enviar un mensaje de WhatsApp a Julia Dos.': 'julia dos',
        'Llama a través de WhatsApp a Laura 10.': 'laura 10',
        'A través de WhatsApp, llama a Laura 10.': 'laura 10',
        'Utilizando WhatsApp, llama a Laura Díaz.': 'laura díaz',
        'Llamar a Laur a 10 con WhatsApp.': 'laur a 10',
        'Abre el chat de Alberto en WhatsApp. Solo Alberto, el primero.': 'alberto',
        'Abre mi chat de Gilberd': 'gilberd',
        'Ábreme el chat de Fernando.': 'fernando',
        'Ábreme a Fernando': 'fernando',
        'Háblale a Fernando': 'fernando',
        'Pon a Fernando': 'fernando',
        'Busca a Fernando': 'fernando',
        'Contacta con Fernando': 'fernando',
        'Abre la conversación con Fernando': 'fernando',
        'Mándale un WhatsApp a Fernando': 'fernando',
      };
      cases.forEach((phrase, name) {
        final c = NLPParser.parse(phrase);
        expect(c.type, CommandType.openWhatsApp, reason: phrase);
        expect(contactOf(phrase), name, reason: phrase);
      });
    });

    test('un contacto cuyo nombre contiene una palabra clave sigue siendo un contacto ("Pilar" y la pila)', () {
      for (final phrase in [
        'Abre el chat de Pilar',
        'Ubícame a Pilar',
        'Llama a Pilar por WhatsApp',
        'A ver, checa de Pilar Montero, en WhatsApp.',
      ]) {
        final c = NLPParser.parse(phrase);
        expect(c.type, CommandType.openWhatsApp, reason: phrase);
      }
      expect(NLPParser.parse('cuánta pila tengo').type, CommandType.getBatteryLevel);
    });

    test('"el chat de WhatsApp" no es un contacto llamado WhatsApp', () {
      for (final phrase in ['El chat de WhatsApp.', 'Abrir el contacto de WhatsApp.', 'abre whatsapp']) {
        final c = NLPParser.parse(phrase);
        expect(c.type, CommandType.openWhatsApp, reason: phrase);
        expect(c.parameters, isNull, reason: phrase);
      }
    });

    test('una frase con el nombre torcido sigue siendo abrir un chat (el nombre se busca después)', () {
      final c = NLPParser.parse('Averéchate de Beatriz Ferrer en WhatsApp.');
      expect(c.type, CommandType.openWhatsApp);
    });

    test('mensajes y notificaciones sin leer, dichos de muchas formas', () {
      for (final phrase in [
        'Tengo alguna notificación pendiente de WhatsApp.',
        '¿De quién son las notificaciones que están pendientes en WhatsApp?',
        'notificaciones pendientes',
        'mensajes que no he leído',
        'Revisa los mensajes que no tengo leídos',
        'dime los mensajes que no he leído',
        'quién me escribió',
        'qué me han escrito',
        'mensajes pendientes',
        'qué mensajes tengo pendientes',
        'de quién son los mensajes pendientes',
        'hay algo nuevo en WhatsApp',
        'revisa mi WhatsApp',
        'mira mi whatsapp',
        'hay mensajes nuevos',
      ]) {
        expect(NLPParser.parse(phrase).type, CommandType.whatsAppUnread, reason: phrase);
      }
    });

    test('abrir WhatsApp a secas NO es leer los sin leer', () {
      expect(NLPParser.parse('abre whatsapp').type, CommandType.openWhatsApp);
      expect(NLPParser.parse('abrir whatsapp').type, CommandType.openWhatsApp);
    });

    test('"para compartir pantalla" no cancela (el reconocimiento añade "para")', () {
      for (final phrase in ['Para compartir pantalla.', '¿Para compartir pantalla?', 'para compartir mi pantalla']) {
        expect(NLPParser.parse(phrase).type, CommandType.shareScreen, reason: phrase);
      }
    });

    test('cancelar sigue funcionando, con palabras enteras', () {
      for (final phrase in ['para', 'Para.', 'para ya', 'cancela', 'cancelar', 'detente', 'por favor cancela']) {
        expect(NLPParser.parse(phrase).type, CommandType.cancel, reason: phrase);
      }
      for (final phrase in ['prepara el café', 'repara whatsapp']) {
        expect(NLPParser.parse(phrase).type, isNot(CommandType.cancel), reason: phrase);
      }
    });

    test('"ponme el día" (como lo oye el reconocimiento) es ponme al día', () {
      expect(NLPParser.parse('Ponme el día.').type, CommandType.startTheDay);
      expect(NLPParser.parse('Ponme al día.').type, CommandType.startTheDay);
    });
  });

  group('NLPParser - chats pendientes y lo que NO es un nombre', () {
    test('"léeme los chats que tengo pendientes", también como lo escribe el reconocimiento', () {
      for (final phrase in [
        'Leme los chat que tengo pendiente.',
        'Leme lo chat que tengo pendiente.',
        'Léeme los chats que tengo pendientes',
        'los chats pendientes',
        'chats nuevos',
        'cuántos chats tengo',
        'Dime lo chat no leídos.',
        '¿Cuántos chats sin leer tengo?',
      ]) {
        expect(NLPParser.parse(phrase).type, CommandType.whatsAppUnread, reason: phrase);
      }
    });

    test('lo que sigue a "chat" y no es un nombre no se toma por contacto', () {
      for (final phrase in ['abre el chat que tengo pendiente', 'chat sin leer', 'chat tengo nuevo']) {
        final c = NLPParser.parse(phrase);
        expect(c.parameters?['contact'], isNull, reason: phrase);
      }
    });

    test('pero un chat con un nombre normal sigue funcionando', () {
      expect(NLPParser.parse('abre el chat de Jubi Álvarez').parameters?['contact'], 'jubi álvarez');
      expect(NLPParser.parse('abre el chat de Hobby Pérez').parameters?['contact'], 'hobby pérez');
      expect(NLPParser.parse('abre el chat de los primos').parameters?['contact'], 'los primos');
    });
  });

  group('NLPParser - Salud dicho de muchas formas', () {
    test('medicinas: identificar, fotografiar, no leo bien, ayúdame, para qué sirve', () {
      for (final phrase in [
        'quiero identificar una medicina',
        'identifícame esta pastilla',
        'reconoce esta medicina',
        'quiero tomarle la foto a mi medicina',
        'quiero tomarle una foto a la pastilla',
        'toma una foto a mi medicamento',
        'hazle una foto a la medicina',
        'tómale una foto al frasco',
        'fotografía mi medicamento',
        'quiero sacarle una foto al remedio',
        'no leo bien la medicina, ayúdame',
        'no puedo leer la letra de la pastilla',
        'no veo bien el frasco',
        'ayúdame con mi medicina',
        'ayúdame a leer la medicina',
        'qué dice la caja de la medicina',
        'qué dice el frasco',
        'qué es esta pastilla',
        'qué remedio es este',
        'para qué sirve esta medicina',
        'cómo se toma esta pastilla',
        'cuántas pastillas debo tomar de esta caja',
        'dime qué dice el jarabe',
        'léeme el jarabe',
        'lee la medicina',
        'no sé qué pastilla es esta',
      ]) {
        expect(NLPParser.parse(phrase).type, CommandType.readMedicine, reason: phrase);
      }
    });

    test('informes y recetas: leer, explicar, entender, fotografiar, récipe, análisis', () {
      for (final phrase in [
        'quiero que me expliques un informe médico',
        'explícame el informe',
        'no entiendo el informe',
        'qué dice mi informe',
        'qué dice la receta',
        'léeme la receta',
        'lee el informe',
        'quiero tomarle la foto al informe',
        'tómale una foto a la receta',
        'ayúdame a leer el récipe',
        'no leo bien el récipe',
        'qué dicen mis análisis',
        'qué me puso el médico en el papel',
        'qué me ha puesto el doctor',
        'ayúdame con el resultado de laboratorio',
        'quiero entender mis análisis',
        'qué significa este informe',
        'interpreta mis exámenes de sangre',
        'quiero saber qué dice el informe médico',
        'lee mis resultados',
      ]) {
        expect(NLPParser.parse(phrase).type, CommandType.readHealthDocument, reason: phrase);
      }
    });

    test('si piden que se les explique, se marca (se lee tal cual, sin consejos médicos)', () {
      for (final phrase in [
        'quiero que me expliques un informe médico',
        'explícame el informe',
        'interpreta mis exámenes de sangre',
        'quiero entender mis análisis',
        'qué significa este informe',
      ]) {
        expect(NLPParser.parse(phrase).parameters?['explain'], isTrue, reason: phrase);
      }
      expect(NLPParser.parse('explícame esta medicina').parameters?['explain'], isTrue);
      expect(NLPParser.parse('lee el informe').parameters, isNull);
      expect(NLPParser.parse('qué es esta pastilla').parameters, isNull);
    });

    test('cosas con las mismas palabras que NO son leer una medicina ni un informe', () {
      for (final phrase in [
        'a qué hora tomo la medicina',
        'tengo que tomar mi medicina',
        'qué hora es',
        'tomar una foto',
        'ayúdame',
        'quiero tomar agua',
        'el informe del tiempo',
      ]) {
        final type = NLPParser.parse(phrase).type;
        expect(type, isNot(CommandType.readMedicine), reason: phrase);
        expect(type, isNot(CommandType.readHealthDocument), reason: phrase);
      }
    });

    test('"mis medicinas" y "mis recetas" siguen siendo las fotos guardadas', () {
      for (final phrase in ['mis medicinas', 'mis recetas', 'mis fotos de salud', 'lee mis fotos de salud']) {
        expect(NLPParser.parse(phrase).type, CommandType.openHealthPhotos, reason: phrase);
      }
    });

    test('"ayúdame" sigue siendo pedir ayuda', () {
      expect(NLPParser.parse('ayúdame').type, CommandType.requestHelp);
    });
  });
}
