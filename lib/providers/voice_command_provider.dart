import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../errors/app_error.dart';
import '../models/command.dart';
import '../models/home_menu.dart';
import '../models/health_reading.dart';
import '../screens/health_reader_screen.dart';
import '../screens/image_reader_screen.dart';
import '../screens/contact_search_screen.dart';
import '../screens/remote_control_host_screen.dart';
import '../screens/whatsapp_screen.dart';
import '../prompts/health_reader_prompt.dart';
import '../prompts/image_reader_prompt.dart';
import '../services/connectivity_service.dart';
import '../services/gallery_service.dart';
import '../services/health_photo_store.dart';
import '../services/image_reader_service.dart';
import '../services/llm/llm_client_factory.dart';
import '../services/llm/llm_config.dart';
import '../services/elevenlabs_service.dart';
import '../services/on_device_speech_service.dart';
import '../services/llm_parser_service.dart';
import '../models/search_destination.dart';
import '../models/voice_log_entry.dart';
import '../services/app_search_service.dart';
import '../services/menu_navigator.dart';
import '../services/mobile_data_service.dart';
import '../models/app_update.dart';
import '../services/app_update_service.dart';
import '../services/whatsapp_unread_service.dart';
import '../models/whatsapp_unread.dart';
import '../config/remote_support_config.dart';
import '../services/usage_analytics.dart';
import '../utils/name_matcher.dart';
import '../services/voice_command_log.dart';
import '../services/system_info_service.dart';
import '../services/tts/tts_config.dart';
import '../services/tts/tts_service.dart';
import '../services/whatsapp_service.dart';
import '../utils/nlp_parser.dart';
import 'contacts_provider.dart';
import 'device_contacts_provider.dart';
import 'theme_provider.dart';

/// Estados del sistema de comandos de voz
enum VoiceCommandState {
  /// Inactivo, esperando que usuario inicie
  idle,

  /// Conectando con el servicio de voz (con internet lento puede tardar unos
  /// segundos: se avisa al usuario de que la app está trabajando)
  connecting,

  /// Escuchando audio y transcribiendo
  listening,

  /// Esperando transcripción final del servidor
  waitingTranscription,

  /// Procesando comando reconocido
  processing,

  /// Error durante reconocimiento o ejecución
  error,
}

/// State management provider for voice commands
///
/// Orchestrates:
/// - ElevenLabsService (STT - Speech-to-Text)
/// - TTSService (feedback auditivo)
/// - NLPParser (parsing de comandos)
///
/// Features:
/// - Timeout de 10s (reseteado en cada palabra)
/// - Heurística de 3 palabras para procesar comando
/// - Feedback TTS para todas las acciones
class VoiceCommandProvider extends ChangeNotifier {
  final ElevenLabsService _sttService;
  final TTSService _ttsService;
  final ThemeProvider _themeProvider;
  final SystemInfoService _systemInfoService;
  final LLMParserService? _llmParserService;

  /// Código de la sesión de Compartir pantalla en marcha (null si no hay)
  final String? Function()? _sessionCode;

  /// Termina la sesión de Compartir pantalla
  final Future<void> Function()? _endShareSession;
  final WhatsAppService _whatsAppService;

  /// Chats recientes de WhatsApp (los 8 últimos abiertos desde la app)
  final ContactsProvider? _contactsProvider;

  /// Agenda del teléfono: "chat de María" busca aquí si no está en los recientes
  final DeviceContactsProvider? _deviceContactsProvider;

  /// Sabe si hay internet (opcional: sin él se asume que sí)
  final ConnectivityService? _connectivity;

  /// Reconocimiento de voz del teléfono, para cuando no hay internet
  final OnDeviceSpeechService? _onDeviceService;

  /// Reinicia los datos móviles (comando "resetea los datos móviles")
  /// Las pantallas de menú se registran aquí para que "abre la opción 4" sepa dónde está el usuario
  final MenuNavigator menuNavigator = MenuNavigator();

  final MobileDataService _mobileData;
  final WhatsAppUnreadService _unreadChats;
  final AppUpdateService _appUpdate;
  final Duration _speechWaitMax;
  final Duration _updatePollEvery;
  final Duration _updateMaxWait;

  /// Abre la búsqueda en otra app (YouTube...)
  final AppSearchService _appSearch;

  /// Tras "YouTube" sin decir qué buscar, la siguiente frase es la búsqueda
  SearchDestination? _pendingSearch;
  DateTime? _pendingSearchAt;
  static const _pendingSearchValidFor = Duration(seconds: 60);

  /// Reloj (inyectable para los tests): decide "buenos días / tardes / noches" y
  /// cuánto dura la pregunta pendiente de "¿qué quieres buscar?"
  final DateTime Function() _now;

  /// Registro de las peticiones de voz (opcional)
  final VoiceCommandLog? _log;

  // ---- Petición de voz en curso (para el registro) ----
  bool _attemptOnline = true;
  String _attemptEngine = 'elevenlabs';
  String _attemptParsedBy = 'local';
  VoiceOutcome _attemptOutcome = VoiceOutcome.success;
  String? _attemptReason;
  DateTime? _attemptReleasedAt;

  /// Anota cómo va la petición actual. Un fallo no lo pisa un éxito posterior
  void _note(VoiceOutcome outcome, [String? reason]) {
    _attemptOutcome = outcome;
    _attemptReason = reason;
  }

  /// Guarda la petición en el registro (no espera ni lanza errores)
  void _record({
    required String transcript,
    required String command,
    String? parsedBy,
    VoiceOutcome? outcome,
    String? reason,
    bool? online,
    String? engine,
  }) {
    // Estadísticas de uso: el resultado, nunca lo que se dijo
    UsageAnalytics.instance.voiceResult(
      command: command,
      outcome: (outcome ?? _attemptOutcome).name,
      reason: reason ?? _attemptReason,
      parsedBy: parsedBy ?? _attemptParsedBy,
      online: online ?? _attemptOnline,
      engine: engine ?? _attemptEngine,
    );
    final log = _log;
    if (log == null) return;
    final released = _attemptReleasedAt;
    unawaited(log.record(VoiceLogEntry(
      at: DateTime.now().toUtc(),
      transcript: transcript,
      online: online ?? _attemptOnline,
      engine: engine ?? _attemptEngine,
      parsedBy: parsedBy ?? _attemptParsedBy,
      command: command,
      outcome: outcome ?? _attemptOutcome,
      reason: reason ?? _attemptReason,
      durationMs: released == null ? null : DateTime.now().difference(released).inMilliseconds,
    )));
  }

  /// Motor que está escuchando ahora (ElevenLabs u on-device)
  SpeechRecognizer? _activeRecognizer;

  /// Se avisa de la falta de internet la primera vez que el usuario intenta
  /// hablar; después el botón naranja ya lo indica. Se reinicia al volver internet.
  bool _offlineNoticeGiven = false;

  /// Aviso hablado si conectar tarda
  Timer? _connectingTimer;

  /// Si conectar tarda más de esto, la voz dice "un momento"
  final Duration _connectingNoticeDelay;

  /// Espera de la transcripción final tras soltar el botón (ElevenLabs / teléfono)
  final Duration _reconnectionCheckEvery;
  final Duration _finalWaitCloud;
  final Duration _finalWaitLocal;

  /// ¿No hay internet? El botón de voz se pone naranja
  bool get isOffline => !(_connectivity?.isOnline ?? true);

  /// Callback para navegacion (configurado por la screen)
  void Function(Widget screen)? _navigationCallback;

  /// Estado actual del sistema de comandos
  VoiceCommandState _state = VoiceCommandState.idle;

  VoiceCommandState get state => _state;

  /// Transcripción actual en tiempo real
  String _currentTranscript = '';

  String get currentTranscript => _currentTranscript;

  /// Último comando ejecutado
  VoiceCommand? _lastCommand;

  VoiceCommand? get lastCommand => _lastCommand;

  /// Mensaje de error (si aplica)
  String? _errorMessage;

  String? get errorMessage => _errorMessage;

  /// Contador de comandos unknown consecutivos
  int _consecutiveUnknownCommands = 0;

  /// Máximo de comandos unknown antes de ayuda proactiva
  static const int _maxUnknownBeforeHelp = 3;

  /// Subscription al stream de transcripción
  StreamSubscription<String>? _transcriptionSubscription;

  /// Timer para timeout de 10 segundos
  Timer? _timeoutTimer;

  /// Duración del timeout (10 segundos)
  final Duration _timeoutDuration;

  /// Escucha **sin mantener pulsado** (el asistente digital abre la app y escucha): se da
  /// por terminada la frase cuando pasan [_handsFreeSilence] sin palabras nuevas
  final Duration _handsFreeSilence;
  bool _handsFree = false;
  Timer? _silenceTimer;

  /// Empieza a escuchar sin que haya que mantener el botón pulsado. Termina sola al
  /// callar quien habla; si no se oye nada, lo dice.
  Future<void> startListeningHandsFree() async {
    if (isBusy) return;
    _handsFree = true;
    await startListening();
    // No llegó a escuchar (permiso denegado, error...): no se queda esperando
    if (!isBusy) _endHandsFree();
  }

  void _endHandsFree() {
    _handsFree = false;
    _silenceTimer?.cancel();
    _silenceTimer = null;
  }

  /// Cada palabra nueva reinicia la espera; al callar, se procesa lo dicho
  void _armSilenceTimer() {
    if (!_handsFree) return;
    _silenceTimer?.cancel();
    _silenceTimer = Timer(_handsFreeSilence, () {
      if (!_handsFree || _state != VoiceCommandState.listening) return;
      _endHandsFree();
      unawaited(stopListening());
    });
  }

  VoiceCommandProvider({
    required ElevenLabsService sttService,
    required TTSService ttsService,
    required ThemeProvider themeProvider,
    required SystemInfoService systemInfoService,
    LLMParserService? llmParserService,
    WhatsAppService? whatsAppService,
    ContactsProvider? contactsProvider,
    DeviceContactsProvider? deviceContactsProvider,
    ConnectivityService? connectivityService,
    OnDeviceSpeechService? onDeviceSpeechService,
    MobileDataService? mobileDataService,
    WhatsAppUnreadService? whatsAppUnreadService,
    AppUpdateService? appUpdateService,
    String? Function()? sessionCode,
    Future<void> Function()? endShareSession,
    Duration speechWaitMax = const Duration(seconds: 12),
    Duration updatePollEvery = const Duration(seconds: 2),
    Duration updateMaxWait = const Duration(minutes: 8),
    AppSearchService? appSearchService,
    VoiceCommandLog? voiceCommandLog,
    Duration connectingNoticeDelay = const Duration(milliseconds: 1500),
    Duration reconnectionCheckEvery = const Duration(seconds: 4),
    Duration handsFreeSilence = const Duration(milliseconds: 1600),
    Duration listenTimeout = const Duration(seconds: 10),
    DateTime Function()? now,
    Duration finalWaitCloud = const Duration(seconds: 3),
    Duration finalWaitLocal = const Duration(milliseconds: 1200),
  })  : _now = now ?? DateTime.now,
        _connectingNoticeDelay = connectingNoticeDelay,
        _reconnectionCheckEvery = reconnectionCheckEvery,
        _handsFreeSilence = handsFreeSilence,
        _timeoutDuration = listenTimeout,
        _finalWaitCloud = finalWaitCloud,
        _finalWaitLocal = finalWaitLocal,
        _sttService = sttService,
        _connectivity = connectivityService,
        _onDeviceService = onDeviceSpeechService,
        _mobileData = mobileDataService ?? PlatformMobileDataService(),
        _unreadChats = whatsAppUnreadService ?? PlatformWhatsAppUnreadService(),
        _appUpdate = appUpdateService ?? PlatformAppUpdateService(),
        _sessionCode = sessionCode,
        _endShareSession = endShareSession,
        _speechWaitMax = speechWaitMax,
        _updatePollEvery = updatePollEvery,
        _updateMaxWait = updateMaxWait,
        _appSearch = appSearchService ?? UrlLauncherAppSearchService(),
        _log = voiceCommandLog,
        _ttsService = ttsService,
        _themeProvider = themeProvider,
        _systemInfoService = systemInfoService,
        _llmParserService = llmParserService,
        _whatsAppService = whatsAppService ?? WhatsAppService(),
        _contactsProvider = contactsProvider,
        _deviceContactsProvider = deviceContactsProvider {
    _connectivity?.addListener(_onConnectivityChanged);
  }

  // ========================================
  // Menú numerado (Funcionalidad 3.1)
  // ========================================

  /// Última respuesta que conviene ver en grande además de oírla
  /// (hora, fecha, batería, volumen, contraste).
  String? _lastResponse;

  String? get lastResponse => _lastResponse;

  /// Error pendiente de mostrar con `ErrorHandlerService` (diálogo + voz)
  AppError? _pendingError;

  /// Hay una escucha o un comando de voz en curso
  bool get isBusy =>
      _state == VoiceCommandState.connecting ||
      _state == VoiceCommandState.listening ||
      _state == VoiceCommandState.waitingTranscription ||
      _state == VoiceCommandState.processing;

  /// Devuelve el error pendiente y lo limpia (lo muestra la pantalla)
  AppError? takePendingError() {
    final error = _pendingError;
    _pendingError = null;
    return error;
  }

  /// Oculta la respuesta visible (al cambiar de pantalla)
  void clearLastResponse() {
    if (_lastResponse == null) return;
    _lastResponse = null;
    notifyListeners();
  }

  /// Ejecuta un comando desde un botón del menú.
  ///
  /// Hace exactamente lo mismo que el comando de voz equivalente
  /// (confirmación hablada, navegación, cambio de tema...): botones y voz
  /// comparten implementación.
  ///
  /// [parameters] son los mismos que extrae el parser de voz (por ejemplo
  /// `{'contact': 'María'}` para abrir el chat de un contacto reciente).
  Future<void> runCommand(
    CommandType type, {
    Map<String, dynamic>? parameters,
  }) async {
    if (isBusy) return;
    developer.log('Menu command: $type', name: 'VoiceCommandProvider');
    UsageAnalytics.instance.menuCommand(type.name);
    if (type != CommandType.searchOnApp) _pendingSearch = null;

    // Corta lo que se esté leyendo (ej. el resumen del submenú)
    try {
      await _ttsService.stop();
    } catch (e) {
      developer.log('Failed to stop TTS', name: 'VoiceCommandProvider', error: e);
    }

    try {
      await _executeCommand(VoiceCommand.now(
        type: type,
        originalText: 'menú',
        parameters: parameters,
      ));
    } catch (e, stackTrace) {
      developer.log(
        'Menu command failed',
        name: 'VoiceCommandProvider',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  /// Ejecuta una acción de WhatsApp; si falla, publica el error para que la
  /// pantalla visible lo muestre con `ErrorHandlerService` (diálogo + voz)
  ///
  /// Devuelve `true` si la acción terminó bien (así se puede anotar el chat como
  /// reciente solo cuando de verdad se abrió).
  Future<bool> _runWhatsApp(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } on AppError catch (e) {
      developer.log(
        'WhatsApp action failed: ${e.code}',
        name: 'VoiceCommandProvider',
        error: e,
      );
      _note(VoiceOutcome.failed, 'whatsapp_error');
      _pendingError = e;
      notifyListeners();
      return false;
    }
  }

  /// "Chat de María" cuando María no está entre los recientes: busca en la agenda del teléfono
  ///
  /// - Un contacto con un número claro (su único móvil) → abre el chat.
  /// - Varios contactos con ese nombre, o un contacto con varios números sin
  ///   móvil → abre la pantalla de búsqueda ya filtrada para elegir.
  /// - Sin resultados → recarga la agenda (por si se guardó con la app abierta) y busca
  ///   otra vez; si sigue sin aparecer, lo dice y lo deja visible.
  /// - Sin permiso → lo explica y lleva a "Mis contactos", que lo pide.
  /// Lo que se dice al abrir un chat; con mensaje ya escrito, avisa de que solo falta enviar
  String _openingChatPhrase(String name, String? prefilled) => prefilled == null
      ? 'Abriendo chat de $name'
      : 'Abriendo chat de $name. El código ya está escrito: solo toca enviar.';

  /// "Manda el código a María": abre su chat con el código de la sesión ya escrito
  Future<void> _sendSessionCode(String? contactName) async {
    final code = _sessionCode?.call();
    if (code == null) {
      _note(VoiceOutcome.failed, 'no_session');
      await _say('Todavía no hay un código. Entra en Compartir pantalla primero.', show: true);
      return;
    }
    if (contactName == null || contactName.isEmpty) {
      _note(VoiceOutcome.notUnderstood, 'no_contact');
      await _say('¿A quién se lo mando? Di, por ejemplo: manda el código a María.', show: true);
      return;
    }
    await _executeCommand(VoiceCommand.now(
      type: CommandType.openWhatsApp,
      originalText: 'manda el código a $contactName',
      parameters: {'contact': contactName, 'message': RemoteSupportConfig.codeMessage(code)},
    ));
  }

  /// Nombre del contacto que se menciona en [sentence] aunque el reconocimiento la
  /// haya torcido; null si ninguno, o si aún no se puede leer la agenda.
  /// Con varios que empatan ("Beatriz" y hay dos), devuelve lo que comparten
  /// (el nombre de pila) para que se elija de la lista.
  Future<String?> _contactNamedIn(String sentence) async {
    final device = _deviceContactsProvider;
    if (device == null) return null;
    await device.ensureLoaded(); // comprueba el permiso sin preguntar
    if (!device.hasAccess || device.contacts.isEmpty) return null;
    final found = device.findInSentence(sentence);
    if (found.isEmpty) return null;
    if (found.contacts.length == 1) return found.contacts.first.name;
    final first = NameMatcher.tokens(found.contacts.first.name);
    for (final token in first) {
      final inAll = found.contacts.skip(1).every(
            (c) => NameMatcher.tokens(c.name).any((t) => NameMatcher.wordSimilarity(t, token) >= 1.0),
          );
      if (inAll) return token;
    }
    return found.contacts.first.name;
  }

  /// El nombre guardado del único contacto que se nombra **entero y sonando igual** en
  /// [sentence], o null. Para frases que no son una orden conocida: por eso es más
  /// exigente que [_contactNamedIn] (un solo nombre de pila no basta, salvo que la
  /// frase hable de chat, mensaje o llamada).
  Future<String?> _contactClearlyNamedIn(String sentence) async {
    final device = _deviceContactsProvider;
    if (device == null) return null;
    await device.ensureLoaded(); // comprueba el permiso sin preguntar
    if (!device.hasAccess || device.contacts.isEmpty) return null;
    final found = device.findInSentence(sentence, fullName: true);
    if (!found.sure || found.contacts.length != 1) return null;
    final contact = found.contacts.single;
    final enoughWords = NameMatcher.tokens(contact.name).length >= 2;
    final talksAboutAChat = RegExp(r'chat|mensaje|llam|escrib|habl|whats|wasap|ubic|conversaci').hasMatch(sentence.toLowerCase());
    return (enoughWords || talksAboutAChat) ? contact.name : null;
  }

  Future<void> _openFromDeviceContacts(String name, {String? message, String? sentence}) async {
    final device = _deviceContactsProvider;
    if (device == null) {
      _note(VoiceOutcome.failed, 'contact_not_found');
      await _say('No encontré a $name.', show: true);
      return;
    }

    await device.ensureLoaded();
    if (!device.hasAccess) {
      _note(VoiceOutcome.failed, 'contacts_permission');
      await _ttsService.speak(
        'Para buscar a $name necesito ver tus contactos. '
        'Te llevo a Mis contactos para dar el permiso.',
      );
      _navigate(const WhatsAppScreen());
      return;
    }

    // Primero por las letras; si no, por cómo suena ("Gilberd" → "Gilbert", "Laura
    // Diez" → "Laura 10"); ver NameMatcher
    var found = device.searchSmart(name);
    developer.log(
      'Device contacts matching "$name": ${found.contacts.length} (${found.kind.name})',
      name: 'VoiceCommandProvider',
    );

    // La agenda se carga una vez y queda en memoria: si el usuario guardó el
    // contacto con la app abierta, no aparece. Antes de decir que no existe,
    // se vuelve a leer la agenda del teléfono y se busca de nuevo.
    if (found.isEmpty) {
      await device.reload();
      found = device.searchSmart(name);
      developer.log(
        'Device contacts matching "$name" after reloading the agenda: ${found.contacts.length}',
        name: 'VoiceCommandProvider',
      );
    }

    // El nombre sacado de la frase no sirve ("beatriz montero ... en pilar montero"):
    // se busca en la frase entera
    if (found.isEmpty && sentence != null) {
      found = device.findInSentence(sentence, fullName: true);
    }

    // Si falla el apellido, se ofrece el nombre de pila ("Beatriz Ahumada" → las Beatriz)
    if (found.isEmpty) {
      final words = NameMatcher.tokens(name);
      final byFirstName = words.length >= 2 ? device.searchSmart(words.first) : null;
      if (byFirstName != null && !byFirstName.isEmpty) {
        _note(VoiceOutcome.success, 'first_name_only');
        final count = byFirstName.contacts.length;
        await _ttsService.speak(
          count == 1
              ? 'No encontré a $name. Tengo a ${byFirstName.contacts.first.name}. Elígelo si es esa persona.'
              : 'No encontré a $name. Encontré $count con el nombre ${words.first}. Elige uno.',
        );
        _navigate(ContactSearchScreen(initialQuery: words.first));
        return;
      }
      _note(VoiceOutcome.failed, 'contact_not_found');
      await _say('No encontré a $name en tus contactos.', show: true);
      return;
    }

    final matches = found.contacts;
    final only = matches.length == 1 ? matches.first : null;

    // Se parece pero no es seguro: se deja elegir en vez de abrir el chat equivocado
    if (only != null && !found.sure) {
      _note(VoiceOutcome.success, 'unsure_match');
      await _ttsService.speak('No encontré a $name. ¿Es ${only.name}? Elígelo en la lista.');
      _navigate(ContactSearchScreen(initialQuery: only.name));
      return;
    }

    final phone = only?.autoPhone;
    if (only != null && phone != null) {
      await _ttsService.speak(_openingChatPhrase(only.name, message));
      final opened = await _runWhatsApp(
        () => _whatsAppService.openChatByPhone(phone.international, text: message),
      );
      if (opened) {
        await _contactsProvider?.recordChatOpened(
          id: only.id,
          name: only.name,
          phoneNumber: phone.international,
        );
      }
      return;
    }

    _note(VoiceOutcome.success, only != null ? 'multiple_numbers' : 'ambiguous');
    await _ttsService.speak(
      only != null
          ? '${only.name} tiene varios números. Elige cuál usar.'
          : 'Encontré ${matches.length} contactos. Elige uno.',
    );
    // Lo que se busca en la lista: lo dicho si las letras coinciden; si no, el
    // nombre de pila del contacto (así aparecen los que suenan parecido)
    final listQuery = found.kind == ContactMatchKind.exact
        ? name
        : NameMatcher.tokens(matches.first.name).first;
    _navigate(ContactSearchScreen(initialQuery: listQuery));
  }

  void _navigate(Widget screen) {
    final callback = _navigationCallback;
    if (callback == null) {
      developer.log('Navigation callback not set', name: 'VoiceCommandProvider');
      return;
    }
    callback(screen);
  }

  /// Habla [text] y, si [show], lo deja visible en pantalla
  Future<void> _say(String text, {bool show = false}) async {
    if (show) {
      _lastResponse = text;
      notifyListeners();
    }
    await _ttsService.speak(text);
  }

  /// Salud (13.1 / 13.2): abre la cámara guiada y lee lo que pone.
  ///
  /// También sin internet: la cámara funciona y la pantalla lee el texto con el
  /// reconocimiento del teléfono, con un aviso de poca fiabilidad (13.5).
  Future<void> _openHealthReader(HealthSubject subject) async {
    if (isOffline) _note(VoiceOutcome.success, 'offline_reading');
    await _say(subject.openingMessage);
    _navigate(HealthReaderScreen(subject: subject));
  }

  SearchDestination? _takePendingSearch() {
    final destination = _pendingSearch;
    final at = _pendingSearchAt;
    _pendingSearch = null;
    _pendingSearchAt = null;
    if (destination == null || at == null) return null;
    return _now().difference(at) <= _pendingSearchValidFor ? destination : null;
  }

  /// "Busca en YouTube recetas de arepas": abre YouTube con esa búsqueda.
  ///
  /// - Sin texto de búsqueda (botón del menú o solo "YouTube"): pregunta qué buscar y la
  ///   siguiente frase es la búsqueda.
  /// - Sin internet: lo dice y no abre nada (la voz sí funciona sin conexión, YouTube no).
  /// - Repite lo entendido antes de abrir; el texto también se ve en pantalla.
  Future<void> _searchOnApp(Map<String, dynamic>? parameters) async {
    final destination =
        SearchDestinations.byId(parameters?['app'] as String?) ?? SearchDestinations.all.first;
    final query = NLPParser.cleanSearchQuery(parameters?['query'] as String?);

    if (query.isEmpty) {
      _pendingSearch = destination;
      _pendingSearchAt = _now();
      _note(VoiceOutcome.success, 'asked_query');
      await _say(
        '¿Qué quieres buscar en ${destination.name}? '
        'Mantén pulsado el botón y dímelo.',
        show: true,
      );
      return;
    }

    if (isOffline) {
      _note(VoiceOutcome.failed, 'offline');
      await _say('Para buscar en ${destination.name} necesitas internet.', show: true);
      return;
    }

    await _say('Buscando en ${destination.name}: $query', show: true);
    final opened = await _appSearch.open(destination.urlFor(query));
    if (!opened) {
      _note(VoiceOutcome.failed, 'not_opened');
      await _say(
        'No he podido abrir ${destination.name}. Pide ayuda a un familiar.',
        show: true,
      );
    }
  }

  /// "Ponme al día": saludo según la hora, la hora y la fecha, y deja la pregunta abierta.
  ///
  /// Si un paso falla (por ejemplo no se puede leer la hora) lo dice y sigue con el
  /// siguiente: la rutina nunca se queda a medias en silencio. Cualquier otro comando
  /// se da como siempre, volviendo a mantener pulsado el botón de voz.
  Future<void> _startTheDay() async {
    final hour = _now().hour;
    final greeting = hour < 12
        ? 'Buenos días'
        : hour < 20
            ? 'Buenas tardes'
            : 'Buenas noches';

    final lines = <String>[];
    try {
      lines.add('Son las ${await _systemInfoService.getTime()}');
    } catch (e) {
      developer.log('Failed to get time', name: 'VoiceCommandProvider', error: e);
      lines.add('No pude obtener la hora');
      _note(VoiceOutcome.failed, 'time_unavailable');
    }
    try {
      lines.add('Hoy es ${await _systemInfoService.getDate()}');
    } catch (e) {
      developer.log('Failed to get date', name: 'VoiceCommandProvider', error: e);
      lines.add('No pude obtener la fecha');
      _note(VoiceOutcome.failed, 'date_unavailable');
    }

    // Lo que se ve en pantalla: una línea por dato
    _lastResponse = '$greeting.\n${lines.join('.\n')}.';
    notifyListeners();

    // UNA sola frase para la voz: `speak` no espera a que acabe la anterior, y la
    // segunda cortaba a la primera (solo se oía "¿Qué quieres hacer?" y no la hora
    // ni la fecha). Lo mismo pasó con "Foto hecha" en la cámara de Salud.
    await _ttsService.speak(
      '$greeting. ${lines.join('. ')}. '
      '¿Qué quieres hacer? Mantén pulsado el botón para decírmelo.',
    );
  }

  /// "Abre la opción 4" / "opción 4, 1": pulsa esa opción del menú que se está viendo.
  ///
  /// Según dónde esté el usuario: en el menú principal, el primer número abre la
  /// categoría (y los siguientes, lo de dentro); dentro de una categoría, el primer
  /// número es una opción de esa categoría. No hay frase de confirmación: la
  /// categoría se lee a sí misma y la acción habla por su cuenta (dos frases seguidas
  /// se cortan).
  Future<void> _openMenuOption(Map<String, dynamic>? parameters) async {
    final path = [
      for (final n in (parameters?['path'] as List<dynamic>? ?? const [])) (n as num).toInt(),
    ];
    final result = await menuNavigator.go(path);
    developer.log('Menu option $path: ${result.kind.name}', name: 'VoiceCommandProvider');
    if (result.kind != MenuNavKind.opened && result.kind != MenuNavKind.action) {
      _note(VoiceOutcome.failed, result.kind.name);
    }

    switch (result.kind) {
      case MenuNavKind.opened:
        break;
      case MenuNavKind.action:
        // Igual que pulsar el botón: corta lo que se esté leyendo y ejecuta
        try {
          await _ttsService.stop();
        } catch (e) {
          developer.log('Failed to stop TTS', name: 'VoiceCommandProvider', error: e);
        }
        await _executeCommand(VoiceCommand.now(type: result.action!.command, originalText: 'opción'));
      case MenuNavKind.notInMenu:
        await _say('Ahora no estás en un menú. Toca Volver para ir al menú principal.', show: true);
      case MenuNavKind.noSuchOption:
        final many = result.count == 1 ? 'una opción' : '${result.count} opciones';
        await _say(
          result.where == 'el menú' ? 'El menú solo tiene $many.' : 'En ${result.where} solo hay $many.',
          show: true,
        );
      case MenuNavKind.needsAction:
        await _say(
          'Esa opción tiene ${result.count} botones. Di ${result.phrases.map((p) => '"$p"').join(' o ')}.',
          show: true,
        );
      case MenuNavKind.noSuchAction:
        await _say('Esa opción solo tiene ${result.count} botones.', show: true);
      case MenuNavKind.failed:
        await _say('No he podido abrir esa opción. Tócala en la pantalla.', show: true);
    }
  }


  /// Espera a que la voz termine de hablar (máximo [_speechWaitMax]).
  ///
  /// `speak` no espera a que acabe la frase anterior y la siguiente la corta.
  Future<void> _waitForSpeechToEnd() async {
    final until = DateTime.now().add(_speechWaitMax);
    while (_ttsService.isSpeaking && DateTime.now().isBefore(until)) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
  }

  /// "Chats sin leer": abre WhatsApp, lee la lista filtrada por "No leídos" y
  /// dice de qué chats son los mensajes de hoy (Funcionalidad 14).
  ///
  /// Dos avisos de voz, como se acordó: antes (qué va a pasar y que no se toque
  /// el teléfono) y después (que ya ha terminado y el resultado). Funciona sin
  /// internet: solo lee la pantalla de WhatsApp.
  Future<void> _whatsAppUnread() async {
    _setState(VoiceCommandState.processing);
    try {
      await _say(
        'Voy a abrir WhatsApp para mirar los chats sin leer. '
        'No toques el teléfono: tardo unos segundos.',
        show: true,
      );

      final reading = await _unreadChats.readUnreadChats();
      developer.log(
        'WhatsApp unread: ${reading.result} (${reading.chats.length} chats)',
        name: 'VoiceCommandProvider',
      );
      if (reading.result != WhatsAppUnreadResult.ok) _note(VoiceOutcome.failed, reading.result.name);

      // El aviso de antes puede seguir sonando: esperar a que acabe antes de
      // decir el resultado
      await _waitForSpeechToEnd();

      final String text;
      switch (reading.result) {
        case WhatsAppUnreadResult.ok:
          final summary = UnreadSummary.of(reading.chats, _now());
          text = 'Ya he terminado. ${summary.spoken(lookedAtAll: reading.chats.length < 12)}';
        case WhatsAppUnreadResult.serviceOff:
          text = 'Para hacer esto necesito el permiso de accesibilidad. '
              'Pide a un familiar que lo active en Estado del teléfono.';
        case WhatsAppUnreadResult.notInstalled:
          text = 'No encuentro WhatsApp en este teléfono.';
        case WhatsAppUnreadResult.notRegistered:
          text = 'WhatsApp todavía no está configurado en este teléfono. Pide ayuda a un familiar.';
        case WhatsAppUnreadResult.locked:
          text = 'El teléfono está bloqueado. Desbloquéalo y vuelve a pedírmelo.';
        case WhatsAppUnreadResult.busy:
          text = 'Ya lo estoy haciendo. Espera un momento.';
        case WhatsAppUnreadResult.unsupported:
          text = 'Esto solo funciona en teléfonos Android.';
        case WhatsAppUnreadResult.filterNotFound:
        case WhatsAppUnreadResult.listNotFound:
        case WhatsAppUnreadResult.timeout:
          text = 'No he podido mirar los chats sin leer. Abre WhatsApp tú mismo, '
              'o pide ayuda a un familiar.';
      }
      // Si WhatsApp no quedó con todos los chats, el usuario tiene que saberlo y poder arreglarlo
      final warning = reading.filterRestored ? '' : ' $_filterNotRestoredWarning';
      await _say('$text$warning', show: true);
    } finally {
      _setState(VoiceCommandState.idle);
    }
  }

  static const _filterNotRestoredWarning =
      'Atención: no he podido dejar WhatsApp mostrando todos los chats. '
      'Di "abre WhatsApp todos" para arreglarlo.';

  /// "Abre WhatsApp todos": abre WhatsApp y elige el filtro "Todos". Sirve para arreglar un filtro
  /// que se haya quedado puesto (por ejemplo, si algo falló a mitad de "chats sin leer").
  Future<void> _openWhatsAppAll() async {
    _setState(VoiceCommandState.processing);
    try {
      await _say('Voy a abrir WhatsApp con todos los chats.', show: true);
      final reading = await _unreadChats.showAllChats();
      await _waitForSpeechToEnd();

      final String text;
      switch (reading.result) {
        case WhatsAppUnreadResult.ok:
          text = reading.filterRestored
              ? 'Listo. WhatsApp está abierto con todos los chats.'
              : 'He abierto WhatsApp, pero no he podido comprobar que muestre todos los chats. '
                  'Toca arriba la palabra Todos.';
        case WhatsAppUnreadResult.serviceOff:
          text = 'Para hacer esto necesito el permiso de accesibilidad. '
              'Pide a un familiar que lo active en Estado del teléfono.';
        case WhatsAppUnreadResult.notInstalled:
          text = 'No encuentro WhatsApp en este teléfono.';
        case WhatsAppUnreadResult.notRegistered:
          text = 'WhatsApp todavía no está configurado en este teléfono. Pide ayuda a un familiar.';
        case WhatsAppUnreadResult.locked:
          text = 'El teléfono está bloqueado. Desbloquéalo y vuelve a pedírmelo.';
        case WhatsAppUnreadResult.busy:
          text = 'Ya lo estoy haciendo. Espera un momento.';
        case WhatsAppUnreadResult.unsupported:
          text = 'Esto solo funciona en teléfonos Android.';
        case WhatsAppUnreadResult.filterNotFound:
        case WhatsAppUnreadResult.listNotFound:
        case WhatsAppUnreadResult.timeout:
          text = reading.filterRestored
              ? 'He abierto WhatsApp.'
              : 'He abierto WhatsApp, pero no he podido dejar todos los chats. Toca arriba la palabra Todos.';
      }
      if (reading.result != WhatsAppUnreadResult.ok || !reading.filterRestored) {
        _note(VoiceOutcome.failed, reading.result.name);
      }
      await _say(text, show: true);
    } finally {
      _setState(VoiceCommandState.idle);
    }
  }

  // ========================================
  // Actualizar la app (Firebase App Distribution)
  // ========================================

  /// Busca una versión nueva. Si el tester aún no inició sesión con Google, lo
  /// explica y abre el inicio de sesión (una sola vez por teléfono).
  Future<AppUpdateCheckResult> _lookForUpdate() async {
    var result = await _appUpdate.check();
    if (result.check == AppUpdateCheck.signInNeeded) {
      await _say(
        'Para buscar actualizaciones necesito que inicies sesión con tu cuenta de Google. '
        'Solo hace falta una vez. Si no sabes cómo, pide ayuda a un familiar.',
        show: true,
      );
      await _waitForSpeechToEnd();
      if (await _appUpdate.signIn()) {
        result = await _appUpdate.check();
      }
    }
    if (result.check != AppUpdateCheck.upToDate && result.check != AppUpdateCheck.available) {
      _note(VoiceOutcome.failed, result.check.name);
    }
    return result;
  }

  /// Lo que se dice cuando no se pudo saber si hay versión nueva
  String? _updateCheckProblem(AppUpdateCheck check) => switch (check) {
        AppUpdateCheck.signInNeeded => 'No se ha iniciado la sesión de Google, así que no puedo buscar '
            'actualizaciones. Pide a un familiar que te ayude.',
        AppUpdateCheck.apiDisabled => 'Falta activar un servicio de Firebase para buscar actualizaciones. '
            'Avisa a quien se encarga de la aplicación.',
        AppUpdateCheck.network => 'No he podido buscar actualizaciones. Comprueba que tienes internet.',
        AppUpdateCheck.unsupported => 'Esto solo funciona en teléfonos Android.',
        AppUpdateCheck.failed => 'No he podido buscar actualizaciones. Inténtalo más tarde.',
        _ => null,
      };

  /// "Busca actualizaciones": dice si hay una versión nueva, sin instalar nada.
  Future<void> _checkAppUpdate() async {
    _setState(VoiceCommandState.processing);
    try {
      await _say('Voy a buscar si hay una versión nueva.', show: true);
      final result = await _lookForUpdate();
      await _waitForSpeechToEnd();

      final problem = _updateCheckProblem(result.check);
      if (problem != null) {
        await _say(problem, show: true);
      } else if (result.check == AppUpdateCheck.upToDate) {
        await _say('Ya tienes la última versión, la ${result.currentBuild}.', show: true);
      } else {
        await _say(
          'Hay una versión nueva, la ${result.newBuild}. Tú tienes la ${result.currentBuild}. '
          'Para instalarla, di "actualiza la app", o ${HomeMenu.pathTo(CommandType.installAppUpdate)}.',
          show: true,
        );
      }
    } finally {
      _setState(VoiceCommandState.idle);
    }
  }

  /// "Actualiza la app": descarga la versión nueva e Android la instala. Con
  /// accesibilidad, el cuadro de confirmación de Android lo pulsa la app.
  ///
  /// La app se cierra al instalarse: lo que pasa después se cuenta al abrirla
  /// otra vez ([announceUpdateIfDone]).
  Future<void> _installAppUpdate() async {
    _setState(VoiceCommandState.processing);
    try {
      await _say('Voy a buscar si hay una versión nueva.', show: true);
      final result = await _lookForUpdate();
      await _waitForSpeechToEnd();

      final problem = _updateCheckProblem(result.check);
      if (problem != null) {
        await _say(problem, show: true);
        return;
      }
      if (result.check == AppUpdateCheck.upToDate) {
        await _say('Ya tienes la última versión, la ${result.currentBuild}.', show: true);
        return;
      }

      await _say(
        'Hay una versión nueva, la ${result.newBuild}. Voy a instalarla. '
        'No toques el teléfono: tarda un par de minutos y la aplicación se cerrará sola. '
        'Cuando termine, ábrela otra vez.',
        show: true,
      );
      await _waitForSpeechToEnd();

      final start = await _appUpdate.install();
      developer.log('App update start: $start', name: 'VoiceCommandProvider');
      switch (start) {
        case AppUpdateStart.started:
          break;
        case AppUpdateStart.startedManual:
          await _say(
            'No tengo el permiso de accesibilidad, así que aparecerá un aviso del teléfono. '
            'Cuando salga, toca Actualizar.',
            show: true,
          );
        case AppUpdateStart.signInNeeded:
          _note(VoiceOutcome.failed, 'signInNeeded');
          await _say(_updateCheckProblem(AppUpdateCheck.signInNeeded)!, show: true);
          return;
        case AppUpdateStart.unsupported:
          await _say(_updateCheckProblem(AppUpdateCheck.unsupported)!, show: true);
          return;
        case AppUpdateStart.failed:
          _note(VoiceOutcome.failed, 'installStart');
          await _say('No he podido empezar la actualización. Pide ayuda a un familiar.', show: true);
          return;
      }

      await _followUpdate();
    } finally {
      _setState(VoiceCommandState.idle);
    }
  }

  /// Mira cada pocos segundos cómo va la descarga y avisa de lo importante.
  /// Si la instalación sale bien, la app se cierra y esto deja de ejecutarse.
  Future<void> _followUpdate() async {
    final deadline = DateTime.now().add(_updateMaxWait);
    var halfSaid = false;
    var downloadedSaid = false;

    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(_updatePollEvery);
      final progress = await _appUpdate.progress();

      switch (progress.state) {
        case AppUpdateState.failed:
          _note(VoiceOutcome.failed, progress.failure ?? 'updateFailed');
          await _say(_updateFailureText(progress.failure), show: true);
          return;
        case AppUpdateState.downloaded:
          if (!downloadedSaid) {
            downloadedSaid = true;
            await _say('La descarga ya está. Ahora se instala.', show: true);
          }
        case AppUpdateState.downloading:
          if (!halfSaid && progress.percent >= 50) {
            halfSaid = true;
            await _say('Voy por la mitad de la descarga.', show: true);
          }
        case AppUpdateState.idle:
          break;
      }
    }
    _note(VoiceOutcome.failed, 'updateTimeout');
    await _say(
      'La actualización está tardando demasiado. Si no ha terminado, vuelve a pedirla.',
      show: true,
    );
  }

  String _updateFailureText(String? failure) => switch (failure) {
        'download_failed' || 'network' =>
          'No he podido descargar la actualización. Comprueba que tienes internet e inténtalo otra vez.',
        'install_canceled' || 'update_canceled' =>
          'La instalación se canceló. Si quieres, vuelve a pedirla.',
        'up_to_date' => 'Ya tienes la última versión.',
        'signin_needed' => 'Hay que volver a iniciar sesión con Google. Pide ayuda a un familiar.',
        _ => 'No se ha podido instalar la actualización. Pide ayuda a un familiar.',
      };

  /// Al abrir la app: si se estaba actualizando, dice cómo acabó. Solo avisa una vez.
  Future<void> announceUpdateIfDone() async {
    final from = await _appUpdate.startedFromBuild();
    if (from == 0) return;
    final now = await _appUpdate.currentBuild();
    await _appUpdate.clearStartedFrom();
    if (now > from) {
      await _say('La aplicación se ha actualizado. Ahora tienes la versión $now.', show: true);
    } else {
      await _say('La actualización no se completó. Sigues con la versión $now.', show: true);
    }
  }

  /// "Resetea los datos móviles": los apaga y los vuelve a encender para que el
  /// teléfono busque señal otra vez.
  ///
  /// Avisa **antes** de empezar (para que el usuario no toque el teléfono: el
  /// panel rápido se abre solo y se ve en pantalla) y **al terminar**. Funciona
  /// sin internet: el comando lo entiende el parser local.
  Future<void> _resetMobileData() async {
    _setState(VoiceCommandState.processing);
    try {
      await _say(
        'Voy a reiniciar los datos móviles. No toques ni apagues el teléfono: '
        'tarda unos segundos.',
        show: true,
      );

      final result = await _mobileData.reset();
      developer.log('Mobile data reset: $result', name: 'VoiceCommandProvider');
      if (result != MobileDataResetResult.ok && result != MobileDataResetResult.wasOff) {
        _note(VoiceOutcome.failed, result.name);
      }

      switch (result) {
        case MobileDataResetResult.ok:
          await _say('Listo. Los datos móviles se reiniciaron con éxito.', show: true);
          unawaited(_announceReconnection());
        case MobileDataResetResult.wasOff:
          await _say('Los datos móviles estaban apagados. Ya los he encendido.', show: true);
          unawaited(_announceReconnection());
        case MobileDataResetResult.serviceOff:
          await _say(
            'Para hacer esto necesito el permiso de accesibilidad. '
            'Pide a un familiar que lo active en Estado del teléfono.',
            show: true,
          );
        case MobileDataResetResult.leftOff:
          await _say(
            'Atención: los datos móviles se han quedado apagados. '
            'Enciéndelos desde la parte de arriba de la pantalla, o pide ayuda a un familiar.',
            show: true,
          );
        case MobileDataResetResult.busy:
          await _say('Ya lo estoy haciendo. Espera un momento.', show: true);
        case MobileDataResetResult.unsupported:
          await _say('Esto solo funciona en teléfonos Android.', show: true);
        case MobileDataResetResult.panelFailed:
        case MobileDataResetResult.tileNotFound:
        case MobileDataResetResult.toggleFailed:
        case MobileDataResetResult.unreadable:
        case MobileDataResetResult.timeout:
          await _say(
            'No he podido reiniciar los datos móviles. Pide ayuda a un familiar.',
            show: true,
          );
      }
    } finally {
      _setState(VoiceCommandState.idle);
    }
  }

  /// Tras reiniciar, la señal tarda unos segundos en volver: se comprueba la
  /// conexión y se avisa si ya hay internet (sin interrumpir si el usuario ya
  /// está usando otra cosa).
  Future<void> _announceReconnection() async {
    final connectivity = _connectivity;
    if (connectivity == null) return;
    for (var i = 0; i < 4; i++) {
      await Future.delayed(_reconnectionCheckEvery);
      if (await connectivity.check()) {
        if (!isBusy) await _say('Ya tienes internet.', show: true);
        return;
      }
    }
    if (!isBusy) {
      await _say('Todavía no hay señal. Puede tardar un poco más.', show: true);
    }
  }

  /// Hace la voz más lenta o más rápida un nivel, y lo dice **ya con la nueva
  /// velocidad** (así se oye cómo queda). Se detiene en el mínimo y el máximo.
  Future<void> _changeSpeechSpeed({required bool faster}) async {
    final current = _ttsService.speed;
    final target = (current + (faster ? TTSConfig.speedStep : -TTSConfig.speedStep))
        .clamp(TTSConfig.minSpeed, TTSConfig.maxSpeed)
        .toDouble();

    if ((target - current).abs() < 0.001) {
      await _say(
        faster ? 'La voz ya está a la velocidad máxima' : 'La voz ya está a la velocidad mínima',
        show: true,
      );
      return;
    }

    await _ttsService.setSpeed(target);
    final level = TTSConfig.speedLevel(target);
    await _say(
      '${faster ? 'Voz más rápida' : 'Voz más lenta'}. Velocidad $level de ${TTSConfig.speedLevels}',
      show: true,
    );
  }

  /// Cambia el volumen de la voz sin bajar de [HomeMenu.minVoiceVolume] y lo
  /// anuncia. [atLimitMessage] se dice si ya estaba en el límite.
  Future<void> _setVoiceVolume(double target, {String? atLimitMessage}) async {
    final clamped = target.clamp(HomeMenu.minVoiceVolume, 1.0).toDouble();
    final current = _ttsService.volume;
    if (atLimitMessage != null && (clamped - current).abs() < 0.001) {
      await _say(atLimitMessage, show: true);
      return;
    }
    await _ttsService.setVolume(clamped);
    final percentage = (clamped * 100).round();
    await _say('Volumen al $percentage por ciento', show: true);
  }

  /// Configura el callback de navegacion desde la screen
  void setNavigationCallback(void Function(Widget screen) callback) {
    _navigationCallback = callback;
  }

  /// Inicia el reconocimiento de voz
  ///
  /// - Solicita permiso de micrófono
  /// - Con internet: estado connecting → listening cuando ElevenLabs responde
  /// - Sin internet: avisa, o escucha con el motor del teléfono
  /// - Inicia timeout de 10s
  /// - Escucha stream de transcripción
  Future<void> startListening() async {
    developer.log('Starting voice recognition', name: 'VoiceCommandProvider');

    try {
      // Solicitar permiso de micrófono
      final micPermission = await Permission.microphone.request();

      if (!micPermission.isGranted) {
        developer.log('Microphone permission denied', name: 'VoiceCommandProvider');
        _handleError('Permiso de micrófono requerido. Por favor, actívalo en Configuración.');
        return;
      }

      _currentTranscript = '';
      _errorMessage = null;
      _attemptOnline = !isOffline;
      _attemptEngine = isOffline ? 'on_device' : 'elevenlabs';
      _attemptReleasedAt = null;

      // Sin internet: avisar (la primera vez) o usar el reconocimiento del teléfono
      if (isOffline) {
        await _startOffline();
        return;
      }

      // Con internet: conectar con ElevenLabs. Si tarda, la voz avisa de que la
      // app está trabajando para que el usuario no crea que hizo algo mal.
      _setState(VoiceCommandState.connecting);
      _connectingTimer?.cancel();
      _connectingTimer = Timer(_connectingNoticeDelay, () {
        if (_state == VoiceCommandState.connecting) {
          _ttsService.speak('Un momento, estoy conectando.');
        }
      });
      _sttService.onConnected = _onRecognizerReady;
      _listenTo(_sttService);
    } catch (e, stackTrace) {
      developer.log(
        'Failed to start listening',
        name: 'VoiceCommandProvider',
        error: e,
        stackTrace: stackTrace,
      );
      _handleError('No se pudo iniciar el reconocimiento de voz');
    }
  }

  /// Conecta con [recognizer] y reenvía lo que se va reconociendo
  void _listenTo(SpeechRecognizer recognizer) {
    _activeRecognizer = recognizer;
    _transcriptionSubscription = recognizer.startListening().listen(
      (transcript) {
        if (transcript.isEmpty) return;

        developer.log('Transcript received: $transcript', name: 'VoiceCommandProvider');

        // ElevenLabs avisa con onConnected; el motor del teléfono, con su primer texto
        if (_state == VoiceCommandState.connecting) _onRecognizerReady();

        _currentTranscript = transcript;
        _resetTimeout(); // Reset timeout en cada palabra
        _armSilenceTimer();
        notifyListeners();
      },
      onError: (Object error) {
        developer.log(
          'Error in transcription stream',
          name: 'VoiceCommandProvider',
          error: error,
        );
        if (error is SpeechUnavailableException) {
          _onRecognizerUnavailable(recognizer, detail: error.cause?.toString());
        } else {
          _handleError('Error en reconocimiento de voz');
        }
      },
      onDone: () {
        // El servidor cerró la conexión mientras el usuario hablaba y sin darle texto
        if (_state == VoiceCommandState.listening &&
            _currentTranscript.isEmpty &&
            identical(recognizer, _sttService)) {
          developer.log('Connection closed while listening', name: 'VoiceCommandProvider');
          _connectivity?.check();
          _abortListening('Se cortó la conexión. Inténtalo de nuevo.');
        }
      },
    );
  }

  /// La conexión y el micrófono están listos: ya se oye al usuario
  void _onRecognizerReady() {
    if (_state != VoiceCommandState.connecting) return;
    _connectingTimer?.cancel();
    // Si la voz estaba diciendo "un momento", callarla: el micrófono la captaría
    _ttsService.stop();
    _setState(VoiceCommandState.listening);
    _startTimeout();
  }

  /// ElevenLabs (o el motor del teléfono) no está disponible
  Future<void> _onRecognizerUnavailable(SpeechRecognizer recognizer, {String? detail}) async {
    final cloud = identical(recognizer, _sttService);
    _record(
      transcript: '',
      command: 'none',
      parsedBy: 'none',
      outcome: VoiceOutcome.failed,
      reason: _withDetail(cloud ? 'stt_unavailable' : 'on_device_unavailable', detail),
      online: false,
      engine: cloud ? 'elevenlabs' : 'on_device',
    );
    await _closeRecognizer();
    if (identical(recognizer, _sttService)) {
      // Fallo de red: el botón pasa a naranja y se avisa de la alternativa
      _connectivity?.reportOffline();
      _offlineNoticeGiven = false;
      await _announceOffline();
    } else {
      _abortListening(
        _missingSpanishPack(detail)
            ? _offlineNoSpanish
            : 'No puedo entenderte sin internet. Usa los botones con números.',
      );
    }
  }

  /// El motivo y, si se sabe, el detalle del fallo (recortado): "on_device_unavailable:error_language_unavailable"
  static String _withDetail(String reason, String? detail) {
    if (detail == null || detail.isEmpty) return reason;
    final short = detail.length > 50 ? detail.substring(0, 50) : detail;
    return '$reason:$short';
  }

  /// ¿Falta el paquete de español para reconocer sin internet?
  static bool _missingSpanishPack(String? detail) =>
      detail != null && (detail.contains('language') || detail.contains('no_spanish_locale'));

  static const _offlineNoSpanish =
      'Para hablarme sin internet falta el español en este teléfono. '
      'Pídele ayuda a tu familiar. Mientras tanto, usa los botones con números.';

  /// Sin internet: se escucha enseguida con el motor del teléfono (frases
  /// sencillas). Antes, la primera pulsación solo explicaba que no había
  /// internet y obligaba a pulsar otra vez; el botón naranja ya lo indica.
  /// Si el teléfono no puede escuchar, se recuerdan los botones.
  Future<void> _startOffline() async {
    final onDevice = _onDeviceService;
    final onDeviceReady = onDevice != null && await onDevice.isAvailable();

    if (!onDeviceReady) {
      _record(
        transcript: '',
        command: 'none',
        parsedBy: 'none',
        outcome: VoiceOutcome.failed,
        reason: _withDetail('offline_no_voice', onDevice?.lastFailure),
        online: false,
        engine: 'on_device',
      );
      final first = !_offlineNoticeGiven;
      _offlineNoticeGiven = true;
      _setState(VoiceCommandState.processing);
      await _ttsService.speak(
        _missingSpanishPack(onDevice?.lastFailure)
            ? _offlineNoSpanish
            : first
                ? _offlineNoticeNoVoice
                : 'Sin internet. Usa los botones con números.',
      );
      _setState(VoiceCommandState.idle);
      return;
    }

    _offlineNoticeGiven = true;
    _setState(VoiceCommandState.listening);
    _startTimeout();
    _listenTo(onDevice);
  }

  Future<void> _announceOffline() async {
    _offlineNoticeGiven = true;
    final onDevice = _onDeviceService;
    final onDeviceReady = onDevice != null && await onDevice.isAvailable();
    _setState(VoiceCommandState.processing);
    await _ttsService.speak(onDeviceReady ? _offlineNoticeWithVoice : _offlineNoticeNoVoice);
    _setState(VoiceCommandState.idle);
  }

  static const _offlineNoticeWithVoice =
      'No hay internet. Aun así puedes hablarme con frases sencillas, '
      'como: qué hora es, o sube el volumen. También puedes usar los botones con números.';

  static const _offlineNoticeNoVoice =
      'No hay internet y ahora no puedo escucharte. Usa los botones con números.';

  /// Cancela la escucha en curso diciendo [message] (sin tratarlo como error técnico)
  Future<void> _abortListening(String message) async {
    await _closeRecognizer();
    _setState(VoiceCommandState.processing);
    await _ttsService.speak(message);
    _setState(VoiceCommandState.idle);
  }

  Future<void> _closeRecognizer() async {
    _endHandsFree();
    _cancelTimeout();
    _connectingTimer?.cancel();
    _connectingTimer = null;
    await _transcriptionSubscription?.cancel();
    _transcriptionSubscription = null;
    await _activeRecognizer?.stopListening();
    _activeRecognizer = null;
    _currentTranscript = '';
  }

  void _onConnectivityChanged() {
    if (!isOffline) _offlineNoticeGiven = false;
    notifyListeners();
  }

  /// Detiene el reconocimiento de voz
  Future<void> stopListening() async {
    developer.log('Stopping listening', name: 'VoiceCommandProvider');
    _endHandsFree();

    // El usuario soltó el botón mientras se conectaba: se cancela sin decir nada
    if (_state == VoiceCommandState.connecting) {
      await _closeRecognizer();
      _setState(VoiceCommandState.idle);
      return;
    }

    _cancelTimeout();
    _attemptReleasedAt = DateTime.now();

    // Cambiar INMEDIATAMENTE a estado de espera para feedback visual
    _setState(VoiceCommandState.waitingTranscription);

    final recognizer = _activeRecognizer ?? _sttService;
    _attemptEngine = identical(recognizer, _sttService) ? 'elevenlabs' : 'on_device';

    // Enviar commit ANTES de cerrar el stream
    await recognizer.stopListening();

    // Esperar a recibir transcripciones finales ANTES de cancelar la suscripción.
    // El motor del teléfono entrega el resultado enseguida.
    developer.log('Waiting for final transcriptions', name: 'VoiceCommandProvider');
    await Future.delayed(identical(recognizer, _sttService) ? _finalWaitCloud : _finalWaitLocal);

    // AHORA sí cerrar el stream
    await _transcriptionSubscription?.cancel();
    _transcriptionSubscription = null;
    _activeRecognizer = null;

    // Si recibimos una transcripción, procesarla
    if (_currentTranscript.isNotEmpty && _state == VoiceCommandState.waitingTranscription) {
      developer.log('Processing transcript: $_currentTranscript', name: 'VoiceCommandProvider');
      await _processTranscript(_currentTranscript);
    } else if (_currentTranscript.isEmpty) {
      developer.log('No transcription received', name: 'VoiceCommandProvider');
      _record(
        transcript: '',
        command: 'none',
        parsedBy: 'none',
        outcome: VoiceOutcome.notUnderstood,
        reason: 'no_transcript',
      );
      _setState(VoiceCommandState.idle);
    } else if (_state == VoiceCommandState.waitingTranscription) {
      _setState(VoiceCommandState.idle);
    }

    developer.log('Listening stopped', name: 'VoiceCommandProvider');
  }

  /// Cancela el reconocimiento de voz y anuncia
  Future<void> cancelListening() async {
    developer.log('User cancelled listening', name: 'VoiceCommandProvider');

    await stopListening();
    await _ttsService.speak('Cancelado');

    _currentTranscript = '';
    _setState(VoiceCommandState.idle);
  }

  /// Procesa la transcripción y ejecuta el comando
  ///
  /// Flujo de parsing híbrido:
  /// 1. Parser local de keywords (rápido, <50ms)
  /// 2. Si unknown, intentar LLM fallback (<3s timeout)
  /// Para las pruebas: procesa una frase como si se acabara de decir
  @visibleForTesting
  Future<void> processTranscriptForTesting(String transcript) => _processTranscript(transcript);

  Future<void> _processTranscript(String transcript) async {
    developer.log(
      'Processing transcript: $transcript',
      name: 'VoiceCommandProvider',
    );

    _cancelTimeout();

    _setState(VoiceCommandState.processing);
    _attemptParsedBy = 'local';
    _attemptOutcome = VoiceOutcome.success;
    _attemptReason = null;

    try {
      // Si se acaba de preguntar "¿qué quieres buscar?", esta frase ES la búsqueda
      // (salvo que sea solo "cancelar"): no se interpreta como otro comando.
      final pending = _takePendingSearch();
      if (pending != null && !NLPParser.isCancelOnly(transcript)) {
        final query = NLPParser.cleanSearchQuery(transcript);
        final searchCommand = VoiceCommand.now(
          type: CommandType.searchOnApp,
          originalText: transcript,
          parameters: {'app': pending.id, 'query': query},
        );
        _lastCommand = searchCommand;
        await _executeCommand(searchCommand);
        _record(transcript: transcript, command: searchCommand.type.name);
        _setState(VoiceCommandState.idle);
        return;
      }
      if (pending != null) {
        await _ttsService.speak('De acuerdo, no busco nada.');
        _record(transcript: transcript, command: 'cancel');
        _setState(VoiceCommandState.idle);
        return;
      }

      // Paso 1: Parser local de keywords (rápido, <50ms)
      var command = NLPParser.parse(transcript);

      developer.log(
        'Local parser result: ${command.type}',
        name: 'VoiceCommandProvider',
      );

      // Paso 2: Si unknown, intentar LLM fallback (si está disponible)
      if (command.type == CommandType.unknown && _llmParserService != null && !isOffline) {
        developer.log(
          'Local parser returned unknown, trying LLM fallback',
          name: 'VoiceCommandProvider',
        );

        final llmCommand = await _llmParserService!.parse(transcript);
        if (llmCommand != null && llmCommand.type != CommandType.unknown) {
          command = llmCommand;
          _attemptParsedBy = 'llm';
          developer.log(
            'LLM parsed command: ${command.type} with params: ${command.parameters}',
            name: 'VoiceCommandProvider',
          );
        } else {
          developer.log(
            'LLM also returned unknown or null',
            name: 'VoiceCommandProvider',
          );
        }
      }

      _lastCommand = command;

      // Ejecutar comando
      await _executeCommand(command);
      _record(transcript: transcript, command: command.type.name);

      _setState(VoiceCommandState.idle);
    } catch (e, stackTrace) {
      _record(
        transcript: transcript,
        command: _lastCommand?.type.name ?? 'unknown',
        outcome: VoiceOutcome.failed,
        reason: 'exception',
      );
      developer.log(
        'Error processing command',
        name: 'VoiceCommandProvider',
        error: e,
        stackTrace: stackTrace,
      );
      _handleError('Error ejecutando comando');
    }
  }

  /// Ejecuta el comando reconocido
  Future<void> _executeCommand(VoiceCommand command) async {
    developer.log(
      'Executing command: ${command.type}',
      name: 'VoiceCommandProvider',
    );

    switch (command.type) {
      case CommandType.requestHelp:
        // Reproducir tutorial directamente
        await _playTutorial();
        developer.log(
          'Playing tutorial as help response',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.shareScreen:
        await _ttsService.speak('Abriendo control remoto para compartir pantalla');

        // Navegar a RemoteControlHostScreen usando callback
        if (_navigationCallback != null) {
          _navigationCallback!(const RemoteControlHostScreen());
          developer.log(
            'Navigating to RemoteControlHostScreen for screen sharing',
            name: 'VoiceCommandProvider',
          );
        } else {
          developer.log(
            'Navigation callback not set',
            name: 'VoiceCommandProvider',
          );
        }
        _resetUnknownCounter();
        break;

      case CommandType.openImageReader:
        await _ttsService.speak(
          'Abriendo tus fotos. Quédate en una foto y te la leeré.',
        );
        if (_navigationCallback != null) {
          _navigationCallback!(const ImageReaderScreen());
          developer.log(
            'Navigating to ImageReaderScreen',
            name: 'VoiceCommandProvider',
          );
        } else {
          developer.log(
            'Navigation callback not set',
            name: 'VoiceCommandProvider',
          );
        }
        _resetUnknownCounter();
        break;

      case CommandType.readHealthDocument:
        await _openHealthReader(HealthSubject.document);
        _resetUnknownCounter();
        break;

      case CommandType.readMedicine:
        await _openHealthReader(HealthSubject.medicine);
        _resetUnknownCounter();
        break;

      case CommandType.openHealthPhotos:
        await _say('Abriendo tus fotos de salud. Quédate en una foto y te la leeré.');
        _navigate(ImageReaderScreen(
          title: 'Mis fotos de salud',
          emptyMessage: 'Todavía no has guardado fotos de salud. Para guardar una, '
              'toca Guardar después de leerla.',
          galleryService: PhotoManagerGalleryService(albumNames: HealthAlbum.allNames),
          readerService: ImageReaderService(
            client: LLMClientFactory.create(LLMUse.imageReading),
            systemPrompt: ImageReaderPrompt.system + HealthReaderPrompt.galleryAddendum,
          ),
        ));
        _resetUnknownCounter();
        break;

      case CommandType.openWhatsApp:
        var contactName = command.parameters?['contact'] as String?;
        // Mensaje ya escrito en el chat (p. ej. el código de Compartir pantalla)
        final prefilled = command.parameters?['message'] as String?;

        // La orden no trae un nombre que se entienda ("Averéchate de Beatriz Ferrer en
        // WhatsApp"): se mira si algún contacto suena como algo de la frase. Solo si
        // ya hay permiso de contactos: "abre WhatsApp" no debe pedirlo.
        if (contactName == null || contactName.isEmpty) {
          contactName = await _contactNamedIn(command.originalText);
        }

        if (contactName == null || contactName.isEmpty) {
          // Si la última vez quedó un filtro puesto (un fallo a mitad), se arregla al abrirlo
          if (await _unreadChats.filterNeedsReset()) {
            await _openWhatsAppAll();
          } else {
            await _ttsService.speak('Abriendo WhatsApp');
            await _runWhatsApp(_whatsAppService.openWhatsApp);
          }
        } else {
          final contact = _contactsProvider?.findByName(contactName);
          if (contact != null) {
            await _ttsService.speak(_openingChatPhrase(contact.name, prefilled));
            developer.log(
              'Opening WhatsApp chat for contact: ${contact.name}',
              name: 'VoiceCommandProvider',
            );
            final opened = await _runWhatsApp(
              () => _whatsAppService.openChatByPhone(contact.phoneNumber, text: prefilled),
            );
            if (opened) {
              // Sube al principio de los recientes
              await _contactsProvider?.recordChatOpened(
                id: contact.id,
                name: contact.name,
                phoneNumber: contact.phoneNumber,
              );
            }
          } else {
            // No está entre los recientes: buscar en toda la agenda del teléfono
            await _openFromDeviceContacts(contactName, message: prefilled, sentence: command.originalText);
          }
        }
        _resetUnknownCounter();
        break;

      case CommandType.sendSessionCode:
        await _sendSessionCode(command.parameters?['contact'] as String?);
        _resetUnknownCounter();
        break;

      case CommandType.repeatSessionCode:
        final spoken = _sessionCode?.call();
        if (spoken == null) {
          _note(VoiceOutcome.failed, 'no_session');
          await _say('Todavía no hay un código. Entra en Compartir pantalla primero.', show: true);
        } else {
          // Lo mismo que el botón "Repetir código en altavoz"
          await _ttsService.speak(RemoteSupportConfig.spokenCode(spoken));
        }
        _resetUnknownCounter();
        break;

      case CommandType.endShareSession:
        final end = _endShareSession;
        if (_sessionCode?.call() == null || end == null) {
          await _say('No estás compartiendo la pantalla.', show: true);
        } else {
          await end();
          await _say('Has dejado de compartir tu pantalla.', show: true);
        }
        _resetUnknownCounter();
        break;

      case CommandType.openWhatsAppContacts:
        await _ttsService.speak('Abriendo tus contactos de WhatsApp');
        if (_navigationCallback != null) {
          _navigationCallback!(const WhatsAppScreen());
        } else {
          developer.log(
            'Navigation callback not set',
            name: 'VoiceCommandProvider',
          );
        }
        _resetUnknownCounter();
        break;

      case CommandType.toggleContrast:
        _themeProvider.toggleContrast();
        final newMode = _themeProvider.isHighContrast
            ? 'alto contraste'
            : 'contraste normal';
        await _say('Cambiando a $newMode', show: true);
        developer.log(
          'Theme toggled to: ${_themeProvider.currentMode}',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.adjustVolumeUp:
        await _setVoiceVolume(
          _ttsService.volume + 0.1,
          atLimitMessage: 'La voz ya está al máximo',
        );
        _resetUnknownCounter();
        break;

      case CommandType.adjustVolumeDown:
        await _setVoiceVolume(
          _ttsService.volume - 0.1,
          atLimitMessage: 'La voz ya está al mínimo, 10 por ciento',
        );
        _resetUnknownCounter();
        break;

      case CommandType.setVolumeMax:
        await _ttsService.setVolume(1.0);
        await _say('Volumen al máximo', show: true);
        _resetUnknownCounter();
        break;

      case CommandType.setVolumeMin:
        // No se silencia del todo: sin voz, el usuario no oiría ningún aviso
        await _ttsService.setVolume(HomeMenu.minVoiceVolume);
        await _say(
          'Voz al mínimo, 10 por ciento. Así sigues oyendo mis avisos.',
          show: true,
        );
        _resetUnknownCounter();
        break;

      case CommandType.decreaseSpeechSpeed:
        await _changeSpeechSpeed(faster: false);
        _resetUnknownCounter();
        break;

      case CommandType.increaseSpeechSpeed:
        await _changeSpeechSpeed(faster: true);
        _resetUnknownCounter();
        break;

      case CommandType.setVolumePercentage:
        final percentage = command.parameters?['percentage'] as int?;
        if (percentage == null) {
          developer.log(
            'setVolumePercentage without percentage parameter',
            name: 'VoiceCommandProvider',
          );
          await _ttsService.speak('Error al ajustar el volumen');
          break;
        }
        if (percentage < HomeMenu.minVoiceVolume * 100) {
          await _ttsService.setVolume(HomeMenu.minVoiceVolume);
          await _say(
            'Pongo la voz al 10 por ciento. No bajo más para que sigas oyendo mis avisos.',
            show: true,
          );
        } else {
          await _setVoiceVolume(percentage / 100.0);
        }
        _resetUnknownCounter();
        break;

      case CommandType.playTutorial:
        await _playTutorial();
        developer.log(
          'Playing tutorial',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.listCommands:
        await _listAvailableCommands();
        developer.log(
          'Listing command categories intro',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.listAllCommands:
        await _listAllCommands();
        developer.log(
          'Listing all commands (full list)',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.listCategoryAssistance:
        await _listCategoryAssistance();
        developer.log(
          'Listing assistance category commands',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.listCategoryWhatsapp:
        await _listCategoryWhatsapp();
        developer.log(
          'Listing WhatsApp category commands',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.listCategoryVolume:
        await _listCategoryVolume();
        developer.log(
          'Listing volume category commands',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.listCategoryInfo:
        await _listCategoryInfo();
        developer.log(
          'Listing info category commands',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.listCategorySettings:
        await _listCategorySettings();
        developer.log(
          'Listing settings category commands',
          name: 'VoiceCommandProvider',
        );
        _resetUnknownCounter();
        break;

      case CommandType.listCategoryHealth:
        await _listCategory('Salud');
        _resetUnknownCounter();
        break;

      // Comandos de Sistema (NUEVO)
      case CommandType.getTime:
        try {
          final time = await _systemInfoService.getTime();
          await _say('Son las $time', show: true);
          developer.log('Time announced: $time', name: 'VoiceCommandProvider');
          _resetUnknownCounter();
        } catch (e) {
          developer.log(
            'Failed to get time',
            name: 'VoiceCommandProvider',
            error: e,
          );
          await _ttsService.speak('No pude obtener la hora');
        }
        break;

      case CommandType.getDate:
        try {
          final date = await _systemInfoService.getDate();
          await _say('Hoy es $date', show: true);
          developer.log('Date announced: $date', name: 'VoiceCommandProvider');
          _resetUnknownCounter();
        } catch (e) {
          developer.log(
            'Failed to get date',
            name: 'VoiceCommandProvider',
            error: e,
          );
          await _ttsService.speak('No pude obtener la fecha');
        }
        break;

      case CommandType.searchOnApp:
        await _searchOnApp(command.parameters);
        _resetUnknownCounter();
        break;

      case CommandType.startTheDay:
        await _startTheDay();
        _resetUnknownCounter();
        break;

      case CommandType.resetMobileData:
        await _resetMobileData();
        _resetUnknownCounter();
        break;

      case CommandType.openMenuOption:
        await _openMenuOption(command.parameters);
        _resetUnknownCounter();
        break;

      case CommandType.whatsAppUnread:
        await _whatsAppUnread();
        _resetUnknownCounter();
        break;

      case CommandType.openWhatsAppAll:
        await _openWhatsAppAll();
        _resetUnknownCounter();
        break;

      case CommandType.checkAppUpdate:
        await _checkAppUpdate();
        _resetUnknownCounter();
        break;

      case CommandType.installAppUpdate:
        await _installAppUpdate();
        _resetUnknownCounter();
        break;

      case CommandType.getBatteryLevel:
        try {
          final level = await _systemInfoService.getBatteryLevel();
          await _say('Tienes $level por ciento de batería', show: true);
          developer.log(
            'Battery level: $level%',
            name: 'VoiceCommandProvider',
          );
          _resetUnknownCounter();
        } catch (e) {
          developer.log(
            'Failed to get battery level',
            name: 'VoiceCommandProvider',
            error: e,
          );
          await _ttsService.speak('No pude obtener el nivel de batería');
        }
        break;

      // Respuestas Sociales (LIMITADO - NUEVO)
      case CommandType.thankYou:
        await _ttsService.speak('De nada, para eso estoy');
        developer.log('User said thanks', name: 'VoiceCommandProvider');
        _resetUnknownCounter();
        break;

      case CommandType.goodbye:
        await _ttsService.speak('Hasta luego');
        developer.log('User said goodbye', name: 'VoiceCommandProvider');
        _resetUnknownCounter();
        break;

      // Conversación Rechazada (NUEVO)
      case CommandType.conversationRejected:
        _note(VoiceOutcome.notUnderstood, 'conversation_rejected');

        await _ttsService.speak(
          'Hola. No puedo mantener conversaciones, pero puedo ayudarte. '
          'Si quieres que te ponga al día, di: ponme al día. '
          'O di "comandos disponibles" para escuchar qué puedo hacer.',
        );
        developer.log(
          'Conversation attempt rejected',
          name: 'VoiceCommandProvider',
        );
        _incrementUnknownCounter();

        break;

      case CommandType.cancel:
        await _ttsService.speak('Cancelado');
        _resetUnknownCounter();
        break;

      case CommandType.unknown:
        // No es una orden conocida, pero nombra con claridad a un contacto ("A ver, me
        // llamo de Julia Dos"): lo más probable es que quiera su chat
        final named = await _contactClearlyNamedIn(command.originalText);
        if (named != null) {
          _note(VoiceOutcome.success, 'contact_in_sentence');
          await _executeCommand(VoiceCommand.now(
            type: CommandType.openWhatsApp,
            originalText: command.originalText,
            parameters: {'contact': named},
          ));
          _resetUnknownCounter();
          break;
        }
        _note(VoiceOutcome.notUnderstood, 'unknown');

        _incrementUnknownCounter();


        if (_consecutiveUnknownCommands >= _maxUnknownBeforeHelp) {
          // Ayuda proactiva después de 3 fallos
          await _ttsService.speak(
            'No he podido entender tus últimos comandos. '
            'Voy a reproducir la lista de comandos disponibles.',
          );
          await _listAvailableCommands();
          _resetUnknownCounter();
        } else {
          await _ttsService.speak('No entendí el comando. Intenta de nuevo.');
        }

        developer.log(
          'Unknown command: ${command.originalText} (count: $_consecutiveUnknownCommands)',
          name: 'VoiceCommandProvider',
        );
        break;
    }
  }

  /// Reproduce el tutorial de uso de la app (explica el menú numerado)
  Future<void> _playTutorial() async {
    final tutorial = 'Bienvenido. Esta aplicación te ayuda a usar el teléfono. '
        'En la pantalla principal hay ${HomeMenu.categories.length} opciones '
        'con números grandes: ${HomeMenu.spokenOverview} '
        'Toca una opción para ver lo que tiene dentro. '
        'Por ejemplo, para leer tus fotos, '
        '${HomeMenu.pathTo(CommandType.openImageReader)}. '
        'Para volver, toca el botón Volver, arriba de la pantalla. '
        'También puedes hablarme: mantén presionado el botón de abajo, '
        'di lo que necesitas y suelta. Por ejemplo: qué hora es. '
        'Y para moverte por el menú sin mirar la pantalla, di abre la opción y los números: '
        'por ejemplo, abre la opción 4, 1. '
        'Para saber qué puedes decirme, '
        '${HomeMenu.pathTo(CommandType.listCommands)}.';

    await _ttsService.speak(tutorial);
  }

  /// Opciones del menú y cómo escuchar sus comandos de voz (intro corto)
  Future<void> _listAvailableCommands() async {
    final intro = 'El menú tiene ${HomeMenu.categories.length} opciones: '
        '${HomeMenu.spokenOverview} '
        'Para escuchar lo que puedes decirme en una opción, di "comandos de" '
        'y su nombre. Por ejemplo: comandos de asistencia. '
        'O di "todos los comandos" para escuchar la lista completa.';

    await _ttsService.speak(intro);
  }

  /// Lista TODOS los comandos de voz, por opción del menú
  Future<void> _listAllCommands() async {
    final text = [
      'Lista completa de comandos.',
      for (final category in HomeMenu.categories)
        HomeMenu.spokenVoiceCommands(category),
      'Para moverte por el menú sin verlo, di "abre la opción" y los números, '
          'por ejemplo "abre la opción 4, 1".',
      'Además, puedes decir: "cancelar", "gracias" o "adiós".',
    ].join(' ');

    await _ttsService.speak(text);
  }

  Future<void> _listCategory(String label) async {
    final category = HomeMenu.categories.firstWhere((c) => c.label == label);
    await _ttsService.speak(HomeMenu.spokenVoiceCommands(category));
  }

  Future<void> _listCategoryAssistance() => _listCategory('Asistencia');

  Future<void> _listCategoryWhatsapp() => _listCategory('WhatsApp');

  /// "Volumen" y "Ajustes" están ahora dentro de Configuración
  Future<void> _listCategoryVolume() => _listCategory('Configuración');

  Future<void> _listCategoryInfo() => _listCategory('Información');

  Future<void> _listCategorySettings() => _listCategory('Configuración');

  /// Inicia el timer de timeout (10 segundos)
  void _startTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(_timeoutDuration, () {
      developer.log('Voice command timeout', name: 'VoiceCommandProvider');
      _handleTimeout();
    });
  }

  /// Resetea el timer de timeout (llamado en cada palabra)
  void _resetTimeout() {
    _startTimeout();
  }

  /// Cancela el timer de timeout
  void _cancelTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  /// Maneja el timeout de 10 segundos
  Future<void> _handleTimeout() async {
    developer.log('Handling timeout', name: 'VoiceCommandProvider');

    // Escuchando sin pulsar y no se oyó nada: se dice, en vez de "tiempo agotado"
    if (_handsFree && _currentTranscript.isEmpty) {
      _endHandsFree();
      await _abortListening('No te he oído. Inténtalo de nuevo.');
      return;
    }

    await stopListening();
    await _ttsService.speak('Tiempo agotado');

    _currentTranscript = '';
    _setState(VoiceCommandState.idle);
  }

  /// Incrementa el contador de comandos unknown
  void _incrementUnknownCounter() {
    _consecutiveUnknownCommands++;
    developer.log(
      'Unknown counter: $_consecutiveUnknownCommands/$_maxUnknownBeforeHelp',
      name: 'VoiceCommandProvider',
    );
  }

  /// Resetea el contador de comandos unknown
  void _resetUnknownCounter() {
    if (_consecutiveUnknownCommands > 0) {
      developer.log(
        'Resetting unknown counter from $_consecutiveUnknownCommands to 0',
        name: 'VoiceCommandProvider',
      );
      _consecutiveUnknownCommands = 0;
    }
  }

  /// Maneja errores durante el reconocimiento
  void _handleError(String message) {
    _errorMessage = message;
    _setState(VoiceCommandState.error);

    _cancelTimeout();
    _transcriptionSubscription?.cancel();
    _transcriptionSubscription = null;

    // Anunciar error via TTS
    _ttsService.speak(message);
  }

  /// Cambia el estado y notifica listeners
  void _setState(VoiceCommandState newState) {
    _state = newState;
    notifyListeners();
  }

  /// Limpia recursos
  @override
  void dispose() {
    developer.log('Disposing VoiceCommandProvider', name: 'VoiceCommandProvider');

    _cancelTimeout();
    _connectingTimer?.cancel();
    _connectivity?.removeListener(_onConnectivityChanged);
    _transcriptionSubscription?.cancel();
    _llmParserService?.dispose();

    super.dispose();
  }
}
