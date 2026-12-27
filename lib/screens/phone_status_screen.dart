import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../models/phone_check.dart';
import '../models/voice_log_entry.dart';
import '../providers/phone_status_provider.dart';
import '../services/voice_command_log.dart';
import '../widgets/accessible_button.dart';
import '../widgets/base_screen_layout.dart';

/// "Estado del teléfono": lista de permisos y ajustes para quien ayuda
///
/// Muestra qué está concedido, qué falta y por qué importa, con un botón para
/// arreglar cada cosa. Pensada para el familiar o ayudante, no para que se lea
/// en voz alta: no habla por sí sola.
///
/// Se actualiza sola al volver de Ajustes.
class PhoneStatusScreen extends StatefulWidget {
  const PhoneStatusScreen({super.key});

  @override
  State<PhoneStatusScreen> createState() => _PhoneStatusScreenState();
}

class _PhoneStatusScreenState extends State<PhoneStatusScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<PhoneStatusProvider>().refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Al volver de Ajustes el estado puede haber cambiado
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<PhoneStatusProvider>().refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PhoneStatusProvider>();
    final accessibilityMissing =
        provider.stateOf(PhoneCheckId.accessibility)?.isOk == false;

    return BaseScreenLayout(
      title: 'Estado del teléfono',
      showBackButton: true,
      content: [
        _Summary(provider: provider),
        const SizedBox(height: 20),
        for (final check in provider.checks) ...[
          _CheckCard(
            check: check,
            onFix: () => provider.fix(check.id),
          ),
          const SizedBox(height: 16),
        ],
        if (accessibilityMissing) ...[
          _RestrictedSettingsHelp(provider: provider),
          const SizedBox(height: 16),
        ],
        const _VoiceLogCard(),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  final PhoneStatusProvider provider;

  const _Summary({required this.provider});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missing = provider.missingCount;
    final String text;
    if (!provider.loaded) {
      text = 'Comprobando...';
    } else if (missing == 0) {
      text = 'Todo listo. Esta persona puede recibir ayuda.';
    } else if (missing == 1) {
      text = 'Falta 1 cosa por activar.';
    } else {
      text = 'Faltan $missing cosas por activar.';
    }

    return Semantics(
      liveRegion: true,
      child: Text(
        'Para quien ayuda\n$text',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.bold,
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}

class _CheckCard extends StatelessWidget {
  final PhoneCheck check;
  final VoidCallback onFix;

  const _CheckCard({required this.check, required this.onFix});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final id = check.id;

    final Color color;
    final IconData icon;
    final String stateText;
    switch (check.state) {
      case PhoneCheckState.granted:
        color = AppColors.statusOk;
        icon = Icons.check;
        stateText = id == PhoneCheckId.accessibility ? 'Activado' : 'Concedido';
      case PhoneCheckState.limited:
        color = AppColors.statusPartial;
        icon = Icons.remove;
        stateText = 'Solo en parte';
      case PhoneCheckState.denied:
        color = AppColors.statusMissing;
        icon = Icons.close;
        stateText = 'Falta';
      case PhoneCheckState.blocked:
        color = AppColors.statusMissing;
        icon = Icons.close;
        stateText = 'Falta (hay que activarlo en Ajustes)';
    }

    final importance = id.isRequired ? 'Necesario' : 'Recomendado';

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              label: '${id.title}. $stateText. $importance. ${id.reason}',
              child: ExcludeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Forma + color: el estado no depende solo del color
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      child: Icon(icon, color: AppColors.onStatus, size: 30),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            id.title,
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$stateText · $importance',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: color,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            id.reason,
                            style: TextStyle(
                              fontSize: 18,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          if (id == PhoneCheckId.accessibility && !check.isOk) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Dónde: Accesibilidad → Aplicaciones instaladas '
                              '→ lamb → Activar.',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!check.isOk) ...[
              const SizedBox(height: 14),
              AccessibleButton(
                label: check.state == PhoneCheckState.blocked &&
                        id != PhoneCheckId.accessibility &&
                        id != PhoneCheckId.battery
                    ? 'Abrir Ajustes'
                    : id.fixLabel,
                icon: id == PhoneCheckId.accessibility
                    ? Icons.settings_accessibility
                    : Icons.lock_open,
                semanticHint: 'Toca dos veces para arreglar: ${id.title}',
                onPressed: onFix,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Ayuda para el caso más común al instalar la app fuera de las tiendas:
/// Android bloquea el servicio de accesibilidad hasta que se permite a mano
class _RestrictedSettingsHelp extends StatelessWidget {
  final PhoneStatusProvider provider;

  const _RestrictedSettingsHelp({required this.provider});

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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '¿Android dice "Ajuste restringido" o no deja activarlo?',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Pasa con las apps instaladas desde un archivo. Abre la '
              'información de la app, toca los tres puntos de arriba a la '
              'derecha y elige "Permitir ajustes restringidos". Después '
              'vuelve a activar la opción.',
              style: TextStyle(fontSize: 18, color: scheme.onSurface),
            ),
            const SizedBox(height: 12),
            AccessibleButton(
              label: 'Información de la app',
              icon: Icons.info_outline,
              semanticHint: 'Toca dos veces para abrir la información de la aplicación',
              onPressed: provider.openAppInfo,
            ),
          ],
        ),
      ),
    );
  }
}


/// Registro de las peticiones de voz: qué se guarda y el interruptor de subida
///
/// Para quien ayuda durante las pruebas: ver si lo que se pide por voz se
/// entiende y se ejecuta, con o sin internet. La subida está apagada de serie
/// porque incluye lo que se dijo (por ejemplo nombres de contactos).
class _VoiceLogCard extends StatelessWidget {
  const _VoiceLogCard();

  @override
  Widget build(BuildContext context) {
    final VoiceCommandLog log;
    try {
      log = context.watch<VoiceCommandLog>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;

    return Card(
      elevation: 0,
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.onSurface, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Registro de uso',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Esta aplicación guarda en el teléfono lo que se pide por voz y si '
              'funcionó, para poder mejorarla. Si activas el envío, también se '
              'manda a los desarrolladores durante las pruebas, junto con lo que '
              'se dijo (por ejemplo, nombres de contactos). Además se envían '
              'estadísticas de uso a Google: qué pantallas y botones se usan, '
              'los errores que salen y si la aplicación se cierra sola. Nunca '
              'se envían mensajes, contactos, fotos ni lo que se lee.',
              style: TextStyle(fontSize: 18, color: scheme.onSurface),
            ),
            const SizedBox(height: 12),
            Semantics(
              container: true,
              toggled: log.remoteEnabled,
              label: 'Enviar el registro de uso para las pruebas',
              hint: 'Toca dos veces para ${log.remoteEnabled ? 'dejar de enviarlo' : 'enviarlo'}',
              excludeSemantics: true,
              child: InkWell(
                onTap: () => log.setRemoteEnabled(!log.remoteEnabled),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 80),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Enviar el registro de uso para las pruebas',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      Switch(
                        value: log.remoteEnabled,
                        onChanged: log.setRemoteEnabled,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Guardados en este teléfono: ${log.total}',
              style: TextStyle(fontSize: 18, color: scheme.onSurface),
            ),
            for (final entry in log.recent) ...[
              const SizedBox(height: 6),
              Text(
                _line(entry),
                style: TextStyle(fontSize: 16, color: scheme.onSurface),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _line(VoiceLogEntry e) {
    final local = e.at.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final said = e.transcript.isEmpty ? '(no se oyó nada)' : '"${e.transcript}"';
    final result = switch (e.outcome) {
      VoiceOutcome.success => 'bien',
      VoiceOutcome.notUnderstood => 'no entendido',
      VoiceOutcome.failed => 'falló${e.reason == null ? '' : ': ${e.reason}'}',
    };
    return '$time · ${e.online ? 'con internet' : 'sin internet'} · $said → $result';
  }
}
