import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:haptic_feedback/haptic_feedback.dart';

/// Estado del botón "mantén pulsado para preguntar"
enum HoldToTalkState {
  /// Listo para empezar
  idle,

  /// Grabando
  listening,

  /// Transcribiendo o esperando la respuesta
  busy,
}

/// Botón "Preguntar": mantener pulsado mientras se habla
///
/// Lo usan el lector de fotos (6.4) y la lectura de Salud (13).
///
/// Dos formas de uso, para que funcione también con TalkBack:
/// - Mantener pulsado (más de 200 ms) y soltar al terminar.
/// - Tocar para empezar a grabar y tocar otra vez para enviar (es lo que
///   hace el doble toque de TalkBack).
///
/// Feedback para baja visión (mismo patrón que el micrófono de la home, con
/// el paquete `haptic_feedback` por compatibilidad con Samsung/One UI):
/// 1. Al tocar: vibración media y cambio visual inmediato (rojo, borde
///    grueso y botón algo más pequeño), sin esperar al micrófono.
/// 2. Al empezar a escuchar de verdad: vibración fuerte.
/// 3. Al soltar o enviar: vibración fuerte.
class HoldToTalkButton extends StatefulWidget {
  final HoldToTalkState state;
  final bool enabled;
  final Future<void> Function() onStart;
  final Future<void> Function() onFinish;

  /// Texto en reposo ("Preguntar sobre la foto")
  final String idleLabel;

  const HoldToTalkButton({
    super.key,
    required this.state,
    required this.enabled,
    required this.onStart,
    required this.onFinish,
    required this.idleLabel,
  });

  @override
  State<HoldToTalkButton> createState() => _HoldToTalkButtonState();
}

class _HoldToTalkButtonState extends State<HoldToTalkButton> {
  static const Duration _holdThreshold = Duration(milliseconds: 200);

  DateTime? _pressedAt;

  /// Esta pulsación fue la que empezó la grabación
  bool _pressStartedRecording = false;

  /// La grabación empezó con un toque corto: termina con otro toque
  bool _tapMode = false;

  /// Hay un dedo sobre el botón (feedback visual inmediato)
  bool _pressed = false;

  bool get _listening => widget.state == HoldToTalkState.listening;

  @override
  void didUpdateWidget(covariant HoldToTalkButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_listening) _tapMode = false;

    // El micrófono acaba de empezar a escuchar: "AHORA sí te oigo".
    // También cubre el doble toque de TalkBack, que no genera pulsación.
    if (_listening && oldWidget.state != HoldToTalkState.listening) {
      _vibrate(HapticsType.heavy);
    }
  }

  /// Vibración sin esperar ni romper nada si el dispositivo no la soporta
  void _vibrate(HapticsType type) {
    unawaited(
      Haptics.vibrate(type).catchError((Object error) {
        developer.log('Haptic feedback failed', name: 'HoldToTalkButton', error: error);
      }),
    );
  }

  Future<void> _onPointerDown() async {
    if (!widget.enabled) return;
    _pressedAt = DateTime.now();

    // Feedback inmediato: el usuario sabe que el botón registró su toque
    _vibrate(HapticsType.medium);
    setState(() => _pressed = true);

    if (_listening) {
      // Segundo toque en modo toque: se envía al soltar
      _pressStartedRecording = false;
      return;
    }
    _pressStartedRecording = true;
    await widget.onStart();
  }

  void _onPointerCancel() {
    _pressedAt = null;
    _pressStartedRecording = false;
    if (mounted && _pressed) setState(() => _pressed = false);
  }

  Future<void> _onPointerUp() async {
    final pressedAt = _pressedAt;
    _pressedAt = null;
    if (mounted && _pressed) setState(() => _pressed = false);
    if (pressedAt == null) return;

    final held = DateTime.now().difference(pressedAt) >= _holdThreshold;
    if (_pressStartedRecording && !held) {
      // Toque corto para empezar: seguir grabando hasta el siguiente toque
      _pressStartedRecording = false;
      if (mounted) setState(() => _tapMode = true);
      return;
    }
    _pressStartedRecording = false;
    _vibrate(HapticsType.heavy);
    await widget.onFinish();
  }

  /// Doble toque de TalkBack: alterna empezar / enviar
  Future<void> _onSemanticTap() async {
    if (!widget.enabled) return;
    if (_listening) {
      _vibrate(HapticsType.heavy);
      await widget.onFinish();
    } else {
      setState(() => _tapMode = true);
      await widget.onStart();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (IconData icon, String label, String hint) = switch (widget.state) {
      HoldToTalkState.listening => (
          Icons.mic,
          _tapMode ? 'Toca para preguntar' : 'Suelta para preguntar',
          'Te estoy escuchando. Toca dos veces cuando termines tu pregunta',
        ),
      HoldToTalkState.busy => (
          Icons.hourglass_bottom,
          'Pensando...',
          'Espera mientras busco la respuesta',
        ),
      HoldToTalkState.idle => (
          Icons.mic_none,
          widget.idleLabel,
          'Mantén presionado mientras haces tu pregunta, o toca dos veces '
              'para empezar y otra vez para terminar',
        ),
    };
    // Rojo + borde grueso mientras el dedo está puesto o se escucha: el
    // borde evita que el aviso dependa solo del color
    final active = _listening || _pressed;
    final background = active
        ? theme.colorScheme.error
        : (widget.enabled ? theme.colorScheme.secondary : theme.disabledColor);
    final foreground = active ? theme.colorScheme.onError : theme.colorScheme.onSecondary;

    return Semantics(
      label: label,
      hint: hint,
      button: true,
      enabled: widget.enabled,
      liveRegion: true,
      excludeSemantics: true,
      onTap: widget.enabled ? _onSemanticTap : null,
      child: Listener(
        onPointerDown: (_) => _onPointerDown(),
        onPointerUp: (_) => _onPointerUp(),
        onPointerCancel: (_) => _onPointerCancel(),
        // Sin animación (respeta "reducir animaciones"): el cambio es
        // instantáneo para que se note al tocar
        child: Transform.scale(
          scale: _pressed ? 0.96 : 1.0,
          child: Container(
            height: 88,
            width: double.infinity,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(12),
              border: active ? Border.all(color: Colors.white, width: 6) : null,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 40, color: foreground),
                  const SizedBox(width: 12),
                  Text(
                    label,
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: foreground),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
