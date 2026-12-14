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

    test('"Ayer" es ayer (en varios idiomas)', () {
      for (final t in ['Ayer', 'ayer', 'Yesterday', 'Ontem', 'Hier']) {
        expect(ChatDayParser.classify(t, now), ChatDay.yesterday, reason: t);
      }
    });

    test('los días de la semana son de antes de ayer', () {
      for (final t in ['lunes', 'Miércoles', 'sábado', 'Friday']) {
        expect(ChatDayParser.classify(t, now), ChatDay.earlier, reason: t);
      }
    });

    test('una fecha no es de hoy, salvo que sea hoy (día/mes o mes/día)', () {
      expect(ChatDayParser.classify('12/12/2026', now), ChatDay.yesterday, reason: 'el 12 es ayer');
      expect(ChatDayParser.classify('11/12/2026', now), ChatDay.earlier);
      expect(ChatDayParser.classify('1/11/26', now), ChatDay.earlier);
      expect(ChatDayParser.classify('13/12/2026', now), ChatDay.today);
      expect(ChatDayParser.classify('12/13/2026', now), ChatDay.today);
      expect(ChatDayParser.classify('13.12.26', now), ChatDay.today);
      expect(ChatDayParser.classify('13/12/2025', now), ChatDay.earlier, reason: 'otro año');
    });

    test('fechas largas: "5 de diciembre de 2026" (así salen los chats antiguos)', () {
      expect(ChatDayParser.classify('5 de diciembre de 2026', now), ChatDay.earlier);
      expect(ChatDayParser.classify('12 de diciembre de 2026', now), ChatDay.yesterday);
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

  group('UnreadSummary: qué se dice (todos los chats sin leer, separados por día)', () {
    UnreadChat chat(String name, String when, [int count = 0]) => UnreadChat(name: name, whenText: when, count: count);
    UnreadSummary summary(List<UnreadChat> chats) => UnreadSummary.of(chats, now);

    test('ninguno', () {
      expect(summary([]).spoken(), 'No tienes mensajes sin leer en WhatsApp.');
    });

    test('hoy, ayer y antes: tres bloques, en ese orden', () {
      final text = summary([
        chat('Ana', '18:10', 3),
        chat('Beto', '09:00'),
        chat('Carla', 'Ayer'),
        chat('Dani', 'lunes'),
        chat('Eva', '5 de diciembre de 2026'),
      ]).spoken();
      expect(text,
          'Tienes mensajes sin leer de 5 chats. De hoy: Ana y Beto. De ayer: Carla. De días anteriores: Dani y Eva.');
    });

    test('los días sin chats no se nombran', () {
      expect(summary([chat('Carla', 'Ayer'), chat('Pedro', 'Ayer')]).spoken(),
          'Tienes mensajes sin leer de 2 chats. De ayer: Carla y Pedro.');
      expect(summary([chat('Ana', '18:10')]).spoken(), 'Tienes mensajes sin leer de un chat. De hoy: Ana.');
      expect(summary([chat('Dani', 'lunes')]).spoken(),
          'Tienes mensajes sin leer de un chat. De días anteriores: Dani.');
    });

    test('los de ayer y de antes también se nombran (antes decía "no tienes mensajes de hoy")', () {
      final text = summary([chat('María', 'Ayer'), chat('Pedro', '12 de noviembre de 2026')]).spoken();
      expect(text, 'Tienes mensajes sin leer de 2 chats. De ayer: María. De días anteriores: Pedro.');
    });

    test('sin cifras de mensajes', () {
      final text = summary([chat('María', '18:10', 2), chat('Grupo Familia', '16:00', 5)]).spoken();
      expect(text, 'Tienes mensajes sin leer de 2 chats. De hoy: María y Grupo Familia.');
      expect(text, isNot(contains('5 mensajes')));
    });

    test('una fecha que no se reconoce (otro idioma) cuenta como días anteriores, nunca como hoy', () {
      expect(summary([chat('María', '昨天'), chat('Pedro', '?')]).spoken(),
          'Tienes mensajes sin leer de 2 chats. De días anteriores: María y Pedro.');
    });

    test('más de 5: dice cuántos hay, nombra 5 (hoy primero) y cuántos faltan', () {
      final s = summary([
        chat('Chat 1', '10:01'),
        chat('Chat 2', '10:02'),
        for (var i = 3; i <= 8; i++) chat('Chat $i', 'Ayer'),
      ]);
      final text = s.spoken();
      expect(text, 'Tienes mensajes sin leer de 8 chats. De hoy: Chat 1 y Chat 2. '
          'De ayer: Chat 3, Chat 4 y Chat 5. Y de 3 chats más.');
      expect(text, isNot(contains('Chat 6')));
    });

    test('si la lectura se cortó por el límite, dice "al menos"', () {
      expect(summary([chat('María', '10:00'), chat('Pedro', '09:00')]).spoken(lookedAtAll: false),
          'Tienes mensajes sin leer de al menos 2 chats. De hoy: María y Pedro.');
      expect(summary([chat('María', '10:00')]).spoken(lookedAtAll: false),
          'Tienes mensajes sin leer de al menos un chat. De hoy: María.');
    });

    test('los nombres se dicen sin emojis ni símbolos', () {
      expect(UnreadSummary.spokenName('Familia 👨‍👩‍👧 ❤️'), 'Familia');
      expect(UnreadSummary.spokenName('José Mª *Dr.*'), 'José Mª Dr.');
      expect(UnreadSummary.spokenName('🎉'), 'un chat');
    });
  });
}
