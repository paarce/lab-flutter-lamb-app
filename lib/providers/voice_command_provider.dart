import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../errors/app_error.dart';
import '../models/command.dart';
import '../models/home_menu.dart';
import '../screens/image_reader_screen.dart';
import '../screens/contact_search_screen.dart';
import '../screens/remote_control_host_screen.dart';
import '../screens/whatsapp_screen.dart';
import '../services/elevenlabs_service.dart';
import '../services/llm_parser_service.dart';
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
  final WhatsAppService _whatsAppService;

  /// Chats recientes de WhatsApp (los 8 últimos abiertos desde la app)
  final ContactsProvider? _contactsProvider;

  /// Agenda del teléfono: "chat de María" busca aquí si no está en los recientes
  final DeviceContactsProvider? _deviceContactsProvider;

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
  static const _timeoutDuration = Duration(seconds: 10);

  VoiceCommandProvider({
    required ElevenLabsService sttService,
    required TTSService ttsService,
    required ThemeProvider themeProvider,
    required SystemInfoService systemInfoService,
    LLMParserService? llmParserService,
    WhatsAppService? whatsAppService,
    ContactsProvider? contactsProvider,
    DeviceContactsProvider? deviceContactsProvider,
  })  : _sttService = sttService,
        _ttsService = ttsService,
        _themeProvider = themeProvider,
        _systemInfoService = systemInfoService,
        _llmParserService = llmParserService,
        _whatsAppService = whatsAppService ?? WhatsAppService(),
        _contactsProvider = contactsProvider,
        _deviceContactsProvider = deviceContactsProvider;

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
  /// - Sin resultados → lo dice y lo deja visible.
  /// - Sin permiso → lo explica y lleva a "Mis contactos", que lo pide.
  Future<void> _openFromDeviceContacts(String name) async {
    final device = _deviceContactsProvider;
    if (device == null) {
      await _say('No encontré a $name.', show: true);
      return;
    }

    await device.ensureLoaded();
    if (!device.hasAccess) {
      await _ttsService.speak(
        'Para buscar a $name necesito ver tus contactos. '
        'Te llevo a Mis contactos para dar el permiso.',
      );
      _navigate(const WhatsAppScreen());
      return;
    }

    final matches = device.search(name);
    developer.log(
      'Device contacts matching "$name": ${matches.length}',
      name: 'VoiceCommandProvider',
    );

    if (matches.isEmpty) {
      await _say('No encontré a $name en tus contactos.', show: true);
      return;
    }

    final only = matches.length == 1 ? matches.first : null;
    final phone = only?.autoPhone;
    if (only != null && phone != null) {
      await _ttsService.speak('Abriendo chat de ${only.name}');
      final opened = await _runWhatsApp(
        () => _whatsAppService.openChatByPhone(phone.international),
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

    await _ttsService.speak(
      only != null
          ? '${only.name} tiene varios números. Elige cuál usar.'
          : 'Encontré ${matches.length} contactos. Elige uno.',
    );
    _navigate(ContactSearchScreen(initialQuery: name));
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
  /// - Cambia estado a listening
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

      _setState(VoiceCommandState.listening);
      _currentTranscript = '';
      _errorMessage = null;
      notifyListeners();

      // Anunciar inicio con TTS

      // Iniciar timeout
      _startTimeout();

      // Escuchar transcripción en tiempo real
      final stream = _sttService.startListening();
      _transcriptionSubscription = stream.listen(
        (transcript) {
          if (transcript.isEmpty) return;

          developer.log('Transcript received: $transcript', name: 'VoiceCommandProvider');

          _currentTranscript = transcript;
          _resetTimeout(); // Reset timeout en cada palabra
          notifyListeners();

          // TODO: Heurística desactivada temporalmente para testing
          // El usuario debe soltar el botón para procesar el comando
          // final wordCount = transcript.trim().split(RegExp(r'\s+')).length;
          // if (wordCount >= 3) {
          //   _processTranscript(transcript);
          // }
        },
        onError: (error) {
          developer.log(
            'Error in transcription stream',
            name: 'VoiceCommandProvider',
            error: error,
          );
          _handleError('Error en reconocimiento de voz');
        },
      );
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

  /// Detiene el reconocimiento de voz
  Future<void> stopListening() async {
    developer.log('Stopping listening', name: 'VoiceCommandProvider');

    _cancelTimeout();

    // Cambiar INMEDIATAMENTE a estado de espera para feedback visual
    _setState(VoiceCommandState.waitingTranscription);

    // Enviar commit ANTES de cerrar el stream
    await _sttService.stopListening();

    // Esperar 3 segundos para recibir transcripciones finales
    // ANTES de cancelar la suscripción
    developer.log('Waiting for final transcriptions', name: 'VoiceCommandProvider');
    await Future.delayed(const Duration(seconds: 3));

    // AHORA sí cerrar el stream
    await _transcriptionSubscription?.cancel();
    _transcriptionSubscription = null;

    // Si recibimos una transcripción, procesarla
    if (_currentTranscript.isNotEmpty && _state == VoiceCommandState.waitingTranscription) {
      developer.log('Processing transcript: $_currentTranscript', name: 'VoiceCommandProvider');
      await _processTranscript(_currentTranscript);
    } else if (_currentTranscript.isEmpty) {
      developer.log('No transcription received', name: 'VoiceCommandProvider');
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
  Future<void> _processTranscript(String transcript) async {
    developer.log(
      'Processing transcript: $transcript',
      name: 'VoiceCommandProvider',
    );

    _cancelTimeout();

    _setState(VoiceCommandState.processing);

    try {
      // Paso 1: Parser local de keywords (rápido, <50ms)
      var command = NLPParser.parse(transcript);

      developer.log(
        'Local parser result: ${command.type}',
        name: 'VoiceCommandProvider',
      );

      // Paso 2: Si unknown, intentar LLM fallback (si está disponible)
      if (command.type == CommandType.unknown && _llmParserService != null) {
        developer.log(
          'Local parser returned unknown, trying LLM fallback',
          name: 'VoiceCommandProvider',
        );

        final llmCommand = await _llmParserService!.parse(transcript);
        if (llmCommand != null && llmCommand.type != CommandType.unknown) {
          command = llmCommand;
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

      _setState(VoiceCommandState.idle);
    } catch (e, stackTrace) {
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

      case CommandType.openWhatsApp:
        final contactName = command.parameters?['contact'] as String?;

        if (contactName == null || contactName.isEmpty) {
          await _ttsService.speak('Abriendo WhatsApp');
          await _runWhatsApp(_whatsAppService.openWhatsApp);
        } else {
          final contact = _contactsProvider?.findByName(contactName);
          if (contact != null) {
            await _ttsService.speak('Abriendo chat de ${contact.name}');
            developer.log(
              'Opening WhatsApp chat for contact: ${contact.name}',
              name: 'VoiceCommandProvider',
            );
            final opened = await _runWhatsApp(
              () => _whatsAppService.openChatByPhone(contact.phoneNumber),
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
            await _openFromDeviceContacts(contactName);
          }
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

        await _ttsService.speak(
          'Hola. No puedo mantener conversaciones, pero puedo ayudarte con comandos. '
          'Di "comandos disponibles" para escuchar qué puedo hacer.',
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
    _transcriptionSubscription?.cancel();
    _llmParserService?.dispose();

    super.dispose();
  }
}
