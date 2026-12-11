import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../providers/voice_command_provider.dart';
import '../services/tts/tts_service.dart';
import '../utils/app_haptics.dart';

/// Botón fijo "Mantén presionado para hablar" + estado de la escucha
///
/// Se muestra abajo en la pantalla principal y en todos los submenús, para
/// que la voz esté siempre disponible.
///
/// - 200 ms de presión mínima antes de escuchar (evita toques accidentales)
/// - Vibración media al tocar, fuerte al empezar a escuchar y al soltar
/// - Si la app está hablando, se corta la voz antes de escuchar (si no, el
///   micrófono la captaría)
class VoiceCommandButton extends StatefulWidget {
  const VoiceCommandButton({super.key});

  @override
  State<VoiceCommandButton> createState() => _VoiceCommandButtonState();
}

class _VoiceCommandButtonState extends State<VoiceCommandButton> {
  static const Duration _minimumPress = Duration(milliseconds: 200);

  Timer? _minimumPressTimer;
  bool _waitingMinimumPress = false;

  VoiceCommandProvider? _watched;
  VoiceCommandState? _previousState;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.read<VoiceCommandProvider>();
    if (!identical(provider, _watched)) {
      _watched?.removeListener(_onProviderChanged);
      _watched = provider..addListener(_onProviderChanged);
      _previousState = provider.state;
    }
  }

  /// Vibración fuerte cuando por fin se oye al usuario (tras conectar): así
  /// sabe, sin mirar, que ya puede hablar.
  void _onProviderChanged() {
    final state = _watched?.state;
    if (_previousState == VoiceCommandState.connecting &&
        state == VoiceCommandState.listening) {
      AppHaptics.strong();
    }
    _previousState = state;
  }

  @override
  void dispose() {
    _watched?.removeListener(_onProviderChanged);
    _minimumPressTimer?.cancel();
    super.dispose();
  }

  Future<void> _onPointerDown(VoiceCommandProvider provider) async {
    if (provider.isBusy) return;

    AppHaptics.tap();
    _waitingMinimumPress = true;

    final tts = context.read<TTSService>();
    if (tts.isSpeaking) {
      try {
        await tts.stop();
      } catch (e) {
        developer.log('Failed to stop TTS', name: 'VoiceCommandButton', error: e);
      }
    }

    _minimumPressTimer?.cancel();
    _minimumPressTimer = Timer(_minimumPress, () {
      if (_waitingMinimumPress && mounted) {
        AppHaptics.strong();
        provider.startListening();
        _waitingMinimumPress = false;
      }
    });
  }

  void _onPointerUp(VoiceCommandProvider provider) {
    _minimumPressTimer?.cancel();
    _waitingMinimumPress = false;

    if (provider.state == VoiceCommandState.listening) {
      AppHaptics.strong();
      provider.stopListening();
    } else if (provider.state == VoiceCommandState.connecting) {
      // Soltó antes de que conectara: se cancela sin decir nada
      provider.stopListening();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VoiceCommandProvider>();
    final state = provider.state;
    final isListening = state == VoiceCommandState.listening;
    final isBusy = provider.isBusy;
    final theme = Theme.of(context);
    final highContrast = theme.brightness == Brightness.dark;

    final isOffline = provider.isOffline && !isListening && !isBusy;
    final isConnecting = state == VoiceCommandState.connecting;

    final (IconData icon, String text) = isListening
        ? (Icons.mic, 'Suelta para terminar')
        : isConnecting
            ? (Icons.hourglass_bottom, 'Conectando...')
            : isBusy
                ? (Icons.hourglass_bottom, 'Un momento...')
                : isOffline
                    ? (Icons.wifi_off, 'Sin internet. Mantén presionado para hablar')
                    : (Icons.mic_none, 'Mantén presionado para hablar');

    final Color background;
    final Color foreground;
    if (isListening) {
      background = theme.colorScheme.error;
      foreground = theme.colorScheme.onError;
    } else if (isBusy) {
      background = AppColors.voiceBusy;
      foreground = AppColors.onVoiceBusy;
    } else if (isOffline) {
      background = AppColors.voiceOffline;
      foreground = AppColors.onVoiceOffline;
    } else if (highContrast) {
      background = AppColors.highContrastAccent;
      foreground = AppColors.highContrastOnAccent;
    } else {
      background = theme.colorScheme.primary;
      foreground = theme.colorScheme.onPrimary;
    }

    final status = _statusText(provider, isOffline: isOffline);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                status,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: state == VoiceCommandState.error
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        Semantics(
          button: true,
          label: text,
          hint: isOffline
              ? 'No hay internet: entiendo menos palabras. Mantén presionado mientras '
                  'dices lo que necesitas y suelta al terminar'
              : 'Mantén presionado mientras dices lo que necesitas y suelta al terminar',
          enabled: !isBusy || isListening,
          excludeSemantics: true,
          child: Listener(
            onPointerDown: (_) => _onPointerDown(provider),
            onPointerUp: (_) => _onPointerUp(provider),
            onPointerCancel: (_) => _onPointerUp(provider),
            child: Container(
              // Altura mínima: con la letra grande del sistema el texto crece
              constraints: const BoxConstraints(minHeight: 112),
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(16),
                border: isListening || highContrast || isOffline
                    ? Border.all(
                        color: highContrast
                            ? AppColors.highContrastBorder
                            : AppColors.activeBorder,
                        width: 6,
                      )
                    : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 48, color: foreground),
                  const SizedBox(width: 16),
                  Flexible(
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Texto encima del botón: lo que se está oyendo o haciendo
  String? _statusText(VoiceCommandProvider provider, {required bool isOffline}) {
    final transcript = provider.currentTranscript;
    switch (provider.state) {
      case VoiceCommandState.idle:
        return isOffline ? 'Sin internet: solo entiendo frases sencillas' : null;
      case VoiceCommandState.connecting:
        return 'Conectando, un momento...';
      case VoiceCommandState.listening:
        return transcript.isEmpty ? 'Te escucho...' : 'Te escucho: "$transcript"';
      case VoiceCommandState.waitingTranscription:
        return 'Un momento...';
      case VoiceCommandState.processing:
        return transcript.isEmpty ? 'Procesando...' : 'Entendí: "$transcript"';
      case VoiceCommandState.error:
        return provider.errorMessage ?? 'Algo salió mal. Intenta de nuevo.';
    }
  }
}
