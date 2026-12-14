import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../config/menu_layout.dart';
import '../models/home_menu.dart';
import '../providers/voice_command_provider.dart';
import '../services/menu_navigator.dart';
import '../services/tts/tts_service.dart';
import '../utils/app_haptics.dart';
import '../widgets/menu_scaffold.dart';
import '../widgets/no_break_text.dart';
import '../widgets/numbered_menu_button.dart';

/// Submenú de una opción de la pantalla principal (ej. "1 · Asistencia")
///
/// - Botón "Volver" grande arriba (en lugar de la flecha pequeña del AppBar)
/// - Título con el número de la opción, para saber siempre dónde se está
/// - Opciones numeradas del color de la categoría
/// - Al entrar, si TalkBack no está activo, lee el contenido:
///   "Asistencia. 1, compartir pantalla. 2, tutorial. 3, leer mis fotos."
///   (con TalkBack no hace falta: lo lee el propio lector de pantalla)
/// - Cada botón ejecuta lo mismo que su comando de voz
///   (`VoiceCommandProvider.runCommand`)
class MenuCategoryScreen extends StatefulWidget {
  /// Número de la opción en la pantalla principal
  final int number;
  final MenuCategory category;

  const MenuCategoryScreen({
    super.key,
    required this.number,
    required this.category,
  });

  @override
  State<MenuCategoryScreen> createState() => _MenuCategoryScreenState();
}

class _MenuCategoryScreenState extends State<MenuCategoryScreen> implements MenuHost {
  late final TTSService _tts;
  late final VoiceCommandProvider _provider;

  // --- MenuHost: "abre la opción 2" por voz pulsa esa opción de la categoría ---
  @override
  int? get category => widget.number;

  @override
  String get where => widget.category.label;

  @override
  bool get isCurrent => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  @override
  MenuPressResult press(int number, {int? action}) =>
      pressInCategory(widget.category, number, action: action);

  @override
  void initState() {
    super.initState();
    _tts = context.read<TTSService>();
    _provider = context.read<VoiceCommandProvider>();
    _provider.menuNavigator.register(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _announce());
  }

  void _announce() {
    if (!mounted) return;
    // Con TalkBack activo, el lector de pantalla ya anuncia el contenido
    if (MediaQuery.of(context).accessibleNavigation) return;
    unawaited(_speak(HomeMenu.spokenCategory(widget.category)));
  }

  Future<void> _speak(String text) async {
    try {
      await _tts.speak(text);
    } catch (e) {
      developer.log('TTS failed', name: 'MenuCategoryScreen', error: e);
    }
  }

  @override
  void dispose() {
    _provider.menuNavigator.unregister(this);
    // Al volver: dejar de leer el submenú y ocultar su última respuesta.
    // Fuera del frame actual (el árbol está bloqueado durante dispose).
    final provider = _provider;
    final tts = _tts;
    scheduleMicrotask(() {
      provider.clearLastResponse();
      if (tts.isSpeaking) unawaited(tts.stop());
    });
    super.dispose();
  }

  void _run(MenuAction action) {
    unawaited(_provider.runCommand(action.command));
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.select<VoiceCommandProvider, bool>((p) => p.isBusy);
    final category = widget.category;

    return MenuScaffold(
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _BackButton(),
          const SizedBox(height: MenuLayout.backToTitleGap),
          _CategoryTitle(number: widget.number, category: category),
        ],
      ),
      children: [
        for (var i = 0; i < category.entries.length; i++)
          if (category.entries[i].isSingleAction)
            NumberedMenuButton(
              number: i + 1,
              label: category.entries[i].displayLabel,
              icon: category.entries[i].displayIcon,
              color: category.color,
              hint: category.entries[i].allActions.single.hint,
              onPressed: busy
                  ? null
                  : () => _run(category.entries[i].allActions.single),
            )
          else
            NumberedMenuActionRow(
              number: i + 1,
              entry: category.entries[i],
              color: category.color,
              onAction: busy ? null : _run,
            ),
      ],
    );
  }
}

/// "← Volver" grande, de 80 dp, con texto (no solo una flecha)
class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    final highContrast = Theme.of(context).brightness == Brightness.dark;
    final background =
        highContrast ? AppColors.highContrastBackground : AppColors.menuBack;
    final foreground =
        highContrast ? AppColors.highContrastAccent : AppColors.onCategory;

    void goBack() {
      AppHaptics.tap();
      Navigator.of(context).maybePop();
    }

    return Semantics(
      container: true,
      button: true,
      label: 'Volver',
      hint: 'Toca dos veces para volver al menú principal',
      excludeSemantics: true,
      onTap: goBack,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTapDown: (_) => AppHaptics.tap(),
          onTap: () => Navigator.of(context).maybePop(),
          child: Container(
            constraints: const BoxConstraints(minHeight: 80),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: highContrast
                  ? Border.all(color: AppColors.highContrastBorder, width: 4)
                  : null,
            ),
            child: Row(
              children: [
                Icon(Icons.arrow_back, size: 40, color: foreground),
                const SizedBox(width: 16),
                Text(
                  'Volver',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: foreground,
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

/// "[1] Asistencia" en el color de la categoría
class _CategoryTitle extends StatelessWidget {
  final int number;
  final MenuCategory category;

  const _CategoryTitle({required this.number, required this.category});

  @override
  Widget build(BuildContext context) {
    final highContrast = Theme.of(context).brightness == Brightness.dark;
    final color = highContrast ? AppColors.highContrastAccent : category.color;
    final onColor =
        highContrast ? AppColors.highContrastOnAccent : AppColors.onCategory;

    return Semantics(
      container: true,
      header: true,
      label: 'Opción $number, ${category.label}',
      excludeSemantics: true,
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w900,
                color: onColor,
              ),
            ),
          ),
          const SizedBox(width: 16),
          Icon(category.icon, size: 40, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: NoBreakText(
              category.label,
              style: TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w900,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
