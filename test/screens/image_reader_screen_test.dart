import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/config/image_reader_config.dart';
import 'package:lamb/screens/image_reader_screen.dart';
import 'package:lamb/services/gallery_service.dart';
import 'package:lamb/services/tts/tts_service.dart';
import 'package:provider/provider.dart';

import '../helpers/image_reader_fakes.dart';

void main() {
  late FakeGalleryService gallery;
  late FakeImageReaderService reader;
  late FakeTTSService tts;

  setUp(() {
    // Bytes que no son una imagen real: el visor muestra el icono de foto
    // no disponible, pero la IA (fake) puede "leerlos"
    gallery = FakeGalleryService(count: 3, bytes: Uint8List.fromList([1, 2, 3]));
    reader = FakeImageReaderService();
    tts = FakeTTSService();
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    FakeSpeechService? speech,
    Future<bool> Function()? micPermission,
  }) async {
    await tester.pumpWidget(
      Provider<TTSService>.value(
        value: tts,
        child: MaterialApp(
          home: ImageReaderScreen(
            galleryService: gallery,
            readerService: reader,
            speechService: speech,
            requestMicPermission: micPermission ?? () async => true,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> readFirstPhoto(WidgetTester tester) async {
    await tester.pump(ImageReaderConfig.dwellDuration);
    await tester.pump();
  }

  testWidgets('shows the first photo with position and accessible controls',
      (tester) async {
    await pumpScreen(tester);

    expect(find.text('Foto 1 de 3'), findsOneWidget);
    expect(find.text('Quédate en esta foto y te la leeré.'), findsOneWidget);
    expect(find.bySemanticsLabel('Anterior'), findsOneWidget);
    expect(find.bySemanticsLabel('Siguiente'), findsOneWidget);
    expect(find.bySemanticsLabel('Leer foto'), findsOneWidget);

    // Desmontar antes de que salte el timer de permanencia
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('control buttons are at least 80dp tall', (tester) async {
    await pumpScreen(tester);

    final size = tester.getSize(find.widgetWithText(ElevatedButton, 'Siguiente'));
    expect(size.height, greaterThanOrEqualTo(80));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reads the photo after the dwell time and shows the description',
      (tester) async {
    await pumpScreen(tester);

    await tester.pump(ImageReaderConfig.dwellDuration);
    await tester.pump();

    expect(find.text('Descripción 1'), findsOneWidget);
    expect(find.text('Fotografía'), findsOneWidget);
    expect(tts.spoken.last, 'Descripción 1');
    // Mientras habla, el botón central permite detener la lectura
    expect(find.bySemanticsLabel('Detener'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('"Siguiente" moves to the next photo', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Siguiente'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));

    expect(find.text('Foto 2 de 3'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('hide-text button shows the photo without the panel',
      (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.bySemanticsLabel('Ocultar texto'));
    await tester.pump();

    expect(find.text('Quédate en esta foto y te la leeré.'), findsNothing);
    expect(find.bySemanticsLabel('Mostrar texto'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows settings shortcut when permission is denied',
      (tester) async {
    gallery.permission = GalleryPermission.denied;
    await pumpScreen(tester);
    // Cerrar el diálogo de error accesible
    await tester.pumpAndSettle();
    if (find.text('Cerrar').evaluate().isNotEmpty) {
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
    }

    expect(find.text('Necesito permiso para ver tus fotos.'), findsOneWidget);

    await tester.tap(find.text('Abrir configuración'));
    expect(gallery.settingsOpened, 1);
  });

  group('voice questions (phase 2)', () {
    testWidgets('"Preguntar" appears once the photo is read and is 80dp+',
        (tester) async {
      await pumpScreen(tester, speech: FakeSpeechService());
      expect(find.bySemanticsLabel('Preguntar sobre la foto'), findsNothing);

      await readFirstPhoto(tester);

      final button = find.bySemanticsLabel('Preguntar sobre la foto');
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(80));

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('no "Preguntar" button without speech recognition',
        (tester) async {
      await pumpScreen(tester);
      await readFirstPhoto(tester);

      expect(find.text('Preguntar sobre la foto'), findsNothing);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('tap to start, tap to send: shows question and answer',
        (tester) async {
      final speech = FakeSpeechService();
      await pumpScreen(tester, speech: speech);
      await readFirstPhoto(tester);

      await tester.tap(find.text('Preguntar sobre la foto'));
      await tester.pump();
      await tester.pump();

      expect(speech.starts, 1);
      expect(find.text('Toca para preguntar'), findsOneWidget);
      expect(
        find.text('Te escucho. Suelta el botón cuando termines.'),
        findsOneWidget,
      );

      speech.say('qué fecha es');
      await tester.pump();
      await tester.pump();
      expect(find.text('"qué fecha es"'), findsOneWidget);

      await tester.tap(find.text('Toca para preguntar'));
      await tester.pump();
      expect(find.text('Pensando...'), findsOneWidget);

      await tester.pump(ImageReaderConfig.transcriptGrace);
      await tester.pump();

      expect(reader.questions, ['qué fecha es']);
      expect(find.text('Tu pregunta: qué fecha es'), findsOneWidget);
      expect(find.text('Respuesta a: qué fecha es'), findsOneWidget);
      expect(tts.spoken.last, 'Respuesta a: qué fecha es');
      expect(find.text('Preguntar sobre la foto'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('TalkBack double tap toggles recording (semantic action)',
        (tester) async {
      final handle = tester.ensureSemantics();
      final speech = FakeSpeechService();
      await pumpScreen(tester, speech: speech);
      await readFirstPhoto(tester);

      tester.semantics.tap(find.semantics.byLabel('Preguntar sobre la foto'));
      await tester.pump();
      await tester.pump();
      expect(speech.starts, 1);

      speech.say('quién firma');
      await tester.pump();
      tester.semantics.tap(find.semantics.byLabel('Toca para preguntar'));
      await tester.pump();
      await tester.pump(ImageReaderConfig.transcriptGrace);
      await tester.pump();

      expect(reader.questions, ['quién firma']);

      await tester.pumpWidget(const SizedBox());
      handle.dispose();
    });

    testWidgets('the button reacts the instant it is touched (low vision)',
        (tester) async {
      // El permiso del micrófono queda pendiente: aún no se graba nada
      final permission = Completer<bool>();
      final speech = FakeSpeechService();
      await pumpScreen(
        tester,
        speech: speech,
        micPermission: () => permission.future,
      );
      await readFirstPhoto(tester);

      BoxDecoration buttonDecoration(String label) => tester
          .widget<Container>(find
              .ancestor(of: find.text(label), matching: find.byType(Container))
              .first)
          .decoration as BoxDecoration;

      expect(buttonDecoration('Preguntar sobre la foto').border, isNull);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Preguntar sobre la foto')),
      );
      await tester.pump();

      // Cambio visible al instante: texto nuevo y borde grueso (no solo color)
      expect(speech.starts, 0, reason: 'microphone not recording yet');
      expect(find.text('Suelta para preguntar'), findsOneWidget);
      final border = buttonDecoration('Suelta para preguntar').border;
      expect(border, isNotNull);
      expect((border as Border).top.width, greaterThanOrEqualTo(4));

      await gesture.up();
      permission.complete(true);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('press and hold records until release', (tester) async {
      final speech = FakeSpeechService();
      await pumpScreen(tester, speech: speech);
      await readFirstPhoto(tester);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Preguntar sobre la foto')),
      );
      await tester.pump();
      expect(speech.starts, 1);
      expect(find.text('Suelta para preguntar'), findsOneWidget);

      speech.say('a qué hora es la cita');
      // Mantener pulsado más que el umbral de toque corto (200 ms)
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 250)),
      );
      await gesture.up();
      await tester.pump();
      await tester.pump(ImageReaderConfig.transcriptGrace);
      await tester.pump();

      expect(reader.questions, ['a qué hora es la cita']);

      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('"Ampliar foto" enables zoom and disables swiping',
      (tester) async {
    await pumpScreen(tester);

    InteractiveViewer viewer() =>
        tester.widget<InteractiveViewer>(find.byType(InteractiveViewer).first);
    PageView pageView() => tester.widget<PageView>(find.byType(PageView));

    await tester.pump(); // carga de la foto
    expect(viewer().scaleEnabled, isFalse);

    await tester.tap(find.bySemanticsLabel('Ampliar foto'));
    await tester.pump();

    expect(viewer().scaleEnabled, isTrue);
    expect(pageView().physics, isA<NeverScrollableScrollPhysics>());
    expect(find.bySemanticsLabel('Quitar zoom'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Quitar zoom'));
    await tester.pump();
    expect(viewer().scaleEnabled, isFalse);

    await tester.pumpWidget(const SizedBox());
  });
}
