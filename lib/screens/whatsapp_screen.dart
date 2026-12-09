import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/contact.dart';
import '../providers/contacts_provider.dart';
import '../providers/device_contacts_provider.dart';
import '../services/error_handler_service.dart';
import '../services/tts/tts_service.dart';
import '../services/whatsapp_service.dart';
import '../widgets/accessible_button.dart';
import '../widgets/base_screen_layout.dart';
import '../widgets/numbered_menu_button.dart';
import '../config/app_colors.dart';
import '../config/menu_layout.dart';
import '../widgets/contacts_permission_prompt.dart';
import 'contact_search_screen.dart';

/// Mis contactos de WhatsApp (Feature 5)
///
/// - **Recientes** (los 8 últimos chats abiertos desde la app) arriba, en botones
///   grandes: tocar abre el chat. Se llenan solos, el usuario no guarda nada;
///   mantener pulsado permite quitar uno que no quiera ver.
/// - **Buscar en mis contactos** abre la agenda del teléfono: no se teclea ningún
///   número, se leen del dispositivo.
/// - El permiso de contactos se pide aquí, una sola vez, con una explicación
///   antes del diálogo del sistema.
class WhatsAppScreen extends StatefulWidget {
  const WhatsAppScreen({super.key});

  @override
  State<WhatsAppScreen> createState() => _WhatsAppScreenState();
}

class _WhatsAppScreenState extends State<WhatsAppScreen> {
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Si ya hay permiso, carga la agenda; si no, no pregunta (lo hace el botón)
      context.read<DeviceContactsProvider>().refresh();
      context.read<TTSService>().speak('Mis contactos de WhatsApp.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<ContactsProvider, DeviceContactsProvider>(
      builder: (context, recents, device, _) {
        return BaseScreenLayout(
          title: 'Mis contactos',
          content: _buildContent(recents, device),
          footerActions: device.hasAccess
              ? [
                  AccessibleButton(
                    label: 'Buscar en mis contactos',
                    icon: Icons.search,
                    semanticHint: 'Toca dos veces para buscar un contacto de tu agenda y abrir su chat',
                    onPressed: _openSearch,
                  ),
                ]
              : const [],
        );
      },
    );
  }

  List<Widget> _buildContent(ContactsProvider recents, DeviceContactsProvider device) {
    final onSurface = Theme.of(context).colorScheme.onSurface;

    // Sin permiso: explicar y pedirlo (no se ve nada más hasta decidir)
    if (!device.hasAccess) {
      return [ContactsPermissionPrompt(provider: device)];
    }

    if (recents.isLoading) {
      return const [
        Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
      ];
    }

    return [
      Semantics(
        header: true,
        child: Text(
          'Recientes',
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold, color: onSurface),
        ),
      ),
      const SizedBox(height: 16),
      if (recents.contacts.isEmpty)
        Semantics(
          readOnly: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Icon(Icons.history, size: 64, color: onSurface),
                const SizedBox(height: 16),
                Text(
                  'Aún no has abierto ningún chat',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: onSurface),
                ),
                const SizedBox(height: 8),
                Text(
                  'Busca un contacto de tu agenda y abre su chat. Aparecerá aquí para la próxima vez.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, color: onSurface),
                ),
              ],
            ),
          ),
        )
      else
        // Botones numerados y de colores distintos: 1 es el más reciente
        for (var i = 0; i < recents.contacts.length; i++) ...[
          if (i > 0) const SizedBox(height: MenuLayout.listItemGap),
          NumberedMenuButton(
            number: i + 1,
            label: recents.contacts[i].name,
            subtitle: recents.contacts[i].phoneNumber,
            icon: Icons.chat,
            color: AppColors.contactColor(i),
            hint: 'Toca dos veces para abrir el chat de ${recents.contacts[i].name}. '
                'Mantén presionado para quitarlo de los recientes.',
            onPressed: () => _openChat(recents.contacts[i]),
            onLongPress: () => _confirmRemove(recents.contacts[i]),
          ),
        ],
      if (device.hasLimitedAccess)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            'Solo ves los contactos que compartiste con la aplicación.',
            style: TextStyle(fontSize: 20, color: onSurface),
          ),
        ),
      // Espacio para que el contenido no quede detrás del botón fijo
      const SizedBox(height: 100),
    ];
  }

  void _openSearch() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ContactSearchScreen()),
    );
  }

  Future<void> _openChat(Contact contact) async {
    developer.log('Opening chat for: ${contact.name}', name: 'WhatsAppScreen');

    final tts = context.read<TTSService>();
    final whatsApp = context.read<WhatsAppService>();

    final recents = context.read<ContactsProvider>();

    await tts.speak('Abriendo chat de ${contact.name}');
    try {
      await whatsApp.openChatByPhone(contact.phoneNumber);
      // Sube al principio de los recientes
      await recents.recordChatOpened(
        id: contact.id,
        name: contact.name,
        phoneNumber: contact.phoneNumber,
      );
    } catch (e, stackTrace) {
      developer.log(
        'Failed to open chat',
        name: 'WhatsAppScreen',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        await ErrorHandlerService.handleError(
          context: context,
          error: e,
          service: 'WhatsApp',
        );
      }
    }
  }

  Future<void> _confirmRemove(Contact contact) async {
    final recents = context.read<ContactsProvider>();
    final tts = context.read<TTSService>();

    final remove = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Semantics(
          liveRegion: true,
          child: Text(
            '¿Quitar a ${contact.name} de los recientes?',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
        ),
        content: const Text(
          'Seguirá en la agenda de tu teléfono y podrás volver a abrir su chat.',
          style: TextStyle(fontSize: 22),
        ),
        actions: [
          AccessibleButton(
            label: 'Quitar',
            icon: Icons.delete_outline,
            isDestructive: true,
            semanticHint: 'Toca dos veces para quitarlo de los recientes',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
          const SizedBox(height: 16),
          AccessibleButton(
            label: 'Cancelar',
            icon: Icons.close,
            semanticHint: 'Toca dos veces para dejarlo como está',
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
        ],
      ),
    );

    if (remove == true) {
      final ok = await recents.deleteContact(contact.id);
      if (ok) await tts.speak('${contact.name} ya no está en los recientes');
    }
  }
}
