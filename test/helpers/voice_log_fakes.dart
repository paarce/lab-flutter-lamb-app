import 'package:lamb/models/voice_log_entry.dart';
import 'package:lamb/services/voice_command_log.dart';

class MemoryVoiceLogStore implements VoiceLogStore {
  final List<VoiceLogEntry> saved = [];
  final Map<String, String> settings = {};

  @override
  Future<void> add(VoiceLogEntry entry) async => saved.add(entry);

  @override
  Future<List<VoiceLogEntry>> entries() async => List.of(saved);

  @override
  Future<String?> readSetting(String key) async => settings[key];

  @override
  Future<void> writeSetting(String key, String value) async => settings[key] = value;
}

class FakeVoiceLogUploader implements VoiceLogUploader {
  final List<(VoiceLogEntry, String)> uploaded = [];
  Object? failWith;

  @override
  Future<void> upload(VoiceLogEntry entry, {required String installId}) async {
    if (failWith != null) throw failWith!;
    uploaded.add((entry, installId));
  }
}

VoiceLogEntry sampleEntry({
  String transcript = 'dime la hora',
  DateTime? at,
  VoiceOutcome outcome = VoiceOutcome.success,
}) =>
    VoiceLogEntry(
      at: at ?? DateTime.now().toUtc(),
      transcript: transcript,
      online: true,
      engine: 'elevenlabs',
      parsedBy: 'local',
      command: 'getTime',
      outcome: outcome,
    );
