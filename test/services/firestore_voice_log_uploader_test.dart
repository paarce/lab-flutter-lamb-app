import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/voice_log_entry.dart';
import 'package:lamb/services/voice_command_log.dart';

VoiceLogEntry entry() => VoiceLogEntry(
      at: DateTime.utc(2026, 12, 31, 10),
      transcript: 'qué hora es',
      online: true,
      engine: 'elevenlabs',
      parsedBy: 'local',
      command: 'getTime',
      outcome: VoiceOutcome.success,
    );

void main() {
  late List<Map<String, Object?>> sent;
  late String? version;

  FirestoreVoiceLogUploader uploader({Object? failFirstWith}) {
    var calls = 0;
    return FirestoreVoiceLogUploader(
      appVersion: () async => version,
      add: (data) async {
        calls++;
        if (failFirstWith != null && calls == 1) throw failFirstWith;
        sent.add(data);
      },
    );
  }

  setUp(() {
    sent = [];
    version = '1.0.0+13';
  });

  test('cada registro lleva la versión de la app, para saber qué versión causó qué', () async {
    await uploader().upload(entry(), installId: 'abc');

    expect(sent.single['appVersion'], '1.0.0+13');
    expect(sent.single['installId'], 'abc');
    expect(sent.single['transcript'], 'qué hora es');
  });

  test('si no se sabe la versión (iOS, web), se envía igual sin ella', () async {
    version = null;
    await uploader().upload(entry(), installId: 'abc');

    expect(sent.single.containsKey('appVersion'), isFalse);
    expect(sent.single['command'], 'getTime');
  });

  test('si las reglas de Firestore aún no admiten la versión: el registro llega igual, sin ella', () async {
    final up = uploader(failFirstWith: FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'));

    await up.upload(entry(), installId: 'abc');
    expect(sent.single.containsKey('appVersion'), isFalse, reason: 'se reintenta sin el campo nuevo');
    expect(sent.single['command'], 'getTime');

    await up.upload(entry(), installId: 'abc');
    expect(sent.last.containsKey('appVersion'), isFalse, reason: 'y ya no se vuelve a intentar con él');
    expect(sent, hasLength(2));
  });

  test('otros errores no se esconden', () async {
    final up = uploader(failFirstWith: FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));

    await expectLater(up.upload(entry(), installId: 'abc'), throwsA(isA<FirebaseException>()));
    expect(sent, isEmpty);
  });
}
