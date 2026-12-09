import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/device_contact.dart';
import '../providers/contacts_provider.dart';
import '../providers/device_contacts_provider.dart';
import '../services/error_handler_service.dart';
import '../services/tts/tts_service.dart';
import '../services/whatsapp_service.dart';
import '../widgets/accessible_button.dart';
import '../widgets/base_screen_layout.dart';
import '../widgets/contacts_permission_prompt.dart';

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
      context.read<DeviceContactsProvider>().ensureLoaded();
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
        for (final contact in shown)
          _DeviceContactCard(
            contact: contact,
            onTap: () => _onContactTap(contact),
          ),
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

  /// "¿A cuál número?" cuando hay varios móviles o ningún móvil
  Future<DevicePhone?> _choosePhone(DeviceContact contact) {
    return showModalBottomSheet<DevicePhone>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  '${contact.name} tiene varios números. ¿Cuál uso?',
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 16),
              for (final phone in contact.phoneChoices) ...[
                AccessibleButton(
                  label: '${phone.label ?? 'Número'}: ${phone.international}',
                  icon: Icons.phone,
                  semanticHint: 'Toca dos veces para usar este número',
                  onPressed: () => Navigator.of(sheetContext).pop(phone),
                ),
                const SizedBox(height: 16),
              ],
              AccessibleButton(
                label: 'Cancelar',
                icon: Icons.close,
                semanticHint: 'Toca dos veces para volver sin elegir',
                onPressed: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        ),
      ),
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

/// Tarjeta de un contacto de la agenda (botón grande, ≥ 80 dp)
class _DeviceContactCard extends StatelessWidget {
  final DeviceContact contact;
  final VoidCallback onTap;

  const _DeviceContactCard({
    required this.contact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phones = contact.phones.length == 1
        ? contact.phones.first.international
        : '${contact.phones.length} números';

    return Semantics(
      button: true,
      label: '${contact.name}. $phones',
      hint: 'Toca dos veces para abrir el chat de ${contact.name} en WhatsApp',
      excludeSemantics: true,
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 88),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        contact.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        phones,
                        style: TextStyle(
                          fontSize: 20,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, size: 36, color: theme.colorScheme.onSurface),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
