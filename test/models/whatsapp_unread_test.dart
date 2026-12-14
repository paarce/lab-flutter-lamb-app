import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/whatsapp_unread.dart';

void main() {
  // Domingo 13 de diciembre de 2026
  final now = DateTime(2026, 12, 13, 18, 40);

  group('ChatDayParser: ¿es de hoy?', () {
    test('la hora (en cualquier formato) es de hoy', () {
      for (final t in ['10:23', '9:05', '18.40', '10:23 a. m.', '6:40 pm', '6:40 PM', '10:23 a. m.']) {
        expect(ChatDayParser.classify(t, now), ChatDay.today, reason: t);
      }
    });

    test('"Ayer" y los días de la semana no son de hoy (en varios idiomas)', () {
      for (final t in ['Ayer', 'ayer', 'lunes', 'Miércoles', 'sábado', 'Yesterday', 'Friday', 'Ontem', 'Hier']) {
        expect(ChatDayParser.classify(t, now), ChatDay.earlier, reason: t);
      }
    });

    test('una fecha no es de hoy, salvo que sea hoy (día/mes o mes/día)', () {
      expect(ChatDayParser.classify('12/12/2026', now), ChatDay.earlier);
      expect(ChatDayParser.classify('1/11/26', now), ChatDay.earlier);
      expect(ChatDayParser.classify('13/12/2026', now), ChatDay.today);
      expect(ChatDayParser.classify('12/13/2026', now), ChatDay.today);
      expect(ChatDayParser.classify('13.12.26', now), ChatDay.today);
      expect(ChatDayParser.classify('13/12/2025', now), ChatDay.earlier, reason: 'otro año');
    });

    test('fechas largas: "5 de diciembre de 2026" (así salen los chats antiguos)', () {
      expect(ChatDayParser.classify('5 de diciembre de 2026', now), ChatDay.earlier);
      expect(ChatDayParser.classify('12 de noviembre de 2026', now), ChatDay.earlier);
      expect(ChatDayParser.classify('13 de diciembre de 2026', now), ChatDay.today);
      expect(ChatDayParser.classify('13 de diciembre', now), ChatDay.today);
      expect(ChatDayParser.classify('1 de enero de 2026', now), ChatDay.earlier);
      expect(ChatDayParser.classify('3 de marzo de 2025', now), ChatDay.earlier);
    });

    test('lo que no se reconoce es "unknown": nunca se da por de hoy', () {
      expect(ChatDayParser.classify('', now), ChatDay.unknown);
      expect(ChatDayParser.classify('xyz', now), ChatDay.unknown);
      expect(ChatDayParser.classify('昨天', now), ChatDay.unknown);
    });
  });

  group('UnreadSummary: qué se dice (todos los chats sin leer, sean del día que sean)', () {
    UnreadChat chat(String name, String when, [int count = 0]) => UnreadChat(name: name, whenText: when, count: count);

    test('ninguno', () {
      expect(UnreadSummary.of([]).spoken(), 'No tienes mensajes sin leer en WhatsApp.');
    });

    test('los de ayer y de antes también se nombran (antes decía "no tienes mensajes de hoy")', () {
      final text = UnreadSummary.of([
        chat('María', 'Ayer', 2),
        chat('Pedro', '12 de diciembre de 2026'),
        chat('Luis', 'lunes'),
      ]).spoken();
      expect(text, 'Tienes mensajes sin leer de 3 chats: María, Pedro y Luis.');
      expect(text, isNot(contains('hoy')));
    });

    test('mezcla de hoy, ayer y antes: todos, en el orden de WhatsApp', () {
      expect(
        UnreadSummary.of([chat('Ana', '18:10'), chat('Beto', 'Ayer'), chat('Carla', '5 de diciembre de 2026')]).spoken(),
        'Tienes mensajes sin leer de 3 chats: Ana, Beto y Carla.',
      );
    });

    test('uno solo: cuántos chats y el nombre, sin decir el número de mensajes', () {
      expect(UnreadSummary.of([chat('María', '10:23', 2)]).spoken(), 'Tienes mensajes sin leer de un chat: María.');
      expect(UnreadSummary.of([chat('María', 'Ayer')]).spoken(), 'Tienes mensajes sin leer de un chat: María.');
    });

    test('varios: sin cifras de mensajes y con "y" al final', () {
      final text = UnreadSummary.of([
        chat('María', '18:10', 2),
        chat('Grupo Familia', '16:00', 5),
        chat('Pedro', '09:00', 1),
      ]).spoken();
      expect(text, 'Tienes mensajes sin leer de 3 chats: María, Grupo Familia y Pedro.');
      expect(text, isNot(contains('5 mensajes')));
    });

    test('dos chats', () {
      expect(UnreadSummary.of([chat('María', '18:10'), chat('Pedro', 'Ayer')]).spoken(),
          'Tienes mensajes sin leer de 2 chats: María y Pedro.');
    });

    test('más de 5: dice cuántos hay y nombra los 5 más recientes', () {
      final s = UnreadSummary.of([for (var i = 1; i <= 8; i++) chat('Chat $i', i < 3 ? '10:0$i' : 'Ayer')]);
      expect(s.chats, hasLength(8));
      final text = s.spoken();
      expect(text, 'Tienes mensajes sin leer de 8 chats. Los más recientes son: Chat 1, Chat 2, Chat 3, Chat 4 y Chat 5.');
      expect(text, isNot(contains('Chat 6')));
    });

    test('si la lectura se cortó por el límite, dice "al menos"', () {
      expect(UnreadSummary.of([chat('María', '10:00'), chat('Pedro', '09:00')]).spoken(lookedAtAll: false),
          'Tienes mensajes sin leer de al menos 2 chats: María y Pedro.');
      expect(UnreadSummary.of([chat('María', '10:00')]).spoken(lookedAtAll: false),
          'Tienes mensajes sin leer de al menos un chat: María.');
    });

    test('los nombres se dicen sin emojis ni símbolos', () {
      expect(UnreadSummary.spokenName('Familia 👨‍👩‍👧 ❤️'), 'Familia');
      expect(UnreadSummary.spokenName('José Mª *Dr.*'), 'José Mª Dr.');
      expect(UnreadSummary.spokenName('🎉'), 'un chat');
    });
  });
}
