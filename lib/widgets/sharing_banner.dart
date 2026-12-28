import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../providers/remote_control_provider.dart';
import '../screens/remote_control_host_screen.dart';

/// Aviso fijo, en todos los menús, mientras hay una sesión de "Compartir
/// pantalla" en marcha: así quien usa la aplicación nunca comparte sin saberlo.
///
/// Una sola línea, rojo (como el indicador de Android) y **todo el aviso es el
/// botón**: tocarlo abre la pantalla de la sesión (código y "Terminar Sesión").
/// Sin botón aparte ni más texto: quien ve poco no lo necesita.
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

    return Semantics(
      button: true,
      container: true,
      label: 'Compartiendo pantalla. Toca dos veces para ver la sesión o terminarla',
      excludeSemantics: true,
      child: Material(
        color: AppColors.error,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const RemoteControlHostScreen()),
          ),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.screen_share, size: 32, color: AppColors.onError),
                SizedBox(width: 12),
                Flexible(
                  child: Text(
                    'Compartiendo pantalla',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: AppColors.onError,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
