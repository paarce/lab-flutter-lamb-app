import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/remote_control_provider.dart';
import '../providers/voice_command_provider.dart';
import '../services/error_handler_service.dart';
import '../services/tts/tts_factory.dart';
import '../widgets/accessible_button.dart';
import '../widgets/base_screen_layout.dart';
import '../widgets/connection_status_indicator.dart';
import '../widgets/session_code_display.dart';
import '../widgets/voice_command_button.dart';

/// Screen for the host (elderly user) to manage remote control sessions
///
/// Features:
/// - Start/stop remote control sessions
/// - Display session code
/// - Show connection status
/// - Fully accessible with TalkBack
class RemoteControlHostScreen extends StatefulWidget {
  const RemoteControlHostScreen({super.key});

  @override
  State<RemoteControlHostScreen> createState() =>
      _RemoteControlHostScreenState();
}

class _RemoteControlHostScreenState extends State<RemoteControlHostScreen> {
  bool _sessionAutoStarted = false;
  bool _isRepeatingCode = false;
  static bool _userManuallyEndedSession = false;

  late final RemoteControlProvider _provider;

  /// ¿Hay una sesión en marcha (o empezando)? Es lo que muestra el botón "Terminar Sesión".
  bool _isActive(RemoteControlProvider p) =>
      p.status != RemoteControlStatus.idle &&
      p.status != RemoteControlStatus.ended &&
      p.status != RemoteControlStatus.error;

  @override
  void initState() {
    super.initState();
    _provider = context.read<RemoteControlProvider>();

    // Reset flag when user enters this screen
    _userManuallyEndedSession = false;

    // Auto-start session when screen is opened
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_sessionAutoStarted) {
        _sessionAutoStarted = true;
        final provider = context.read<RemoteControlProvider>();

        // Auto-start session whenever user enters this screen
        // DO NOT auto-start if user just manually ended (to avoid loop during navigation)
        // NI si ya hay una sesión en marcha: se vuelve a ver tal cual (código, estado
        // y botón "Terminar Sesión"), sin pedir permisos ni generar otro código
        if (!_userManuallyEndedSession && !_isActive(provider)) {
          _startSession(provider);
        }
      }
    });

    // Listen for session status changes to handle normal disconnections
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final provider = context.read<RemoteControlProvider>();
        provider.addListener(_onSessionStatusChanged);
      }
    });
  }

  @override
  void dispose() {
    _provider.removeListener(_onSessionStatusChanged);

    // Salir de esta pantalla NO termina la sesión: sigue en marcha (el aviso de los
    // menús lo recuerda) y se termina con "Terminar Sesión", desde el visor web o
    // con el aviso de los menús.
    super.dispose();
  }

  /// Salir con la flecha o el gesto de atrás: solo cierra esta pantalla. La sesión
  /// sigue abierta (se puede usar el resto de la aplicación mientras el familiar
  /// ayuda) y se termina con "Terminar Sesión" o desde el visor web.
  Future<void> _leave() async {
    final provider = _provider;
    if (_isActive(provider)) {
      // Quien casi no ve necesita saber que no se ha cerrado
      try {
        unawaited(TTSFactory.getInstance().speak('La sesión sigue abierta.'));
      } catch (e) {
        // No bloquear la salida si falla la voz
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  /// Handles session status changes
  /// Automatically navigates to home when session ends normally
  void _onSessionStatusChanged() {
    if (!mounted) return;

    final provider = context.read<RemoteControlProvider>();

    // Canceló el aviso del sistema "¿Compartir tu pantalla?": salir sin
    // mostrar ni decir ningún error
    if (provider.captureDeclined) {
      provider.consumeCaptureDeclined();
      _userManuallyEndedSession = true;
      TTSFactory.getInstance().stop();
      Navigator.of(context).maybePop();
      return;
    }

    // If session ended normally (no error) and user didn't manually end it
    if (provider.status == RemoteControlStatus.ended &&
        provider.lastError == null &&
        !_userManuallyEndedSession) {
      // Mark that the session was auto-ended (not manually by user)
      _userManuallyEndedSession = true;

      // Navigate to home
      Navigator.of(context).popUntil((route) => route.isFirst);

      // Show success message
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Tu familiar ha terminado la sesión',
            style: TextStyle(fontSize: 20),
          ),
          backgroundColor: Colors.grey[700],
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<RemoteControlProvider>(
      builder: (context, provider, child) {
        // Check for errors and display them using ErrorHandlerService
        // BUT: Only show error dialog if it's an actual error, not a normal session end
        if (provider.lastError != null &&
            provider.status == RemoteControlStatus.error) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && provider.lastError != null) {
              ErrorHandlerService.handleError(
                context: context,
                error: provider.lastError!,
                service: 'RemoteControlProvider',
                canRetry: provider.lastError!.canRetry,
                onRetry: provider.lastError!.canRetry
                    ? () => _startSession(provider)
                    : null,
                // Navigate to home when user dismisses error without retrying
                onDismiss: () {
                  if (mounted) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                },
              );
              provider.clearError();
            }
          });
        }

        // Determine if session is active for showing footer action
        final isSessionActive = _isActive(provider);

        // Con la sesión en marcha, el gesto de atrás del sistema también la termina
        return PopScope(
          canPop: !isSessionActive,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(_leave());
          },
          child: BaseScreenLayout(
          title: 'Control Remoto',
          showBackButton: true,
          onBack: _leave,
          content: [
            // Connection status indicator
            ConnectionStatusIndicator(status: provider.status),

            const SizedBox(height: 32),

            // Mensaje de quien ayuda (también se dice en voz alta)
            if (provider.helperMessage != null) ...[
              _HelperMessageCard(message: provider.helperMessage!),
              const SizedBox(height: 24),
            ],

            // Session code display (only when session is active)
            if (provider.sessionCode != null) ...[
              SessionCodeDisplay(sessionCode: provider.sessionCode!),
              const SizedBox(height: 24),

              // Button to repeat session code via speaker
              AccessibleButton(
                label: 'Repetir código en altavoz',
                icon: Icons.volume_up,
                semanticHint:
                    'Toca dos veces para escuchar el código de sesión nuevamente',
                onPressed: _isRepeatingCode
                    ? null
                    : () => _repeatSessionCode(provider.sessionCode!),
              ),
              const SizedBox(height: 24),

              // Terminar la sesión (antes estaba abajo; abajo va el botón de voz)
              if (isSessionActive) ...[
                AccessibleButton(
                  label: 'Terminar Sesión',
                  icon: Icons.stop,
                  semanticHint:
                      'Toca dos veces para terminar la sesión remota y dejar de compartir tu pantalla',
                  isDestructive: true,
                  onPressed: () => _endSession(provider),
                ),
                const SizedBox(height: 24),
              ],

              // Instructions for user
              Semantics(
                label:
                    'Comparte el código ${provider.sessionCode} con tu familiar',
                child: Card(
                  elevation: 2,
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 36,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Comparte este código con tu familiar para que pueda conectarse y ayudarte',
                          style: TextStyle(
                            fontSize: 20,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.8),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Aviso para quien ayuda (el familiar): no es para el usuario, por
              // eso se excluye de la lectura de TalkBack y no se dice en voz alta.
              const ExcludeSemantics(child: _ControlAccessNotice()),

              const SizedBox(height: 32),
            ],

            // Error message (if any)
            if (provider.errorMessage != null) ...[
              Semantics(
                label: 'Error: ${provider.errorMessage}',
                liveRegion: true,
                child: Card(
                  elevation: 4,
                  color: Colors.red[50],
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 36,
                          color: Colors.red[700],
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            provider.errorMessage!,
                            style: TextStyle(
                              fontSize: 20,
                              color: Colors.red[900],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Help text at the bottom of scrollable content
            const SizedBox(height: 16),
            Semantics(
              label:
                  'Necesitas ayuda de un familiar para resolver un problema en tu dispositivo',
              child: Text(
                '¿Necesitas ayuda de un familiar?',
                style: TextStyle(
                  fontSize: 18,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6),
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          // Abajo, el botón de voz: con el código ya dicho se puede pedir "manda el código
          // a María" o "abre el chat de María" sin salir de la aplicación. "Terminar
          // Sesión" está en el contenido (y por voz: "termina la sesión").
          footerActions: const [_VoiceFooter()],
          ),
        );
      },
    );
  }

  /// Starts a new remote control session
  Future<void> _startSession(RemoteControlProvider provider) async {
    if (!mounted) return;

    // Feedback audible inmediato para usuario con baja visión
    try {
      final ttsService = TTSFactory.getInstance();
      await ttsService.speak(
        'Iniciando sesión remota. Por favor espera mientras se genera el código.',
      );
    } catch (e) {
      // No bloquear el flujo si TTS falla
    }

    // Iniciar sesión sin diálogo modal - El progreso se muestra en la UI
    try {
      final sessionCode = await provider.startRemoteSession();

      // If session was cancelled or failed, stop execution
      if (sessionCode == null) {
        return;
      }

      // Mostrar mensaje de éxito
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Sesión iniciada: $sessionCode',
              style: const TextStyle(fontSize: 20),
            ),
            backgroundColor: Colors.green[700],
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      // El error ya se maneja vía ErrorHandlerService en el Provider
      if (mounted) {
        final errorMessage = provider.errorMessage ?? e.toString();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              errorMessage,
              style: const TextStyle(fontSize: 20),
            ),
            backgroundColor: Colors.red[700],
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  /// Ends the current remote control session
  ///
  /// [confirm]: preguntar antes. [goHome]: volver a la pantalla principal (botón
  /// "Terminar Sesión") o solo cerrar esta pantalla (atrás).
  Future<void> _endSession(
    RemoteControlProvider provider, {
    bool confirm = true,
    bool goHome = true,
  }) async {
    // Show confirmation dialog
    final confirmed = !confirm || await _confirmEnd();

    if (confirmed) {
      // Mark that user manually ended the session to prevent auto-restart
      _userManuallyEndedSession = true;

      // Wait for session to fully end before navigating
      await provider.endRemoteSession();

      // Quien casi no ve necesita oír que se dejó de compartir
      try {
        unawaited(TTSFactory.getInstance().speak('Has dejado de compartir tu pantalla.'));
      } catch (e) {
        // No bloquear la salida si falla la voz
      }

      // Give provider a moment to finish all cleanup operations
      await Future.delayed(const Duration(milliseconds: 500));

      if (mounted) {
        // Atrás: cierra solo esta pantalla. "Terminar Sesión": va a la principal
        if (goHome) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        } else {
          Navigator.of(context).pop();
        }

        // Mostrar mensaje DESPUÉS de navegar (se verá en el home)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Sesión terminada',
              style: TextStyle(fontSize: 20),
            ),
            backgroundColor: Colors.grey[700],
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  /// Pregunta si se termina la sesión
  Future<bool> _confirmEnd() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Semantics(
        label: 'Confirmar terminar sesión',
        child: AlertDialog(
          title: const Text(
            '¿Terminar sesión?',
            style: TextStyle(fontSize: 26),
          ),
          content: const Text(
            'Se cerrará la conexión con tu familiar y dejarás de compartir tu pantalla.',
            style: TextStyle(fontSize: 22),
          ),
          actions: [
            AccessibleButton(
              label: 'Cancelar',
              onPressed: () => Navigator.of(context).pop(false),
            ),
            const SizedBox(height: 16),
            AccessibleButton(
              label: 'Terminar',
              isDestructive: true,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );

    return confirmed == true;
  }

  /// Repeats the session code via TTS (text-to-speech)
  Future<void> _repeatSessionCode(String sessionCode) async {
    // Prevent multiple simultaneous reproductions
    if (_isRepeatingCode) return;

    setState(() {
      _isRepeatingCode = true;
    });

    try {
      final ttsService = TTSFactory.getInstance();

      // Format code with spaces between digits for clear pronunciation
      // Example: "234567" -> "2, 3, 4, 5, 6, 7"
      final formattedCode = sessionCode.split('').join(', ');

      await ttsService.speak(
        'Código de sesión: $formattedCode',
      );
    } catch (e) {
      // Non-critical feature, continue without logging
    } finally {
      if (mounted) {
        setState(() {
          _isRepeatingCode = false;
        });
      }
    }
  }
}

/// Aviso visual para la persona que ayuda: para poder tocar la pantalla desde
/// el otro dispositivo hay que activar la opción de accesibilidad en el teléfono.
/// Sin ella solo se puede ver la pantalla.
class _ControlAccessNotice extends StatelessWidget {
  const _ControlAccessNotice();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: scheme.surface,
      // Borde en vez de color de fondo: contraste alto en cualquier tema
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.onSurface, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.touch_app, size: 28, color: scheme.onSurface),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Para quien ayuda',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Para poder tocar la pantalla desde el otro dispositivo, hay que '
              'activar la opción de accesibilidad en este teléfono:\n'
              'Ajustes → Accesibilidad → Aplicaciones instaladas → lamb → Activar.\n'
              'Sin ella solo se puede ver la pantalla.',
              style: TextStyle(fontSize: 18, color: scheme.onSurface),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo que dice quien ayuda, en letra grande (se oye a la vez)
class _HelperMessageCard extends StatelessWidget {
  const _HelperMessageCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      label: 'Mensaje de tu familiar: $message',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E0),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE65100), width: 3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.record_voice_over, size: 32, color: Color(0xFFBF360C)),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Tu familiar dice:',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFFBF360C)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: Colors.black),
            ),
          ],
        ),
      ),
    );
  }
}

/// Botón de voz del pie. Muestra los errores de los comandos (por ejemplo,
/// WhatsApp no instalado) como en los menús. Sin el proveedor de voz (pruebas),
/// no se muestra.
class _VoiceFooter extends StatefulWidget {
  const _VoiceFooter();

  @override
  State<_VoiceFooter> createState() => _VoiceFooterState();
}

class _VoiceFooterState extends State<_VoiceFooter> {
  bool _showingError = false;

  @override
  Widget build(BuildContext context) {
    final VoiceCommandProvider voice;
    try {
      voice = context.watch<VoiceCommandProvider>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _showPendingError(voice));
    final response = voice.lastResponse;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (response != null && !voice.isBusy)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              response,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
          ),
        const VoiceCommandButton(),
      ],
    );
  }

  Future<void> _showPendingError(VoiceCommandProvider voice) async {
    if (!mounted || _showingError) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final error = voice.takePendingError();
    if (error == null) return;
    _showingError = true;
    await ErrorHandlerService.handleError(
      context: context,
      error: error,
      service: 'RemoteControlHostScreen',
      canRetry: false,
    );
    _showingError = false;
  }
}
