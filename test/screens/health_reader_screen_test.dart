import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/capture_subject.dart';
import 'package:lamb/models/health_reading.dart';
import 'package:lamb/screens/health_reader_screen.dart';
import 'package:lamb/services/tts/tts_service.dart';
import 'package:provider/provider.dart';

import '../helpers/health_fakes.dart';
import '../helpers/image_reader_fakes.dart';

void main() {
  late FakeTTSService tts;
  late FakeHealthReaderService reader;
  late List<CaptureSubject> cameraOpenedFor;
  late List<Uint8List?> photos;

  setUp(() {
    tts = FakeTTSService();
    reader = FakeHealthReaderService();
    cameraOpenedFor = [];
    photos = [Uint8List.fromList([1, 2, 3])];
  });

  /// Pantalla de inicio con un botón que abre la lectura de Salud
  Future<void> pumpScreen(WidgetTester tester, {HealthSubject subject = HealthSubject.medicine}) async {
    await tester.pumpWidget(
      Provider<TTSService>.value(
        value: tts,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => HealthReaderScreen(
                    subject: subject,
                    readerService: reader,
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
}
