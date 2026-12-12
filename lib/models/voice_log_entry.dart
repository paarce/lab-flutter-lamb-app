/// Cómo terminó una petición de voz
enum VoiceOutcome {
  /// Se entendió y se ejecutó (o se llevó al usuario a elegir)
  success,

  /// No se entendió lo que pidió (o no se oyó nada)
  notUnderstood,

  /// Se entendió pero no se pudo hacer (contacto no encontrado, sin permiso...)
  failed,
}

/// Una petición de voz registrada para revisar cómo está funcionando
///
/// Se guarda en el teléfono y, si quien ayuda lo activa, también en Firestore
/// (`voice_logs`). Contiene lo que el usuario dijo, que puede incluir nombres
/// de contactos: por eso la subida es opcional y está declarada en la
/// política de privacidad.
class VoiceLogEntry {
  const VoiceLogEntry({
    required this.at,
    required this.transcript,
    required this.online,
    required this.engine,
    required this.parsedBy,
    required this.command,
    required this.outcome,
    this.reason,
    this.durationMs,
  });

  /// Cuándo se pidió (UTC)
  final DateTime at;

  /// Lo que se transcribió, tal cual (puede estar vacío si no se oyó nada)
  final String transcript;

  /// ¿Había internet cuando habló?
  final bool online;

  /// Quién lo transcribió: `elevenlabs` o `on_device` (voz del teléfono)
  final String engine;

  /// Quién lo interpretó: `local` (parser de palabras clave), `llm` (IA de
  /// respaldo) o `none` (no hubo nada que interpretar)
  final String parsedBy;

  /// Nombre del comando entendido (`getTime`, `openWhatsApp`, `unknown`...)
  final String command;

  final VoiceOutcome outcome;

  /// Motivo si no fue bien (`contact_not_found`, `contacts_permission`...) o
  /// dato útil si fue bien (`ambiguous`)
  final String? reason;

  /// Desde que soltó el botón hasta que terminó de ejecutarse
  final int? durationMs;

  Map<String, dynamic> toJson() => {
        'at': at.toUtc().toIso8601String(),
        'transcript': transcript,
        'online': online,
        'engine': engine,
        'parsedBy': parsedBy,
        'command': command,
        'outcome': outcome.name,
        if (reason != null) 'reason': reason,
        if (durationMs != null) 'durationMs': durationMs,
      };

  factory VoiceLogEntry.fromJson(Map<String, dynamic> json) => VoiceLogEntry(
        at: DateTime.parse(json['at'] as String).toUtc(),
        transcript: json['transcript'] as String? ?? '',
        online: json['online'] as bool? ?? true,
        engine: json['engine'] as String? ?? 'elevenlabs',
        parsedBy: json['parsedBy'] as String? ?? 'local',
        command: json['command'] as String? ?? 'unknown',
        outcome: VoiceOutcome.values.firstWhere(
          (o) => o.name == json['outcome'],
          orElse: () => VoiceOutcome.failed,
        ),
        reason: json['reason'] as String?,
        durationMs: json['durationMs'] as int?,
      );
}
