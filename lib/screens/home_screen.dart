import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../models/home_menu.dart';
import '../models/phone_check.dart';
import '../providers/phone_status_provider.dart';
import '../providers/voice_command_provider.dart';
import '../services/menu_navigator.dart';
import '../services/tts/tts_service.dart';
import '../utils/app_haptics.dart';
import '../widgets/accessible_button.dart';
import '../widgets/assistant_listen_trigger.dart';
import '../widgets/menu_scaffold.dart';
import '../widgets/numbered_menu_button.dart';
import 'menu_category_screen.dart';
import 'phone_status_screen.dart';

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

class _HomeScreenState extends State<HomeScreen> implements MenuHost {
  late final MenuNavigator _navigator;

  // --- MenuHost: "abre la opción 4" por voz abre esa categoría ---
  @override
  int? get category => null;

  @override
  String get where => 'el menú';

  @override
  bool get isCurrent => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  @override
  MenuPressResult press(int number, {int? action}) {
    final categories = HomeMenu.categories;
    if (number < 1 || number > categories.length) {
      return MenuPressResult(MenuPressKind.noSuchOption, count: categories.length);
    }
    _openCategory(number, categories[number - 1]);
    return MenuPressResult.opened;
  }

  @override
  void dispose() {
    _navigator.unregister(this);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _navigator = context.read<VoiceCommandProvider>().menuNavigator..register(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Los comandos de voz que abren pantallas usan este Navigator
      context.read<VoiceCommandProvider>().setNavigationCallback((screen) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
      });
      _requestPermissionsAtStartup();
      // Si la app se acaba de actualizar, lo dice (una sola vez)
      unawaited(context.read<VoiceCommandProvider>().announceUpdateIfDone());
    });
  }

  /// Primera vez que se abre la app: pide los permisos del sistema, uno tras
  /// otro (micrófono, contactos, fotos, avisos). Si falta la accesibilidad,
  /// lo explica al final. Las veces siguientes solo actualiza el estado.
  Future<void> _requestPermissionsAtStartup() async {
    try {
      final status = context.read<PhoneStatusProvider>();
      final tts = context.read<TTSService>();

      if (!await status.willRequestAtStartup()) {
        await status.refresh();
        return;
      }

      await tts.speak(
        'Voy a pedirte unos permisos para que la aplicación funcione. '
        'En cada aviso, toca Permitir.',
      );
      final needsAccessibility = await status.requestAtStartup();
      if (needsAccessibility && mounted) await _explainAccessibility();
    } catch (e) {
      // Sin plugins (tests) o error de plataforma: "Estado del teléfono"
      // permite pedirlos después, uno a uno
      developer.log('Startup permissions failed', name: 'HomeScreen', error: e);
    }
  }

  Future<void> _explainAccessibility() async {
    final status = context.read<PhoneStatusProvider>();
    final activate = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Semantics(
          header: true,
          child: const Text('Un último paso', style: TextStyle(fontSize: 28)),
        ),
        content: const Text(
          'Para que tu familiar pueda tocar la pantalla a distancia, hay que '
          'activar una opción en Ajustes. Quien te ayude puede hacerlo ahora.',
          style: TextStyle(fontSize: 24),
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          AccessibleButton(
            label: 'Activar ahora',
            icon: Icons.settings_accessibility,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
          const SizedBox(height: 8),
          AccessibleButton(
            label: 'Más tarde',
            backgroundColor: AppColors.menuBack,
            onPressed: () => Navigator.of(dialogContext).pop(false),
          ),
        ],
      ),
    );
    if (activate == true) {
      await status.openSettings(PhoneCheckId.accessibility);
    }
  }

  void _openPhoneStatus() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const PhoneStatusScreen()),
    );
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

    // El asistente digital (pulsación larga del botón de encendido) abre lamb ya escuchando
    return AssistantListenTrigger(
      onTrigger: _listenNow,
      child: MenuScaffold(
        // Solo el título: así las 4 opciones caben sin desplazarse. La
        // instrucción ya está en el botón de voz; TalkBack la lee como pista.
        header: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                container: true,
                header: true,
                hint: 'Toca un número, o mantén presionado el botón de abajo para hablar',
                child: Text(
                  '¿Qué necesitas?',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w900,
                    color: onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _PhoneStatusButton(onPressed: _openPhoneStatus),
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
      ),
    );
  }

  /// Lo pidió el sistema (asistente digital): se vuelve al menú principal, donde se ve
  /// el botón de voz, y se escucha sin tener que mantener nada pulsado
  void _listenNow() {
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    AppHaptics.strong();
    unawaited(context.read<VoiceCommandProvider>().startListeningHandsFree());
  }
}

/// Botón de información de la cabecera (arriba a la derecha): abre "Estado del
/// teléfono", para quien ayuda al usuario. Un punto rojo avisa si falta algo.
class _PhoneStatusButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _PhoneStatusButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasMissing = context.select<PhoneStatusProvider, bool>((p) => p.hasMissing);

    return Semantics(
      // Nodo propio: si no, TalkBack lo funde con el título y no se puede enfocar
      container: true,
      button: true,
      label: 'Estado del teléfono, para quien ayuda',
      value: hasMissing ? 'Falta activar algo' : null,
      hint: 'Toca dos veces para ver los permisos y ajustes',
      excludeSemantics: true,
      onTap: onPressed,
      child: Tooltip(
        message: 'Estado del teléfono',
        child: InkWell(
          key: const ValueKey('phone-status-button'),
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: theme.colorScheme.onSurface, width: 3),
                  ),
                  child: Icon(
                    Icons.info_outline,
                    size: 36,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (hasMissing)
                  Positioned(
                    top: 2,
                    right: 2,
                    child: Container(
                      key: const ValueKey('phone-status-missing-dot'),
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: AppColors.statusMissing,
                        shape: BoxShape.circle,
                        border: Border.all(color: theme.colorScheme.surface, width: 2),
                      ),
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
