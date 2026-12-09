import 'package:flutter/material.dart';

import '../providers/device_contacts_provider.dart';
import '../services/device_contacts_service.dart';
import 'accessible_button.dart';

/// Explica por qué hace falta el permiso de contactos y lo pide
///
/// Se muestra **antes** del diálogo del sistema: el usuario lee (o escucha) para
/// qué se usa y pulsa un botón grande. Es la única vez que se pide: si se
/// concede, no vuelve a aparecer; si se deniega, se ofrece abrir Ajustes.
class ContactsPermissionPrompt extends StatelessWidget {
  final DeviceContactsProvider provider;

  const ContactsPermissionPrompt({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final access = provider.access;
    final blocked = access == ContactsAccess.permanentlyDenied ||
        access == ContactsAccess.restricted;

    final String message;
    if (access == ContactsAccess.restricted) {
      message = 'Este teléfono no permite que la aplicación vea tus contactos.';
    } else if (blocked) {
      message = 'Sin permiso no puedo ver tus contactos. '
          'Puedes activarlo en Ajustes.';
    } else {
      message = 'Para abrir el chat de tus contactos necesito ver tu agenda. '
          'Los contactos no salen del teléfono.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Icon(Icons.contacts, size: 80, color: onSurface),
        const SizedBox(height: 24),
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, color: onSurface),
          ),
        ),
        const SizedBox(height: 32),
        if (blocked && access != ContactsAccess.restricted) ...[
          AccessibleButton(
            label: 'Abrir Ajustes',
            icon: Icons.settings,
            semanticHint: 'Toca dos veces para abrir los ajustes y dar permiso de contactos',
            onPressed: provider.openSettings,
          ),
          const SizedBox(height: 16),
          AccessibleButton(
            label: 'Ya lo activé',
            icon: Icons.refresh,
            semanticHint: 'Toca dos veces para volver a intentarlo',
            onPressed: provider.refresh,
          ),
        ] else if (!blocked)
          AccessibleButton(
            label: 'Permitir ver contactos',
            icon: Icons.check_circle_outline,
            semanticHint: 'Toca dos veces para dar permiso de contactos',
            onPressed: provider.requestAccess,
          ),
      ],
    );
  }
}
