import '../../config/guided_camera_config.dart';
import 'frame_quality.dart';

/// Decide cuándo decir en voz alta un aviso de la cámara guiada (13.0)
///
/// Los fotogramas cambian varias veces por segundo; la voz no puede. Reglas:
/// - Un aviso tiene que mantenerse [stableFor] antes de decirse.
/// - Entre dos avisos pasa al menos [minGap], y nunca se habla encima de otra
///   frase (`canSpeak: false`).
/// - Si el problema sigue, se repite cada [repeatEvery].
/// - "Ya se ve bien" se dice una vez; vuelve a decirse si la imagen empeora y
///   luego mejora.
class CaptureHintAdvisor {
  final Duration stableFor;
  final Duration minGap;
  final Duration repeatEvery;

  CaptureHintAdvisor({
    this.stableFor = GuidedCameraConfig.hintStableFor,
    this.minGap = GuidedCameraConfig.hintMinGap,
    this.repeatEvery = GuidedCameraConfig.hintRepeatEvery,
  });

  CaptureHint? _candidate;
  DateTime? _candidateSince;
  CaptureHint? _current;
  CaptureHint? _lastSpoken;
  DateTime? _lastSpokenAt;

  /// Aviso estable (el que se muestra en pantalla); `null` al empezar
  CaptureHint? get current => _current;

  /// Recibe el aviso del último fotograma. Devuelve el aviso que hay que decir
  /// ahora, o `null` si hay que callar.
  CaptureHint? update(CaptureHint hint, DateTime now, {bool canSpeak = true}) {
    if (hint != _candidate) {
      _candidate = hint;
      _candidateSince = now;
      return null;
    }
    if (now.difference(_candidateSince!) < stableFor) return null;
    _current = hint;

    if (!canSpeak) return null;
    final lastAt = _lastSpokenAt;
    final sinceLast = lastAt == null ? null : now.difference(lastAt);
    if (sinceLast != null && sinceLast < minGap) return null;
    if (hint == _lastSpoken) {
      if (hint == CaptureHint.good) return null;
      if (sinceLast != null && sinceLast < repeatEvery) return null;
    }

    _lastSpoken = hint;
    _lastSpokenAt = now;
    return hint;
  }

  /// Empieza de cero (al volver a apuntar después de una foto)
  void reset() {
    _candidate = null;
    _candidateSince = null;
    _current = null;
    _lastSpoken = null;
    _lastSpokenAt = null;
  }
}
