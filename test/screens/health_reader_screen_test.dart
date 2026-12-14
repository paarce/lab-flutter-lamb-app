import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/capture_subject.dart';
import 'package:lamb/models/health_reading.dart';
import 'package:lamb/models/offline_reading.dart';
import 'package:lamb/screens/health_reader_screen.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/tts/tts_service.dart';
import 'package:provider/provider.dart';

import '../helpers/health_fakes.dart';
import '../helpers/image_reader_fakes.dart';

void main() {
  late FakeTTSService tts;
  late FakeHealthReaderService reader;
  late List<CaptureSubject> cameraOpenedFor;
  late List<Uint8List?> photos;
  late FakeHealthPhotoStore store;
  late FakeHealthSaveConsent consent;

  setUp(() {
    store = FakeHealthPhotoStore();
    consent = FakeHealthSaveConsent();
    tts = FakeTTSService();
    reader = FakeHealthReaderService();
    cameraOpenedFor = [];
    photos = [Uint8List.fromList([1, 2, 3])];
  });

  /// Pantalla de inicio con un botón que abre la lectura de Salud
  Future<void> pumpScreen(
    WidgetTester tester, {
    HealthSubject subject = HealthSubject.medicine,
    ConnectivityService? connectivity,
    FakeTextRecognizer? ocr,
  }) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<TTSService>.value(value: tts),
          if (connectivity != null) ChangeNotifierProvider<ConnectivityService>.value(value: connectivity),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => HealthReaderScreen(
                    subject: subject,
                    readerService: reader,
                    textRecognizer: ocr ?? FakeTextRecognizer(),
                    photoStore: store,
                    saveConsent: consent,
                    capturePhoto: (context, captureSubject) async {
                      cameraOpenedFor.add(captureSubject);
                      return photos.isEmpty ? null : photos.removeAt(0);
                    },
                  ),
                )),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  testWidgets('abre la cámara de medicinas y muestra lo que pone con el aviso fijo', (tester) async {
    await pumpScreen(tester);

    expect(cameraOpenedFor.single, CaptureSubject.medicine);
    expect(find.text('Solo leo lo que pone. No doy consejos médicos.'), findsOneWidget);
    expect(find.textContaining('En la caja pone: Paracetamol'), findsOneWidget);
    expect(find.textContaining('Confírmalo con tu médico o farmacéutico.'), findsOneWidget);
    expect(find.bySemanticsLabel('Otra foto'), findsOneWidget);
  });

  testWidgets('si se sale de la cámara sin foto, vuelve al menú', (tester) async {
    photos = [];
    await pumpScreen(tester);

    expect(find.text('abrir'), findsOneWidget);
    expect(reader.readPhotos, isEmpty);
  });

  testWidgets('no legible: muestra por qué y "Otra foto" vuelve a abrir la cámara', (tester) async {
    reader.reading = FakeHealthReaderService.blurry;
    photos.add(Uint8List.fromList([7, 8]));
    await pumpScreen(tester, subject: HealthSubject.document);

    expect(cameraOpenedFor.single, CaptureSubject.document);
    expect(find.text('No se lee bien'), findsOneWidget);
    expect(find.textContaining('Está borroso.'), findsOneWidget);

    reader.reading = FakeHealthReaderService.legibleMedicine;
    await tester.tap(find.bySemanticsLabel('Otra foto'));
    await tester.pumpAndSettle();

    expect(cameraOpenedFor, hasLength(2));
    expect(reader.readPhotos.last, Uint8List.fromList([7, 8]));
    expect(find.text('No se lee bien'), findsNothing);
  });

  testWidgets('en "Otra foto", salir de la cámara deja la lectura anterior', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.bySemanticsLabel('Otra foto'));
    await tester.pumpAndSettle();

    expect(find.textContaining('En la caja pone: Paracetamol'), findsOneWidget);
    expect(reader.readPhotos, hasLength(1));
  });

  testWidgets('sin internet: aviso de poca fiabilidad, texto del teléfono y sin "Preguntar"', (tester) async {
    var online = false;
    final connectivity = ConnectivityService(probe: () async => online);
    await tester.runAsync(connectivity.check);
    final ocr = FakeTextRecognizer(FakeTextRecognizer.lines(['Ibuprofeno 600 mg']));

    await pumpScreen(tester, connectivity: connectivity, ocr: ocr);

    expect(find.text('Lectura sin internet'), findsOneWidget);
    expect(find.text(OfflineReading.warning), findsOneWidget);
    expect(find.text('Ibuprofeno 600 mg'), findsOneWidget);
    expect(reader.readPhotos, isEmpty);
    expect(find.bySemanticsLabel('Leer con internet'), findsNothing);

    online = true;
    await tester.runAsync(connectivity.check);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Leer con internet'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Leer con internet'));
    await tester.pumpAndSettle();
    expect(find.textContaining('En la caja pone: Paracetamol'), findsOneWidget);
  });

  testWidgets('Guardar: la primera vez pregunta; con "Guardar" se guarda y queda "Guardada"', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.bySemanticsLabel('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Guardar la foto'), findsOneWidget);
    expect(tts.spoken.last, contains('¿La guardo?'));

    await tester.tap(find.text('Guardar').last);
    await tester.pumpAndSettle();

    expect(store.albums.single.albumName, 'Lamb Medicinas');
    expect(consent.granted, isTrue);
    expect(find.bySemanticsLabel('Guardada'), findsOneWidget);
  });

  testWidgets('"No guardar" no guarda nada', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.bySemanticsLabel('Guardar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No guardar'));
    await tester.pumpAndSettle();

    expect(store.albums, isEmpty);
    expect(tts.spoken.last, 'De acuerdo, no la guardo.');
  });

  testWidgets('el gesto de atrás repite la foto; atrás otra vez en la cámara vuelve al menú', (tester) async {
    photos.add(Uint8List.fromList([4, 4]));
    await pumpScreen(tester);
    expect(cameraOpenedFor, hasLength(1));

    // Atrás desde la lectura: cámara de nuevo, con la foto nueva se lee
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(cameraOpenedFor, hasLength(2));
    expect(reader.readPhotos.last, Uint8List.fromList([4, 4]));
    expect(find.text('abrir'), findsNothing);

    // Atrás otra vez, y en la cámara también atrás (sin foto): al menú
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(cameraOpenedFor, hasLength(3));
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('el botón Volver de arriba va directo al menú', (tester) async {
    await pumpScreen(tester);
    await tester.tap(find.bySemanticsLabel('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('abrir'), findsOneWidget);
    expect(cameraOpenedFor, hasLength(1));
  });

  testWidgets('el botón principal (Detener / Repetir) está en medio, como en el lector de fotos', (tester) async {
    await pumpScreen(tester);
    final left = tester.getCenter(find.bySemanticsLabel('Otra foto')).dx;
    final middle = tester.getCenter(find.bySemanticsLabel(RegExp(r'^(Detener|Repetir)$'))).dx;
    final right = tester.getCenter(find.bySemanticsLabel('Guardar')).dx;
    expect(left < middle && middle < right, isTrue);
  });
}
