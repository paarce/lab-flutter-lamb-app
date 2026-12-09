import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import '../config/menu_layout.dart';
import '../models/home_menu.dart';
import '../utils/app_haptics.dart';
import 'no_break_text.dart';

/// Colores de un botón del menú según el tema
///
/// Tema normal: fondo del color de la categoría con texto blanco.
/// Alto contraste: fondo negro, borde blanco grueso y texto amarillo (el
/// color de la categoría no se usa: el número, el icono y el texto bastan).
class _MenuColors {
  final Color background;
  final Color foreground;
  final Color badgeBackground;
  final Color badgeForeground;
  final BoxBorder? border;

  const _MenuColors({
    required this.background,
    required this.foreground,
    required this.badgeBackground,
    required this.badgeForeground,
    this.border,
  });

  factory _MenuColors.of(BuildContext context, Color color) {
    final highContrast = Theme.of(context).brightness == Brightness.dark;
    if (highContrast) {
      return _MenuColors(
        background: AppColors.highContrastBackground,
        foreground: AppColors.highContrastAccent,
        badgeBackground: AppColors.highContrastAccent,
        badgeForeground: AppColors.highContrastOnAccent,
        border: Border.all(color: AppColors.highContrastBorder, width: 4),
      );
    }
    return _MenuColors(
      background: color,
      foreground: AppColors.onCategory,
      badgeBackground: AppColors.onCategory,
      badgeForeground: color,
    );
  }
}

/// Círculo con el número de la opción ("1", "2"...)
class _NumberBadge extends StatelessWidget {
  final int number;
  final _MenuColors colors;

  const _NumberBadge({required this.number, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.badgeBackground,
        shape: BoxShape.circle,
      ),
      child: Text(
        '$number',
        style: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w900,
          color: colors.badgeForeground,
        ),
      ),
    );
  }
}

/// Botón numerado de ancho completo: [número] icono Texto  >
///
/// TalkBack lo anuncia como "Opción 1, Asistencia" con su sugerencia.
/// Vibra al poner el dedo (feedback inmediato para baja visión).
class NumberedMenuButton extends StatelessWidget {
  final int number;
  final String label;
  final IconData icon;
  final Color color;
  final String hint;
  final VoidCallback? onPressed;

  /// Texto pequeño bajo el título (por ejemplo, el teléfono de un contacto)
  final String? subtitle;

  /// Pulsación larga (por ejemplo, quitar un contacto reciente)
  final VoidCallback? onLongPress;

  /// Muestra ">" cuando el botón abre otro menú
  final bool opensSubmenu;

  const NumberedMenuButton({
    super.key,
    required this.number,
    required this.label,
    required this.icon,
    required this.color,
    required this.hint,
    required this.onPressed,
    this.subtitle,
    this.onLongPress,
    this.opensSubmenu = false,
  });

  void _activate() {
    AppHaptics.tap();
    onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = _MenuColors.of(context, color);
    final enabled = onPressed != null;

    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: 'Opción $number, $label',
      hint: hint,
      excludeSemantics: true,
      onTap: enabled ? _activate : null,
      onLongPress: enabled ? onLongPress : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Material(
          color: colors.background,
          borderRadius: BorderRadius.circular(16),
          elevation: 3,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTapDown: enabled ? (_) => AppHaptics.tap() : null,
            onTap: enabled ? () => onPressed!() : null,
            onLongPress: enabled ? onLongPress : null,
            child: Container(
              constraints:
                  const BoxConstraints(minHeight: MenuLayout.optionMinHeight),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                border: colors.border,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  _NumberBadge(number: number, colors: colors),
                  const SizedBox(width: 16),
                  Icon(icon, size: 36, color: colors.foreground),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        NoBreakText(
                          label,
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                            color: colors.foreground,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 22, color: colors.foreground),
                          ),
                      ],
                    ),
                  ),
                  if (opensSubmenu)
                    Icon(Icons.chevron_right, size: 40, color: colors.foreground),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opción numerada con varias acciones en la misma fila
/// (ej. "1 · Volumen de la voz": [Bajar] [Subir])
class NumberedMenuActionRow extends StatelessWidget {
  final int number;
  final MenuEntry entry;
  final Color color;

  /// Se llama con la acción pulsada; `null` deshabilita los botones
  final void Function(MenuAction action)? onAction;

  const NumberedMenuActionRow({
    super.key,
    required this.number,
    required this.entry,
    required this.color,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final colors = _MenuColors.of(context, color);
    final enabled = onAction != null;

    return Semantics(
      container: true,
      label: 'Opción $number, ${entry.displayLabel}',
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(16),
            border: colors.border,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(
                child: Row(
                  children: [
                    _NumberBadge(number: number, colors: colors),
                    const SizedBox(width: 16),
                    Icon(entry.displayIcon, size: 36, color: colors.foreground),
                    const SizedBox(width: 12),
                    Expanded(
                      child: NoBreakText(
                        entry.displayLabel,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: colors.foreground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < entry.allActions.length; i++) ...[
                    if (i > 0) const SizedBox(width: MenuLayout.rowActionGap),
                    Expanded(
                      child: _RowActionButton(
                        action: entry.allActions[i],
                        colors: colors,
                        onPressed: enabled
                            ? () => onAction!(entry.allActions[i])
                            : null,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón dentro de una fila de acciones: fondo claro sobre el color de la
/// categoría (mismo contraste, colores invertidos)
class _RowActionButton extends StatelessWidget {
  final MenuAction action;
  final _MenuColors colors;
  final VoidCallback? onPressed;

  const _RowActionButton({
    required this.action,
    required this.colors,
    required this.onPressed,
  });

  void _activate() {
    AppHaptics.tap();
    onPressed?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      button: true,
      enabled: onPressed != null,
      label: action.accessibleLabel,
      hint: action.hint,
      excludeSemantics: true,
      onTap: onPressed != null ? _activate : null,
      child: Material(
        color: colors.badgeBackground,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTapDown: onPressed != null ? (_) => AppHaptics.tap() : null,
          onTap: onPressed,
          child: SizedBox(
            height: 84,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(action.icon, size: 36, color: colors.badgeForeground),
                    const SizedBox(width: 8),
                    Text(
                      action.label,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: colors.badgeForeground,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
