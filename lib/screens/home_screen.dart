import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../models/home_menu.dart';
import '../providers/voice_command_provider.dart';
import '../services/error_handler_service.dart';
import '../widgets/menu_scaffold.dart';
import '../widgets/numbered_menu_button.dart';
import 'menu_category_screen.dart';

/// Pantalla principal (Funcionalidad 3.1): menú numerado + botón de voz
///
/// Como el menú de una centralita: "toca 1 y luego 3" lleva siempre al
/// mismo sitio, y un familiar puede guiar al usuario por teléfono.
///
/// ```
/// ¿Qué necesitas?
///  1 · Asistencia      >
///  2 · Información     >
///  3 · WhatsApp        >
///  4 · Configuración   >
/// [ Mantén presionado para hablar ]   ← fijo
/// ```
///
/// El menú sale de [HomeMenu]. Sin barra superior: es la primera pantalla
/// y no hay nada a lo que volver.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Los comandos de voz que abren pantallas usan este Navigator
      context.read<VoiceCommandProvider>().setNavigationCallback((screen) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
      });
      _checkMicrophonePermission();
    });
  }

  /// Pide el permiso de micrófono al abrir la app (para el botón de voz)
  Future<void> _checkMicrophonePermission() async {
    try {
      final status = await Permission.microphone.status;
      if (status.isGranted) return;

      final result = await Permission.microphone.request();
      if (!result.isGranted && mounted) {
        await ErrorHandlerService.handleError(
          context: context,
          error: Exception('Permiso de micrófono denegado'),
          service: 'HomeScreen',
          canRetry: false,
        );
      }
    } catch (e) {
      // Sin plugin de permisos (tests) o error de plataforma: el botón de voz
      // volverá a pedirlo al usarse
      developer.log(
        'Microphone permission check failed',
        name: 'HomeScreen',
        error: e,
      );
    }
  }

  void _openCategory(int number, MenuCategory category) {
    context.read<VoiceCommandProvider>().clearLastResponse();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MenuCategoryScreen(number: number, category: category),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.select<VoiceCommandProvider, bool>((p) => p.isBusy);
    final onSurface = Theme.of(context).colorScheme.onSurface;

    return MenuScaffold(
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              '¿Qué necesitas?',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w900,
                color: onSurface,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Toca un número, o mantén presionado el botón de abajo para hablar.',
            style: TextStyle(fontSize: 24, color: onSurface),
          ),
        ],
      ),
      children: [
        for (var i = 0; i < HomeMenu.categories.length; i++)
          NumberedMenuButton(
            number: i + 1,
            label: HomeMenu.categories[i].label,
            icon: HomeMenu.categories[i].icon,
            color: HomeMenu.categories[i].color,
            hint: 'Toca dos veces para ver: '
                '${HomeMenu.categories[i].contentsSummary}',
            opensSubmenu: true,
            onPressed:
                busy ? null : () => _openCategory(i + 1, HomeMenu.categories[i]),
          ),
      ],
    );
  }
}
