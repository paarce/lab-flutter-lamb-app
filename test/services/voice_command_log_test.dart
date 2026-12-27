import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:lamb/models/voice_log_entry.dart';
import 'package:lamb/services/usage_analytics.dart';
import 'package:lamb/services/voice_command_log.dart';

import '../helpers/voice_log_fakes.dart';

void main() {
  late MemoryVoiceLogStore store;
  late FakeVoiceLogUploader uploader;
  late VoiceCommandLog log;

  setUp(() async {
    store = MemoryVoiceLogStore();
    uploader = FakeVoiceLogUploader();
    log = VoiceCommandLog(store: store, uploader: uploader);
    await log.init();
  });

  group('VoiceLogEntry', () {
    test('survives a JSON round trip', () {
      final entry = VoiceLogEntry(
        at: DateTime.utc(2026, 12, 12, 10, 30),
        transcript: 'abrir chat Ángela Cordero',
        online: false,
        engine: 'on_device',
        parsedBy: 'local',
        command: 'openWhatsApp',
        outcome: VoiceOutcome.failed,
        reason: 'contact_not_found',
        durationMs: 1234,
      );
      final back = VoiceLogEntry.fromJson(entry.toJson());

      expect(back.at, entry.at);
      expect(back.transcript, 'abrir chat Ángela Cordero');
      expect(back.online, isFalse);
      expect(back.engine, 'on_device');
      expect(back.outcome, VoiceOutcome.failed);
      expect(back.reason, 'contact_not_found');
      expect(back.durationMs, 1234);
    });

    test('an unknown outcome does not crash when reading old data', () {
      final back = VoiceLogEntry.fromJson({
        'at': '2026-12-12T10:00:00.000Z',
        'outcome': 'something_new',
      });
      expect(back.outcome, VoiceOutcome.failed);
      expect(back.transcript, '');
    });
  });

  group('recording', () {
    test('always saves on the phone, and never uploads while the switch is off', () async {
      await log.record(sampleEntry());

      expect(store.saved, hasLength(1));
      expect(log.total, 1);
      expect(log.recent.single.transcript, 'dime la hora');
      expect(uploader.uploaded, isEmpty);
      expect(log.remoteEnabled, isFalse, reason: 'apagado por defecto');
    });

    test('with the switch on, each new entry is uploaded with an anonymous install id', () async {
      await log.setRemoteEnabled(true);
      await log.record(sampleEntry(transcript: 'uno'));
      await log.record(sampleEntry(transcript: 'dos'));
      await Future<void>.delayed(Duration.zero);

      expect(uploader.uploaded.map((u) => u.$1.transcript), ['uno', 'dos']);
      final ids = uploader.uploaded.map((u) => u.$2).toSet();
      expect(ids, hasLength(1), reason: 'el mismo identificador en cada subida');
      expect(ids.single, hasLength(24));
      expect(ids.single, isNot(contains('uno')));
    });

    test('the install id is kept between runs', () async {
      await log.setRemoteEnabled(true);
      await log.record(sampleEntry());
      await Future<void>.delayed(Duration.zero);
      final first = uploader.uploaded.single.$2;

      final again = VoiceCommandLog(store: store, uploader: uploader);
      await again.init();
      expect(again.remoteEnabled, isTrue, reason: 'el interruptor se recuerda');
      await again.record(sampleEntry());
      await Future<void>.delayed(Duration.zero);

      expect(uploader.uploaded.last.$2, first);
    });

    test('turning the switch on sends what was already saved, only once', () async {
      await log.record(sampleEntry(transcript: 'antes 1'));
      await log.record(sampleEntry(transcript: 'antes 2'));
      expect(uploader.uploaded, isEmpty);

      await log.setRemoteEnabled(true);
      expect(uploader.uploaded.map((u) => u.$1.transcript), ['antes 1', 'antes 2']);

      await log.setRemoteEnabled(false);
      await log.setRemoteEnabled(true);
      expect(uploader.uploaded, hasLength(2), reason: 'no repite lo ya enviado');
    });

    test('keeps only the 5 latest for display, newest first', () async {
      for (var i = 1; i <= 7; i++) {
        await log.record(sampleEntry(transcript: 'frase $i'));
      }
      expect(log.total, 7);
      expect(log.recent.map((e) => e.transcript),
          ['frase 7', 'frase 6', 'frase 5', 'frase 4', 'frase 3']);
    });

    test('a failing upload never breaks recording', () async {
      uploader.failWith = StateError('sin red');
      await log.setRemoteEnabled(true);

      await expectLater(log.record(sampleEntry()), completes);
      await Future<void>.delayed(Duration.zero);

      expect(store.saved, hasLength(1), reason: 'sigue guardado en el teléfono');
    });
  });

  group('HiveVoiceLogStore', () {
    late Directory dir;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('voice_log_test');
      Hive.init(dir.path);
    });

    tearDown(() async {
      await Hive.close();
      dir.deleteSync(recursive: true);
    });

    test('keeps entries in order and drops the oldest past the limit', () async {
      final hive = HiveVoiceLogStore();
      for (var i = 0; i < HiveVoiceLogStore.maxEntries + 3; i++) {
        await hive.add(sampleEntry(transcript: 'n$i'));
      }

      final all = await hive.entries();
      expect(all, hasLength(HiveVoiceLogStore.maxEntries));
      expect(all.first.transcript, 'n3');
      expect(all.last.transcript, 'n${HiveVoiceLogStore.maxEntries + 2}');
    });

    test('settings are stored apart from the log', () async {
      final hive = HiveVoiceLogStore();
      await hive.writeSetting('clave', 'valor');
      expect(await hive.readSetting('clave'), 'valor');
      expect(await hive.readSetting('no_existe'), isNull);
    });
  });

  test('the same switch turns the usage statistics on and off', () async {
    final previous = UsageAnalytics.instance;
    final fake = _CollectionSpy();
    UsageAnalytics.instance = UsageAnalytics.forTesting(fake);
    addTearDown(() => UsageAnalytics.instance = previous);

    await log.setRemoteEnabled(true);
    expect(UsageAnalytics.instance.enabled, isTrue);
    expect(fake.collection, isTrue);
    expect(fake.userId, hasLength(24));

    await log.setRemoteEnabled(false);
    expect(UsageAnalytics.instance.enabled, isFalse);
    expect(fake.collection, isFalse);
  });
}

class _CollectionSpy extends NoopAnalyticsBackend {
  bool? collection;
  String? userId;
  @override
  Future<void> setCollectionEnabled(bool enabled) async => collection = enabled;
  @override
  Future<void> setUserId(String? id) async => userId = id;
}
