import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/utils/name_matcher.dart';

/// Nombres reales de las pruebas (registros de voz del 27-28 dic 2026) y cómo los
/// escribió el reconocimiento de voz.
void main() {
  const contacts = [
    'Gilbert',
    'Carla',
    'Carlos',
    'Laura 10',
    'Laura Ruiz',
    'Julia 2',
    'Beatriz Ferrer',
    'Beatriz Ahumada',
    'Pilar Montero',
    'Alberto Ruiz',
    'Alberto Soto',
    'Fernando',
    'Norma',
    'Juan Carlos',
  ];

  List<NameMatch<String>> rank(String q) => NameMatcher.rank(q, contacts, (s) => s);
  List<NameMatch<String>> inSentence(String s) => NameMatcher.findInSentence(s, contacts, (s) => s);
  String? only(List<NameMatch<String>> m) => m.length == 1 ? m.first.item : null;

  group('palabras que suenan igual', () {
    test('d y t finales, letras dobles', () {
      for (final w in ['gilberd', 'gilbert', 'gilberdd', 'Gilberd.']) {
        expect(NameMatcher.wordSimilarity(w, 'Gilbert'), 1.0, reason: w);
      }
    });

    test('b/v, h muda, z/s finales', () {
      for (final w in ['Ahumada', 'aumada', 'Aumadas', 'Ahumadaz', 'haumadaz', 'Ahumadas']) {
        expect(NameMatcher.wordSimilarity(w, 'Ahumada'), 1.0, reason: w);
      }
    });

    test('b y v suenan igual', () {
      expect(NameMatcher.wordSimilarity('Vargas', 'Bargas'), 1.0);
      expect(NameMatcher.wordSimilarity('Valeria', 'Baleria'), 1.0);
    });

    test('números: diez = 10, dos = 2', () {
      expect(NameMatcher.wordSimilarity('diez', '10'), 1.0);
      expect(NameMatcher.wordSimilarity('dos', '2'), 1.0);
      expect(NameMatcher.wordSimilarity('dos', '10'), 0.0);
    });

    test('nombres distintos NO se confunden (Carlos, Carla, Mario, María)', () {
      expect(NameMatcher.wordSimilarity('Carlos', 'Carla'), lessThan(1.0));
      expect(NameMatcher.wordSimilarity('Mario', 'María'), lessThan(1.0));
      expect(NameMatcher.wordSimilarity('Pedro', 'Pablo'), 0.0);
    });
  });

  group('rank: lo que dijo contra la agenda', () {
    test('Gilberd / Gilberdd: es Gilbert y suena igual (no Carla ni Carlos)', () {
      for (final q in ['Gilberd', 'Gilberdd', 'gilberd.', 'Abre mi chat de Gilberd'.split(' ').last]) {
        final m = rank(q);
        expect(only(m), 'Gilbert', reason: q);
        expect(m.single.strong, isTrue, reason: q);
      }
    });

    test('Gilberde (otra letra de más): se parece pero no es seguro', () {
      final m = rank('Gilberde');
      expect(m.first.item, 'Gilbert');
      expect(m.first.strong, isFalse);
    });

    test('Laura Diez / Laura 10', () {
      expect(only(rank('Laura Diez')), 'Laura 10');
      expect(only(rank('laura 10')), 'Laura 10');
      expect(rank('Laura Diez').single.strong, isTrue);
    });

    test('Laur a 10 (el reconocimiento partió el nombre): una letra de diferencia, confiable', () {
      final m = rank('Laur a 10');
      expect(only(m), 'Laura 10');
      expect(m.single.confident, isTrue);
      expect(m.single.strong, isFalse);
    });

    test('Julia Dos / Julia 2', () {
      expect(only(rank('Julia Dos')), 'Julia 2');
    });

    test('Beatriz a secas: todas las Beatriz', () {
      expect(rank('Beatriz').map((m) => m.item), unorderedEquals(['Beatriz Ferrer', 'Beatriz Ahumada']));
    });

    test('variantes del apellido encuentran a Beatriz Ahumada', () {
      for (final q in [
        'Beatriz Ahumada',
        'Beatriz Aumada',
        'Beatriz Haumadaz',
        'Beatriz Aumadas',
        'Beatriz Ahumadas',
        'Beatriz Ahumadaz',
      ]) {
        final m = rank(q);
        expect(m.first.item, 'Beatriz Ahumada', reason: q);
        expect(m.first.strong, isTrue, reason: q);
        expect(m.length, 1, reason: '$q no debe traer también a Beatriz Ferrer');
      }
    });

    test('un apellido que no existe no encuentra a otra Beatriz', () {
      final agenda = ['Beatriz Ferrer'];
      expect(NameMatcher.rank('Beatriz Ahumada', agenda, (s) => s), isEmpty);
    });

    test('nombre sin parecido: nada', () {
      expect(rank('Zacarías'), isEmpty);
      expect(rank(''), isEmpty);
      expect(rank('abre el chat'), isEmpty, reason: 'son palabras de la orden, no un nombre');
    });

    test('un apellido suelto vale', () {
      expect(only(rank('Montero')), 'Pilar Montero');
    });
  });

  group('findInSentence: el nombre dentro de la frase entera', () {
    test('frases reales que no sacaban ningún nombre', () {
      const cases = {
        'Abre el WhatsApp de Gilberd.': 'Gilbert',
        'Abre el WhatsApp de Gilberde.': 'Gilbert',
        'Ubícame el "chat" de Gilberd en WhatsApp.': 'Gilbert',
        'Llame a Julia 2 en WhatsApp.': 'Julia 2',
        'Sí, quiero enviar un mensaje de WhatsApp a Julia Dos.': 'Julia 2',
        'Averéchate de Beatriz Ferrer en WhatsApp.': 'Beatriz Ferrer',
        'A ver, checa de Pilar Montero, en WhatsApp.': 'Pilar Montero',
        'Abril Chata Beatriz Ahumadas, en WhatsApp.': 'Beatriz Ahumada',
        'Ubicar a Fernando en WhatsApp.': 'Fernando',
        'Abre el chat de Juan Carlos en WhatsApp.': 'Juan Carlos',
      };
      cases.forEach((sentence, name) {
        expect(only(inSentence(sentence)), name, reason: sentence);
      });
    });

    test('varios con el mismo nombre: salen todos', () {
      expect(inSentence('Ubicar a Beatriz en WhatsApp.').map((m) => m.item),
          unorderedEquals(['Beatriz Ferrer', 'Beatriz Ahumada']));
      expect(inSentence('A ver el chat de Alberto').map((m) => m.item),
          unorderedEquals(['Alberto Ruiz', 'Alberto Soto']));
    });

    test('gana quien cubre más palabras del nombre', () {
      expect(only(inSentence('Abre el chat de Beatriz Ferrer')), 'Beatriz Ferrer');
      expect(only(inSentence('el chat de Juan Carlos')), 'Juan Carlos', reason: 'no Carlos ni Gilbert');
    });

    test('sin nombre en la frase: nada', () {
      for (final s in ['Abre WhatsApp', 'Abre el chat de WhatsApp.', 'Qué hora es', 'Compartir pantalla', '']) {
        expect(inSentence(s), isEmpty, reason: s);
      }
    });

    test('un nombre de una sola palabra solo vale si suena igual', () {
      expect(inSentence('Abre el chat de Normas'), isNotEmpty, reason: 'la s final no cambia el sonido');
      expect(inSentence('Abre el chat de Norto'), isEmpty);
    });
  });

  /// El usuario guarda a varios contactos como "Jubilado Pérez", "Jubilado Álvarez"... y
  /// les dice "Jubi Álvarez". El reconocimiento lo escribe Jubi, Hubi, Yubi, Jovi, Jupi, Hobby...
  group('"Jubi" por "Jubilado" (apodo cortado, con las variantes del reconocimiento)', () {
    const jubis = ['Jubilado Pérez', 'Jubilado Álvarez', 'Jubilado Martínez', 'Jubilado Lorena', 'Beatriz Ferrer', 'Gilbert'];
    List<NameMatch<String>> rank(String q) => NameMatcher.rank(q, jubis, (s) => s);

    test('palabras: el principio de "jubilado" suena igual con h/y/j iniciales', () {
      for (final w in ['Jubi', 'Hubi', 'Yubi', 'jubi.']) {
        expect(NameMatcher.wordSimilarity(w, 'Jubilado'), 1.0, reason: w);
      }
    });

    test('palabras: una letra distinta (Jovi, Jupi, Hobby) se parece, sin seguridad', () {
      for (final w in ['Jovi', 'Jupi', 'Hobby', 'Hobi', 'Gubi']) {
        expect(NameMatcher.wordSimilarity(w, 'Jubilado'), 0.8, reason: w);
      }
    });

    test('palabras: lo que no tiene que ver no se parece', () {
      for (final w in ['Jugo', 'Julio', 'Hoja', 'Juana']) {
        expect(NameMatcher.wordSimilarity(w, 'Jubilado'), lessThan(0.8), reason: w);
      }
    });

    test('con apellido: Jubi / Hubi / Yubi encuentran al jubilado exacto, con seguridad', () {
      const cases = {
        'Jubi Álvarez': 'Jubilado Álvarez',
        'Hubi Álvarez': 'Jubilado Álvarez',
        'Yubi Martínez': 'Jubilado Martínez',
        'Jubi Martinez': 'Jubilado Martínez',
        'Hubi Lorena': 'Jubilado Lorena',
        'Jubi Perez': 'Jubilado Pérez',
      };
      cases.forEach((q, name) {
        final m = rank(q);
        expect(m.length, 1, reason: q);
        expect(m.single.item, name, reason: q);
        expect(m.single.strong, isTrue, reason: q);
      });
    });

    test('con apellido: Jovi / Jupi / Hobby encuentran al mismo, pero preguntando (no es seguro)', () {
      const cases = {
        'Jovi Álvarez': 'Jubilado Álvarez',
        'Hobby Álvarez': 'Jubilado Álvarez',
        'Jupi Martínez': 'Jubilado Martínez',
        'Hobby Pérez': 'Jubilado Pérez',
      };
      cases.forEach((q, name) {
        final m = rank(q);
        expect(m.length, 1, reason: q);
        expect(m.single.item, name, reason: q);
        expect(m.single.strong, isFalse, reason: q);
        expect(m.single.confident, isTrue, reason: q);
      });
    });

    test('sin apellido: todos los jubilados (para elegir)', () {
      for (final q in ['Jubi', 'Hubi', 'Hobby']) {
        expect(rank(q).map((m) => m.item),
            unorderedEquals(['Jubilado Pérez', 'Jubilado Álvarez', 'Jubilado Martínez', 'Jubilado Lorena']),
            reason: q);
      }
    });

    test('un apellido de otra persona no se da por Jubi', () {
      expect(rank('Jubi Ferrer'), isEmpty);
      expect(rank('Jugo Álvarez'), isEmpty);
    });

    test('en la frase entera', () {
      List<NameMatch<String>> inSentence(String s) => NameMatcher.findInSentence(s, jubis, (s) => s);
      expect(inSentence('Abril Elchat de Hubi Martínez').map((m) => m.item), ['Jubilado Martínez']);
      expect(inSentence('Llama a Hobby Lorena por WhatsApp').map((m) => m.item), ['Jubilado Lorena']);
      expect(inSentence('Abre el chat de Jubi Álvarez').map((m) => m.item), ['Jubilado Álvarez']);
    });
  });
}
