import 'package:flutter/material.dart';

/// Texto que nunca parte una palabra por la mitad
///
/// Flutter corta una palabra en dos líneas cuando no cabe sola en una
/// ("Configuració / n"), algo muy difícil de leer con baja visión. Este
/// widget mide la palabra más larga y, solo si no cabe, reduce el tamaño de
/// letra lo justo para que entre. El resto del texto sigue pasando a la
/// línea siguiente entre palabras, como siempre.
class NoBreakText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final int maxLines;

  const NoBreakText(
    this.text, {
    super.key,
    required this.style,
    this.maxLines = 2,
  });

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    // Medir con el mismo estilo con el que se pinta: Text combina [style]
    // con el DefaultTextStyle del tema (Material 3 añade letterSpacing)
    final resolved = DefaultTextStyle.of(context).style.merge(style);

    return LayoutBuilder(
      builder: (context, constraints) {
        var effectiveStyle = resolved;
        final maxWidth = constraints.maxWidth;

        if (maxWidth.isFinite && maxWidth > 0) {
          final longestWord =
              _longestWordWidth(resolved, textScaler, direction);
          if (longestWord > maxWidth) {
            final factor = maxWidth / longestWord;
            effectiveStyle = resolved.copyWith(
              // Margen para el redondeo del ancho de los glifos
              fontSize: (resolved.fontSize ?? 14) * factor * 0.95,
            );
          }
        }

        return Text(text, style: effectiveStyle, maxLines: maxLines);
      },
    );
  }

  double _longestWordWidth(
    TextStyle style,
    TextScaler textScaler,
    TextDirection direction,
  ) {
    var widest = 0.0;
    for (final word in text.split(RegExp(r'\s+'))) {
      if (word.isEmpty) continue;
      final painter = TextPainter(
        text: TextSpan(text: word, style: style),
        textDirection: direction,
        textScaler: textScaler,
        maxLines: 1,
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    return widest;
  }
}
