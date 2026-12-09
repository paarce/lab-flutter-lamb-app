import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_colors.dart';
import '../config/menu_layout.dart';
import '../models/device_contact.dart';
import '../services/tts/tts_service.dart';
import 'accessible_button.dart';
import 'numbered_menu_button.dart';

/// "¿Qué número uso?" cuando un contacto tiene varios y ninguno es claramente
/// su móvil
///
/// Pensado para baja visión:
/// - **Sin botón "Cancelar"**: se cierra tocando fuera o deslizando hacia abajo.
/// - Cada número es un botón grande **numerado** (1, 2, 3...) y de **un color
///   distinto**, como las demás listas de la app.
/// - Un botón de **otro color** (gris, no numerado), **fijo abajo** mientras las
///   opciones se desplazan, **lee las opciones en voz alta**. También se leen solas al abrir, salvo con TalkBack activo (que ya
///   lo lee él).
///
/// Devuelve el [DevicePhone] elegido, o `null` si se cierra sin elegir.
///
/// **Formas de cerrarlo** (ninguna necesita un botón):
/// - tocar fuera del panel;
/// - el botón Atrás de Android o el gesto de volver de Android;
/// - **deslizar desde el borde izquierdo hacia la derecha** (el gesto de volver
///   de iOS). iOS solo da ese gesto a las pantallas, no a los paneles
///   emergentes, así que con un `showModalBottomSheet` normal no hacía nada: por
///   eso el panel es una ruta propia con su propia zona de gesto.
class PhoneChoiceSheet extends StatefulWidget {
  final DeviceContact contact;
  final TTSService tts;

  const PhoneChoiceSheet({super.key, required this.contact, required this.tts});

  /// Abre el panel y devuelve el número elegido
  static Future<DevicePhone?> show(
    BuildContext context, {
    required DeviceContact contact,
    required TTSService tts,
  }) {
    // Sin teclado detrás: el buscador no debe quedarse con el foco
    FocusManager.instance.primaryFocus?.unfocus();

    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return showGeneralDialog<DevicePhone>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Cerrar',
      barrierColor: Colors.black54,
      transitionDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
      pageBuilder: (dialogContext, _, __) => _SheetFrame(
        child: PhoneChoiceSheet(contact: contact, tts: tts),
      ),
      transitionBuilder: (context, animation, _, child) => SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
            .animate(CurvedAnimation(parent: animation, curve: Curves.easeOut)),
        child: child,
      ),
    );
  }

  /// Dígito a dígito, para que la voz no lea "cuatrocientos catorce millones...".
  /// Si empieza por "+" dice "más": así se entiende que lo primero es el
  /// prefijo del país ("más 5 8, 4 1 4 ...").
  static String spokenNumber(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '').split('').join(' ');
    final hasPlus = RegExp(r'^[^\d]*\+').hasMatch(raw);
    return hasPlus ? 'más $digits' : digits;
  }

  @override
  State<PhoneChoiceSheet> createState() => _PhoneChoiceSheetState();
}

class _PhoneChoiceSheetState extends State<PhoneChoiceSheet> {
  List<DevicePhone> get _choices => widget.contact.phoneChoices;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Con TalkBack activo, el lector de pantalla ya lo lee
      if (MediaQuery.of(context).accessibleNavigation) return;
      _readAloud();
    });
  }

  @override
  void dispose() {
    // Dejar de leer al cerrar (al elegir un número o al tocar fuera)
    if (widget.tts.isSpeaking) unawaited(widget.tts.stop());
    super.dispose();
  }

  /// "María tiene varios números. Opción 1, Móvil, 0 4 1 4... Opción 2, ..."
  String get spokenText {
    final options = [
      for (var i = 0; i < _choices.length; i++)
        'Opción ${i + 1}, ${_choices[i].label ?? 'número'}, ${PhoneChoiceSheet.spokenNumber(_choices[i].raw)}.',
    ];
    return '${widget.contact.name} tiene varios números. Elige uno. ${options.join(' ')}';
  }

  Future<void> _readAloud() async {
    try {
      await widget.tts.speak(spokenText);
    } catch (_) {
      // La voz no debe impedir elegir
    }
  }

  @override
  Widget build(BuildContext context) {
    final highContrast = Theme.of(context).brightness == Brightness.dark;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    // Título y opciones se desplazan; el botón de escuchar queda FIJO abajo, a
    // mano aunque haya muchos números
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      '${widget.contact.name} tiene varios números. ¿Cuál uso?',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  for (var i = 0; i < _choices.length; i++) ...[
                    if (i > 0) const SizedBox(height: MenuLayout.listItemGap),
                    NumberedMenuButton(
                      number: i + 1,
                      label: _choices[i].raw,
                      subtitle: _choices[i].label ?? 'Número',
                      icon: Icons.phone,
                      color: AppColors.contactColor(i),
                      hint: 'Toca dos veces para usar este número',
                      onPressed: () => Navigator.of(context).pop(_choices[i]),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // Fijo abajo. De otro color (gris) y sin número: no es una opción
          Container(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border(top: BorderSide(color: onSurface.withValues(alpha: 0.3))),
            ),
            child: AccessibleButton(
              label: 'Escuchar opciones',
              icon: Icons.volume_up,
              backgroundColor:
                  highContrast ? AppColors.highContrastBorder : AppColors.menuBack,
              textColor:
                  highContrast ? AppColors.highContrastOnAccent : AppColors.onCategory,
              semanticHint: 'Toca dos veces para escuchar los números y su orden',
              onPressed: _readAloud,
            ),
          ),
        ],
      ),
    );
  }
}

/// Panel inferior (como un bottom sheet) con la zona de gesto de volver
class _SheetFrame extends StatelessWidget {
  final Widget child;

  const _SheetFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.9;

    return Stack(
      children: [
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              elevation: 8,
              clipBehavior: Clip.antiAlias,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: child,
            ),
          ),
        ),
        const Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: _EdgeSwipeBack.width,
          child: _EdgeSwipeBack(),
        ),
      ],
    );
  }
}

/// Deslizar desde el borde izquierdo hacia la derecha cierra el panel
///
/// Es "translúcida": un toque en esta franja sigue llegando al fondo oscuro, que
/// también cierra el panel.
class _EdgeSwipeBack extends StatefulWidget {
  /// Ancho de la franja (el gesto de volver de iOS empieza a ~20 puntos)
  static const double width = 32;

  /// Cuánto hay que deslizar a la derecha para que cuente
  static const double distance = 60;

  const _EdgeSwipeBack();

  @override
  State<_EdgeSwipeBack> createState() => _EdgeSwipeBackState();
}

class _EdgeSwipeBackState extends State<_EdgeSwipeBack> {
  double _travelled = 0;
  bool _closed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragStart: (_) => _travelled = 0,
      onHorizontalDragUpdate: (details) {
        _travelled += details.delta.dx;
        if (!_closed && _travelled >= _EdgeSwipeBack.distance) {
          _closed = true;
          Navigator.of(context).maybePop();
        }
      },
    );
  }
}
