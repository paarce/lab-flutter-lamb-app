import 'dart:convert';
import 'dart:ui';

/// Botones del móvil que quien ayuda puede pulsar desde el navegador.
///
/// El nombre que viaja por el canal de datos es [wire]; el móvil solo acepta
/// los de esta lista (nada que no esté aquí se ejecuta).
enum RemoteButton {
  back('back', 'Atrás'),
  home('home', 'Inicio'),
  recents('recents', 'Recientes'),
  notifications('notifications', 'Notificaciones'),
  volumeDown('volume_down', 'Bajar volumen'),
  volumeUp('volume_up', 'Subir volumen');

  final String wire;
  final String label;
  const RemoteButton(this.wire, this.label);

  static RemoteButton? fromWire(String? wire) {
    for (final b in values) {
      if (b.wire == wire) return b;
    }
    return null;
  }
}

/// Lo que quien ayuda hace en el visor web y viaja al móvil por el canal de
/// datos: un toque, una pulsación larga, un deslizamiento o un botón.
///
/// Las posiciones van **normalizadas** (0.0 a 1.0 sobre la pantalla del móvil),
/// así no importa el tamaño de ninguna de las dos pantallas.
sealed class RemoteCommand {
  const RemoteCommand();

  Map<String, dynamic> toJson();

  String encode() => json.encode(toJson());

  /// Lee un mensaje del canal de datos. Devuelve `null` si no se entiende o
  /// trae valores imposibles (fuera de 0..1, botón desconocido...).
  static RemoteCommand? decode(String text) {
    final Object? raw;
    try {
      raw = json.decode(text);
    } catch (_) {
      return null;
    }
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);

    double? point(String key) {
      final v = map[key];
      if (v is! num) return null;
      final d = v.toDouble();
      return d.isFinite && d >= 0 && d <= 1 ? d : null;
    }

    switch (map['type']) {
      case 'tap':
        final x = point('x'), y = point('y');
        if (x == null || y == null) return null;
        return RemoteTap(x, y);
      case 'long_press':
        final x = point('x'), y = point('y');
        if (x == null || y == null) return null;
        return RemoteLongPress(x, y);
      case 'swipe':
        final x1 = point('x1'), y1 = point('y1');
        final x2 = point('x2'), y2 = point('y2');
        if (x1 == null || y1 == null || x2 == null || y2 == null) return null;
        final d = map['durationMs'];
        final duration = d is num ? d.toInt() : RemoteSwipe.defaultDurationMs;
        return RemoteSwipe(x1, y1, x2, y2, durationMs: duration);
      case 'text':
        final t = map['value'];
        if (t is! String || t.length > RemoteText.maxLength) return null;
        return RemoteText(t, replace: map['replace'] == true);
      case 'enter':
        return const RemoteEnter();
      case 'say':
        final said = map['value'];
        if (said is! String || said.trim().isEmpty || said.length > RemoteSay.maxLength) {
          return null;
        }
        return RemoteSay(said.trim());
      case 'button':
        final button = RemoteButton.fromWire(map['name'] as String?);
        return button == null ? null : RemotePress(button);
    }
    return null;
  }
}

class RemoteTap extends RemoteCommand {
  final double x;
  final double y;
  const RemoteTap(this.x, this.y);

  @override
  Map<String, dynamic> toJson() => {
        'type': 'tap',
        'x': x,
        'y': y,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      };
}

class RemoteLongPress extends RemoteCommand {
  final double x;
  final double y;
  const RemoteLongPress(this.x, this.y);

  @override
  Map<String, dynamic> toJson() => {'type': 'long_press', 'x': x, 'y': y};
}

class RemoteSwipe extends RemoteCommand {
  static const defaultDurationMs = 300;
  static const minDurationMs = 80;
  static const maxDurationMs = 1500;

  final double x1;
  final double y1;
  final double x2;
  final double y2;

  /// Duración del gesto, siempre entre [minDurationMs] y [maxDurationMs]:
  /// muy corto no lo entiende Android como deslizamiento, muy largo bloquea.
  final int durationMs;

  RemoteSwipe(this.x1, this.y1, this.x2, this.y2,
      {int durationMs = defaultDurationMs})
      : durationMs = durationMs.clamp(minDurationMs, maxDurationMs);

  RemoteSwipe.between(Offset from, Offset to, {int durationMs = defaultDurationMs})
      : this(from.dx, from.dy, to.dx, to.dy, durationMs: durationMs);

  @override
  Map<String, dynamic> toJson() => {
        'type': 'swipe',
        'x1': x1,
        'y1': y1,
        'x2': x2,
        'y2': y2,
        'durationMs': durationMs,
      };
}

/// Texto que quien ayuda escribe en el campo que tenga el cursor en el móvil.
///
/// Con [replace] cambia todo el texto del campo (vacío = borrarlo); sin él lo
/// inserta donde esté el cursor.
class RemoteText extends RemoteCommand {
  static const maxLength = 500;

  final String text;
  final bool replace;
  const RemoteText(this.text, {this.replace = false});

  @override
  Map<String, dynamic> toJson() =>
      {'type': 'text', 'value': text, 'replace': replace};
}

/// Un mensaje de quien ayuda que el teléfono **dice en voz alta** y muestra en
/// letra grande ("No toques la pantalla, te estoy ayudando").
class RemoteSay extends RemoteCommand {
  static const maxLength = 200;

  final String text;
  const RemoteSay(this.text);

  @override
  Map<String, dynamic> toJson() => {'type': 'say', 'value': text};
}

/// La tecla Intro del teclado (buscar, enviar) en el campo con el cursor.
class RemoteEnter extends RemoteCommand {
  const RemoteEnter();

  @override
  Map<String, dynamic> toJson() => {'type': 'enter'};
}

class RemotePress extends RemoteCommand {
  final RemoteButton button;
  const RemotePress(this.button);

  @override
  Map<String, dynamic> toJson() => {'type': 'button', 'name': button.wire};
}

/// Pasa una posición del visor (píxeles dentro del widget) a la del móvil
/// (0..1), teniendo en cuenta las franjas negras cuando el vídeo no llena el
/// visor. Devuelve `null` si la posición cae fuera del vídeo.
///
/// Con [clamp] una posición fuera del vídeo se lleva al borde más cercano
/// (para el final de un deslizamiento que se sale del visor).
Offset? normalizeOnVideo({
  required Offset local,
  required Size viewSize,
  required Size videoSize,
  bool clamp = false,
}) {
  if (videoSize.width <= 0 || videoSize.height <= 0) return null;
  if (viewSize.width <= 0 || viewSize.height <= 0) return null;

  final videoAspect = videoSize.width / videoSize.height;
  final viewAspect = viewSize.width / viewSize.height;

  double displayWidth, displayHeight, offsetX = 0, offsetY = 0;
  if (viewAspect > videoAspect) {
    displayHeight = viewSize.height;
    displayWidth = displayHeight * videoAspect;
    offsetX = (viewSize.width - displayWidth) / 2;
  } else {
    displayWidth = viewSize.width;
    displayHeight = displayWidth / videoAspect;
    offsetY = (viewSize.height - displayHeight) / 2;
  }

  var x = local.dx - offsetX;
  var y = local.dy - offsetY;
  if (clamp) {
    x = x.clamp(0.0, displayWidth);
    y = y.clamp(0.0, displayHeight);
  }
  if (x < 0 || x > displayWidth || y < 0 || y > displayHeight) return null;
  return Offset(x / displayWidth, y / displayHeight);
}
