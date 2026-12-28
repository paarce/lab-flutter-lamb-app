import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../providers/remote_control_provider.dart';
import '../screens/remote_control_host_screen.dart';

/// Aviso fijo, en todos los menús, mientras hay una sesión de "Compartir
/// pantalla" en marcha: así quien usa la aplicación nunca comparte sin saberlo.
///
/// "Ver" abre la pantalla de la sesión (código, estado y "Terminar Sesión").
class SharingBanner extends StatelessWidget {
  const SharingBanner({super.key});

  /// ¿Hay una sesión en marcha (o empezando)?
  static bool isActive(RemoteControlStatus status) =>
      status != RemoteControlStatus.idle &&
      status != RemoteControlStatus.ended &&
      status != RemoteControlStatus.error;

  @override
  Widget build(BuildContext context) {
    final RemoteControlProvider provider;
    try {
      provider = context.watch<RemoteControlProvider>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    if (!isActive(provider.status)) return const SizedBox.shrink();

    final connected = provider.status == RemoteControlStatus.connected;
    final text = connected
        ? 'Tu familiar puede ver tu pantalla'
        : 'Compartir pantalla: esperando a tu familiar';

    return Semantics(
      container: true,
      label: '$text. Botón Ver, para ver o terminar la sesión',
      child: Container(
        width: double.infinity,
        color: AppColors.voiceOffline,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            const Icon(Icons.screen_share, size: 32, color: AppColors.onVoiceOffline),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.onVoiceOffline,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Semantics(
              button: true,
              label: 'Ver la sesión de compartir pantalla',
              excludeSemantics: true,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(88, 64),
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.voiceOffline,
                ),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const RemoteControlHostScreen()),
                ),
                child: const Text('Ver', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
