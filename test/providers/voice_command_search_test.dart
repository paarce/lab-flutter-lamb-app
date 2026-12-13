import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/voice_log_entry.dart';
import 'package:lamb/providers/theme_provider.dart';
import 'package:lamb/providers/voice_command_provider.dart';
import 'package:lamb/services/app_search_service.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/system_info_service.dart';
import 'package:lamb/services/voice_command_log.dart';

import '../helpers/image_reader_fakes.dart';
import '../helpers/voice_log_fakes.dart';

class FakeAppSearchService implements AppSearchService {
  final List<Uri> opened = [];
  bool succeeds = true;

  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return succeeds;
  }
}

Future<void> settle([int ms = 40]) => Future.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const permissionsChannel = MethodChannel('flutter.baseflow.com/permissions/methods');
  const flutterTtsChannel = MethodChannel('flutter_tts');

  late FakeTTSService tts;
  late FakeSpeechService stt;
  late FakeAppSearchService search;
  late ConnectivityService connectivity;
  late MemoryVoiceLogStore store;
  late DateTime clock;
  late VoiceCommandProvider provider;

  setUp(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionsChannel, (call) async {
      if (call.method == 'requestPermissions') return {7: 1};
      return null;
    });
    messenger.setMockMethodCallHandler(flutterTtsChannel, (_) async => 1);

    tts = FakeTTSService();
    stt = FakeSpeechService();
    search = FakeAppSearchService();
    connectivity = ConnectivityService(probe: () async => true);
    store = MemoryVoiceLogStore();
    clock = DateTime(2026, 12, 13, 10);
    provider = VoiceCommandProvider(
      sttService: stt,
      ttsService: tts,
      themeProvider: ThemeProvider(),
      systemInfoService: SystemInfoService(),
      appSearchService: search,
      connectivityService: connectivity,
      voiceCommandLog: VoiceCommandLog(store: store, uploader: FakeVoiceLogUploader()),
      now: () => clock,
      finalWaitCloud: const Duration(milliseconds: 20),
    );
  });

  tearDown(() {
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(permissionsChannel, null);
    messenger.setMockMethodCallHandler(flutterTtsChannel, null);
  });

  /// Mantiene el botón, dice [phrase] y lo suelta (con internet)
  Future<void> say(String phrase) async {
    provider.startListening();
    await settle();
    stt.connect();
    stt.say(phrase);
    await settle();
    await provider.stopListening();
    await settle();
  }

  test('"busca en YouTube ..." repite lo entendido y abre YouTube con esa búsqueda', () async {
    await say('Busca en YouTube recetas de arepas.');

    expect(tts.spoken.last, 'Buscando en YouTube: recetas de arepas');
    expect(provider.lastResponse, 'Buscando en YouTube: recetas de arepas');
    expect(search.opened.single.toString(),
        'https://www.youtube.com/results?search_query=recetas+de+arepas');
  });

  test('desde el botón del menú: pregunta qué buscar y la siguiente frase es la búsqueda', () async {
    await provider.runCommand(CommandType.searchOnApp);
    expect(tts.spoken.last, contains('¿Qué quieres buscar en YouTube?'));
    expect(search.opened, isEmpty);

    // La frase puede contener palabras de otros comandos: es la búsqueda, no un comando
    await say('recetas para cenar a la hora de la tarde');

    expect(search.opened.single.queryParameters['search_query'],
        'recetas para cenar a la hora de la tarde');
  });

  test('"cancelar" tras la pregunta no busca nada', () async {
    await provider.runCommand(CommandType.searchOnApp);
    await say('cancelar');

    expect(search.opened, isEmpty);
    expect(tts.spoken.last, 'De acuerdo, no busco nada.');
  });

  test('la pregunta caduca: pasado un minuto, la frase es un comando normal', () async {
    await provider.runCommand(CommandType.searchOnApp);
    clock = clock.add(const Duration(minutes: 2));

    await say('hola');

    expect(search.opened, isEmpty);
    expect(tts.spoken.last, isNot(contains('Buscando')));
  });

  test('pulsar otro botón del menú deshace la pregunta pendiente', () async {
    await provider.runCommand(CommandType.searchOnApp);
    await provider.runCommand(CommandType.getTime);

    await say('hola');
    expect(search.opened, isEmpty);
  });

  test('solo se usa una vez: la frase siguiente ya no es una búsqueda', () async {
    await provider.runCommand(CommandType.searchOnApp);
    await say('gatos graciosos');
    await say('hola');

    expect(search.opened, hasLength(1));
  });

  test('sin internet: lo dice y no abre nada', () async {
    connectivity.reportOffline();
    await provider.runCommand(
      CommandType.searchOnApp,
      parameters: {'app': 'youtube', 'query': 'gatos'},
    );

    expect(tts.spoken.last, 'Para buscar en YouTube necesitas internet.');
    expect(search.opened, isEmpty);
  });

  test('si no se puede abrir, pide ayuda a un familiar', () async {
    search.succeeds = false;
    await provider.runCommand(
      CommandType.searchOnApp,
      parameters: {'app': 'youtube', 'query': 'gatos'},
    );

    expect(tts.spoken.last, 'No he podido abrir YouTube. Pide ayuda a un familiar.');
  });

  test('queda en el registro: éxito, pregunta y fallo con su motivo', () async {
    await say('busca en youtube gatos');
    await provider.runCommand(CommandType.searchOnApp);
    search.succeeds = false;
    await say('perros');

    final entries = store.saved;
    expect(entries.first.command, 'searchOnApp');
    expect(entries.first.outcome, VoiceOutcome.success);
    expect(entries.last.reason, 'not_opened');
    expect(entries.last.outcome, VoiceOutcome.failed);
  });
}
