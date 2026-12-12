import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../config/menu_layout.dart';
import '../models/device_contact.dart';
import '../providers/contacts_provider.dart';
import '../providers/device_contacts_provider.dart';
import '../services/error_handler_service.dart';
import '../services/tts/tts_service.dart';
import '../services/whatsapp_service.dart';
import '../widgets/accessible_button.dart';
import '../widgets/base_screen_layout.dart';
import '../widgets/contacts_permission_prompt.dart';
import '../widgets/numbered_menu_button.dart';
import '../widgets/phone_choice_sheet.dart';

/// Buscar en la agenda del teléfono y abrir el chat de WhatsApp (Feature 5)
///
/// Los contactos se leen del dispositivo: no se teclea ningún número. Al tocar un
/// contacto, **se abre su chat directamente**:
/// - si tiene un único móvil (o un único número), se usa ese;
/// - si no, antes se pregunta cuál (botones grandes).
///
/// Cada chat abierto se anota solo en los **recientes** de "Mis contactos".
///
/// [initialQuery] se usa desde la voz ("chat de María" con varios resultados): la
/// pantalla se abre ya filtrada para elegir.
class ContactSearchScreen extends StatefulWidget {
  final String? initialQuery;

  const ContactSearchScreen({super.key, this.initialQuery});

  @override
  State<ContactSearchScreen> createState() => _ContactSearchScreenState();
}

class _ContactSearchScreenState extends State<ContactSearchScreen> {
  /// Máximo de resultados dibujados a la vez (la agenda puede tener cientos)
  static const int _maxResults = 30;

  late final TextEditingController _controller;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery?.trim() ?? '';
    _controller = TextEditingController(text: _query);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Se vuelve a leer la agenda al abrir: un contacto guardado con la app
      // abierta tiene que aparecer sin reiniciarla
      context.read<DeviceContactsProvider>().refresh();
      context.read<TTSService>().speak(
            _query.isEmpty
                ? 'Busca un contacto de tu agenda.'
                : 'Elige el contacto.',
          );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DeviceContactsProvider>(
      builder: (context, provider, _) {
        return BaseScreenLayout(
          title: 'Buscar contacto',
          content: provider.hasAccess
              ? _buildSearch(provider)
              : [ContactsPermissionPrompt(provider: provider)],
        );
      },
    );
  }

  List<Widget> _buildSearch(DeviceContactsProvider provider) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final results = provider.search(_query);
    final shown = results.take(_maxResults).toList();

    return [
      Semantics(
        textField: true,
        label: 'Buscar contacto por nombre',
        child: TextField(
          controller: _controller,
          style: const TextStyle(fontSize: 26),
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            labelText: 'Nombre del contacto',
            prefixIcon: Icon(Icons.search, size: 32),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
      ),
      const SizedBox(height: 16),
      if (provider.hasLimitedAccess)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            'Solo ves los contactos que compartiste con la aplicación.',
            style: TextStyle(fontSize: 20, color: onSurface),
          ),
        ),
      if (provider.isLoading)
        const Center(child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ))
      else if (provider.error != null)
        Text(provider.error!, style: TextStyle(fontSize: 22, color: Theme.of(context).colorScheme.error))
      else if (shown.isEmpty)
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              _query.isEmpty
                  ? 'No hay contactos con número de teléfono.'
                  : 'No encontré ningún contacto que se llame "$_query".',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, color: onSurface),
            ),
          ),
        )
      else ...[
        Semantics(
          liveRegion: true,
          child: Text(
            results.length == 1 ? '1 contacto' : '${results.length} contactos',
            style: TextStyle(fontSize: 20, color: onSurface),
          ),
        ),
        const SizedBox(height: 8),
        // Cada resultado: número, color distinto y botón grande
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const SizedBox(height: MenuLayout.listItemGap),
          NumberedMenuButton(
            number: i + 1,
            label: shown[i].name,
            subtitle: shown[i].phones.length == 1
                ? shown[i].phones.first.international
                : '${shown[i].phones.length} números',
            icon: Icons.chat,
            color: AppColors.contactColor(i),
            hint: 'Toca dos veces para abrir el chat de ${shown[i].name} en WhatsApp',
            onPressed: () => _onContactTap(shown[i]),
          ),
        ],
        if (results.length > shown.length)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Hay más contactos. Escribe más letras del nombre para verlos.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, color: onSurface),
            ),
          ),
      ],
    ];
  }

  // ========================================
  // Elegir número y acción
  // ========================================

  Future<void> _onContactTap(DeviceContact contact) async {
    final phone = contact.autoPhone ?? await _choosePhone(contact);
    if (phone == null || !mounted) return;
    await _openChat(contact, phone);
  }

  /// "¿Cuál número uso?" cuando hay varios móviles o ningún móvil
  Future<DevicePhone?> _choosePhone(DeviceContact contact) {
    return PhoneChoiceSheet.show(
      context,
      contact: contact,
      tts: context.read<TTSService>(),
    );
  }

  Future<void> _openChat(DeviceContact contact, DevicePhone phone) async {
    final tts = context.read<TTSService>();
    final whatsApp = context.read<WhatsAppService>();
    final recents = context.read<ContactsProvider>();

    await tts.speak('Abriendo chat de ${contact.name}');
    try {
      await whatsApp.openChatByPhone(phone.international);
      // Queda en "Recientes" sin que el usuario haga nada
      await recents.recordChatOpened(
        id: contact.id,
        name: contact.name,
        phoneNumber: phone.international,
      );
    } catch (e, stackTrace) {
      developer.log(
        'Failed to open chat',
        name: 'ContactSearchScreen',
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
}
