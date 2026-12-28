import 'dart:io' show Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'models/contact.dart';
import 'providers/contacts_provider.dart';
import 'providers/device_contacts_provider.dart';
import 'providers/phone_status_provider.dart';
import 'providers/remote_control_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/voice_command_provider.dart';
import 'screens/home_screen.dart';
import 'services/contact_storage_service.dart';
import 'services/device_contacts_service.dart';
import 'services/phone_status_service.dart';
import 'services/connectivity_service.dart';
import 'services/elevenlabs_service.dart';
import 'services/on_device_speech_service.dart';
import 'services/voice_command_log.dart';
import 'firebase_options.dart';
import 'services/firebase_signaling_service.dart';
import 'services/error_handler_service.dart';
import 'services/llm_parser_service.dart';
import 'services/logger_service.dart';
import 'services/system_info_service.dart';
import 'services/tts/tts_factory.dart';
import 'services/tts/tts_service.dart';
import 'services/whatsapp_service.dart';
import 'services/usage_analytics.dart';
import 'widgets/sharing_banner.dart';

/// Entry point de la aplicación
/// Inicializa Firebase, Hive y Provider antes de ejecutar la app
void main() async {
  // Asegurar que los bindings estén inicializados antes de usar plugins
  WidgetsFlutterBinding.ensureInitialized();

  var firebaseReady = false;
  try {
    // Inicializar Firebase usando configuración desde secrets
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    firebaseReady = true;
    debugPrint('[Firebase] Inicializado correctamente');
  } on FirebaseException catch (e) {
    if (e.code == 'duplicate-app') {
      // Android inicia la app por defecto por su cuenta (plugin google-services)
      // antes de que arranque Dart: ya está lista para usarse
      firebaseReady = true;
      debugPrint('[Firebase] Ya estaba inicializado por Android');
    } else {
      debugPrint('[Firebase] Error al inicializar: $e');
    }
  } catch (e) {
    debugPrint('[Firebase] Error al inicializar: $e');
    debugPrint('[Firebase] La app continuará, pero funciones de Firebase no estarán disponibles');
    // NOTA: En producción, considera mostrar un error al usuario
  }
  if (firebaseReady) _setUpUsageAnalytics();

  try {
    // Inicializar Hive (base de datos local)
    await Hive.initFlutter();

    // Registrar adaptadores de Hive
    Hive.registerAdapter(ContactAdapter());

    debugPrint('[Hive] Inicializado correctamente con adaptadores');
  } catch (e) {
    debugPrint('[Hive] Error al inicializar: $e');
  }

  // Ejecutar la app
  runApp(const MyApp());
}

/// Estadísticas de uso y cierres inesperados (solo Android). Quedan apagadas
/// hasta que quien ayuda activa el registro de uso en "Estado del teléfono".
void _setUpUsageAnalytics() {
  UsageAnalytics.instance.useFirebase();
  if (kIsWeb || !Platform.isAndroid) return;
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    FirebaseCrashlytics.instance.recordFlutterFatalError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
}

/// Widget raíz de la aplicación
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Logging service (Singleton)
        Provider<LoggerService>(
          create: (_) => LoggerService(),
        ),

        // Initialize services
        Provider<FirebaseSignalingService>(
          create: (_) => FirebaseSignalingService(),
        ),

        // STT Service (Speech-to-Text) - ElevenLabs
        Provider<ElevenLabsService>(
          create: (_) => ElevenLabsService(),
        ),

        // Reconocimiento de voz del teléfono (respaldo sin internet)
        Provider<OnDeviceSpeechService>(
          create: (_) => OnDeviceSpeechService(),
        ),

        // Sabe si hay internet de verdad (el botón de voz se pone naranja si no)
        ChangeNotifierProvider<ConnectivityService>(
          create: (_) => ConnectivityService()..start(),
        ),

        // TTS Service (Singleton) - Inyectar para acceso desde Providers/Screens
        Provider<TTSService>(
          create: (_) => TTSFactory.getInstance(),
        ),

        // Error handler service (Singleton)
        Provider<ErrorHandlerService>(
          create: (_) => ErrorHandlerService(),
        ),

        // LLM Parser Service (Feature 4.4 - Fallback para comandos de voz)
        Provider<LLMParserService>(
          create: (_) => LLMParserService(),
          dispose: (_, service) => service.dispose(),
        ),

        // System Info Service (Feature 4.5 - Comandos de sistema)
        Provider<SystemInfoService>(
          create: (_) => SystemInfoService(),
        ),

        // WhatsApp Service (Feature 5 - WhatsApp Integration)
        Provider<WhatsAppService>(
          create: (_) => WhatsAppService(),
        ),

        // Contact Storage Service (Feature 5 - WhatsApp Integration)
        Provider<ContactStorageService>(
          create: (_) => ContactStorageService(),
        ),

        // Agenda del teléfono (Feature 5): el permiso se pide al entrar en
        // "Mis contactos", no al arrancar
        Provider<DeviceContactsService>(
          create: (_) => FlutterDeviceContactsService(),
        ),

        ChangeNotifierProvider<DeviceContactsProvider>(
          create: (context) => DeviceContactsProvider(
            service: context.read<DeviceContactsService>(),
          ),
        ),

        // Estado del teléfono (Feature 7): permisos al arrancar y checklist
        Provider<PhoneStatusService>(
          create: (context) => PlatformPhoneStatusService(
            contacts: context.read<DeviceContactsService>(),
          ),
        ),

        ChangeNotifierProvider<PhoneStatusProvider>(
          create: (context) => PhoneStatusProvider(
            service: context.read<PhoneStatusService>(),
            storage: HivePhoneStatusStorage(),
          ),
        ),

        // Contacts Provider (Feature 5 - WhatsApp Integration)
        ChangeNotifierProvider<ContactsProvider>(
          create: (context) {
            final provider = ContactsProvider(
              storageService: context.read<ContactStorageService>(),
            );
            // Initialize asynchronously
            provider.init();
            return provider;
          },
        ),

        // Initialize providers with dependencies
        ChangeNotifierProvider<RemoteControlProvider>(
          create: (context) => RemoteControlProvider(
            signalingService: context.read<FirebaseSignalingService>(),
          ),
        ),

        // Theme provider
        ChangeNotifierProvider<ThemeProvider>(
          create: (_) => ThemeProvider(),
        ),

        // Registro de peticiones de voz (en el teléfono; subida a Firestore opcional)
        ChangeNotifierProvider<VoiceCommandLog>(
          create: (_) => VoiceCommandLog()..init(),
        ),

        // Voice command provider (with LLM fallback for natural language parsing)
        ChangeNotifierProvider<VoiceCommandProvider>(
          create: (context) => VoiceCommandProvider(
            sttService: context.read<ElevenLabsService>(),
            ttsService: context.read<TTSService>(),
            themeProvider: context.read<ThemeProvider>(),
            // "manda el código a María" / "termina la sesión" (Compartir pantalla)
            sessionCode: () {
              final remote = context.read<RemoteControlProvider>();
              return SharingBanner.isActive(remote.status) ? remote.sessionCode : null;
            },
            endShareSession: () => context.read<RemoteControlProvider>().endRemoteSession(),
            systemInfoService: context.read<SystemInfoService>(),
            whatsAppService: context.read<WhatsAppService>(),
            llmParserService: context.read<LLMParserService>(),
            connectivityService: context.read<ConnectivityService>(),
            voiceCommandLog: context.read<VoiceCommandLog>(),
            onDeviceSpeechService: context.read<OnDeviceSpeechService>(),
            contactsProvider: context.read<ContactsProvider>(),
            deviceContactsProvider: context.read<DeviceContactsProvider>(),
          ),
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, _) {
          return MaterialApp(
            title: 'Asistente de Accesibilidad',
            debugShowCheckedModeBanner: false,

            // Usar tema dinámico desde provider
            theme: themeProvider.currentTheme,

            // Pantalla inicial
            home: const HomeScreen(),

            // Anota cada pantalla que se abre (si las estadísticas están activas)
            navigatorObservers: [UsageScreenObserver()],

            // Builder para MediaQuery (necesario para accesibilidad)
            builder: (context, child) {
              return MediaQuery(
                // Respetar configuraciones de accesibilidad del sistema
                data: MediaQuery.of(context).copyWith(
                  // Permitir escala de texto del usuario (1.0 a 3.0x)
                  textScaler: MediaQuery.of(context).textScaler.clamp(
                    minScaleFactor: 1.0,
                    maxScaleFactor: 3.0,
                  ),
                ),
                child: child!,
              );
            },
          );
        },
      ),
    );
  }
}
