import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/menu_layout.dart';
import '../providers/voice_command_provider.dart';
import '../services/error_handler_service.dart';
import 'sharing_banner.dart';
import 'voice_command_button.dart';

/// Estructura común de la pantalla principal y de los submenús
///
/// - Contenido desplazable: [header] + lista de botones ([children])
/// - Respuesta visible (hora, batería, volumen...) justo encima del footer
/// - Footer fijo con el botón "Mantén presionado para hablar"
/// - Muestra con `ErrorHandlerService` los errores de los comandos
///   (ej. WhatsApp no instalado), solo desde la pantalla visible
///
/// Sin AppBar: la pantalla principal no la necesita y los submenús ponen
/// un botón "Volver" grande en el [header].
class MenuScaffold extends StatefulWidget {
  final Widget header;
  final List<Widget> children;

  const MenuScaffold({
    super.key,
    required this.header,
    required this.children,
  });

  @override
  State<MenuScaffold> createState() => _MenuScaffoldState();
}

class _MenuScaffoldState extends State<MenuScaffold> {
  bool _showingError = false;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<VoiceCommandProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showPendingError());

    final theme = Theme.of(context);
    final response = provider.lastResponse;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SharingBanner(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  MenuLayout.screenPadding,
                  MenuLayout.screenPadding,
                  MenuLayout.screenPadding,
                  24,
                ),
                children: [
                  widget.header,
                  const SizedBox(height: MenuLayout.headerGap),
                  for (var i = 0; i < widget.children.length; i++) ...[
                    if (i > 0) const SizedBox(height: MenuLayout.optionGap),
                    widget.children[i],
                  ],
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.onSurface, width: 2),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Semantics(
                container: true,
                label: 'Hablar con la aplicación',
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (response != null && !provider.isBusy)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        // Sin liveRegion: la app ya lo dice en voz alta
                        child: Text(
                          response,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    const VoiceCommandButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPendingError() async {
    if (!mounted || _showingError) return;
    // Solo la pantalla visible muestra el diálogo
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

    final error = context.read<VoiceCommandProvider>().takePendingError();
    if (error == null) return;

    _showingError = true;
    developer.log('Showing error ${error.code}', name: 'MenuScaffold');
    await ErrorHandlerService.handleError(
      context: context,
      error: error,
      service: 'MenuScaffold',
      canRetry: false,
    );
    _showingError = false;
  }
}
