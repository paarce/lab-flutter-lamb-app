import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/remote_command.dart';

void main() {
  group('RemoteCommand.decode', () {
    test('un toque ida y vuelta', () {
      final c = RemoteCommand.decode(const RemoteTap(0.25, 0.5).encode());
      expect(c, isA<RemoteTap>());
      expect((c as RemoteTap).x, 0.25);
      expect(c.y, 0.5);
    });

    test('acepta enteros (0 y 1) además de decimales', () {
      final c = RemoteCommand.decode('{"type":"tap","x":0,"y":1}');
      expect(c, isA<RemoteTap>());
    });

    test('pulsación larga', () {
      final c = RemoteCommand.decode('{"type":"long_press","x":0.1,"y":0.9}');
      expect(c, isA<RemoteLongPress>());
    });

    test('deslizamiento con su duración', () {
      final c = RemoteCommand.decode(
        RemoteSwipe(0.5, 0.8, 0.5, 0.2, durationMs: 400).encode(),
      ) as RemoteSwipe;
      expect(c.y1, 0.8);
      expect(c.y2, 0.2);
      expect(c.durationMs, 400);
    });

    test('la duración del deslizamiento se limita', () {
      expect(RemoteSwipe(0, 0, 1, 1, durationMs: 1).durationMs,
          RemoteSwipe.minDurationMs);
      expect(RemoteSwipe(0, 0, 1, 1, durationMs: 60000).durationMs,
          RemoteSwipe.maxDurationMs);
    });

    test('los seis botones del teléfono', () {
      for (final b in RemoteButton.values) {
        final c = RemoteCommand.decode(RemotePress(b).encode());
        expect(c, isA<RemotePress>());
        expect((c as RemotePress).button, b);
      }
      expect(RemoteButton.values.map((b) => b.wire),
          [
        'back',
        'home',
        'recents',
        'notifications',
        'volume_down',
        'volume_up'
      ]);
    });

    test('rechaza botones que no están en la lista', () {
      for (final name in ['power', 'lock', 'screenshot', 'volume_mute', '', 'BACK']) {
        expect(
          RemoteCommand.decode('{"type":"button","name":"$name"}'),
          isNull,
          reason: name,
        );
      }
      expect(RemoteCommand.decode('{"type":"button"}'), isNull);
    });

    test('rechaza posiciones fuera de la pantalla o que no son números', () {
      expect(RemoteCommand.decode('{"type":"tap","x":1.5,"y":0.5}'), isNull);
      expect(RemoteCommand.decode('{"type":"tap","x":-0.1,"y":0.5}'), isNull);
      expect(RemoteCommand.decode('{"type":"tap","x":"0.5","y":0.5}'), isNull);
      expect(RemoteCommand.decode('{"type":"tap","x":0.5}'), isNull);
      expect(
        RemoteCommand.decode('{"type":"swipe","x1":0,"y1":0,"x2":2,"y2":0}'),
        isNull,
      );
    });

    test('texto: insertar y reemplazar, con tildes y emojis', () {
      final c = RemoteCommand.decode(
        const RemoteText('Hola, ¿qué tal? 😀').encode(),
      ) as RemoteText;
      expect(c.text, 'Hola, ¿qué tal? 😀');
      expect(c.replace, isFalse);

      final r = RemoteCommand.decode(
        const RemoteText('', replace: true).encode(),
      ) as RemoteText;
      expect(r.text, '');
      expect(r.replace, isTrue);
    });

    test('texto: rechaza lo demasiado largo o que no es texto', () {
      final long = 'a' * (RemoteText.maxLength + 1);
      expect(RemoteCommand.decode(RemoteText(long).encode()), isNull);
      expect(
        RemoteCommand.decode('{"type":"text","value":12}'),
        isNull,
      );
      expect(RemoteCommand.decode('{"type":"text"}'), isNull);
    });

    test('mensaje de voz para el teléfono', () {
      final c = RemoteCommand.decode(const RemoteSay('No toques la pantalla').encode());
      expect(c, isA<RemoteSay>());
      expect((c as RemoteSay).text, 'No toques la pantalla');
    });

    test('mensaje de voz: se recorta y rechaza vacío o demasiado largo', () {
      expect((RemoteCommand.decode('{"type":"say","value":"  hola  "}') as RemoteSay).text, 'hola');
      expect(RemoteCommand.decode('{"type":"say","value":"   "}'), isNull);
      expect(RemoteCommand.decode('{"type":"say","value":7}'), isNull);
      expect(RemoteCommand.decode('{"type":"say"}'), isNull);
      expect(RemoteCommand.decode(RemoteSay('a' * (RemoteSay.maxLength + 1)).encode()), isNull);
    });

    test('Intro', () {
      expect(
        RemoteCommand.decode(const RemoteEnter().encode()),
        isA<RemoteEnter>(),
      );
    });

    test('rechaza basura y tipos desconocidos', () {
      expect(RemoteCommand.decode('no es json'), isNull);
      expect(RemoteCommand.decode('[1,2]'), isNull);
      expect(RemoteCommand.decode('{"type":"format_disk"}'), isNull);
      expect(RemoteCommand.decode('{}'), isNull);
    });
  });

  group('normalizeOnVideo', () {
    const video = Size(1080, 2340);

    test('el centro del vídeo es 0.5, 0.5', () {
      // Visor 1000x1000: el vídeo (vertical) llena el alto y deja franjas a los lados
      final p = normalizeOnVideo(
        local: const Offset(500, 500),
        viewSize: const Size(1000, 1000),
        videoSize: video,
      )!;
      expect(p.dx, closeTo(0.5, 1e-9));
      expect(p.dy, closeTo(0.5, 1e-9));
    });

    test('una franja negra lateral no es el vídeo', () {
      expect(
        normalizeOnVideo(
          local: const Offset(10, 500),
          viewSize: const Size(1000, 1000),
          videoSize: video,
        ),
        isNull,
      );
    });

    test('con clamp una posición fuera va al borde', () {
      final p = normalizeOnVideo(
        local: const Offset(10, 1200),
        viewSize: const Size(1000, 1000),
        videoSize: video,
        clamp: true,
      )!;
      expect(p.dx, 0.0);
      expect(p.dy, 1.0);
    });

    test('sin vídeo todavía no hay posición', () {
      expect(
        normalizeOnVideo(
          local: const Offset(1, 1),
          viewSize: const Size(100, 100),
          videoSize: Size.zero,
        ),
        isNull,
      );
    });
  });
}
