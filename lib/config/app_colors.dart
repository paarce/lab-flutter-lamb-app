import 'package:flutter/material.dart';

/// Paleta de colores de la app: **el único sitio donde cambiar colores**
///
/// El menú numerado, el botón de voz y los temas (estándar y alto contraste)
/// leen todo de aquí. Para probar otra paleta con usuarios reales basta con
/// editar este archivo.
///
/// Después de cambiar colores, ejecuta `flutter test test/models/home_menu_test.dart`:
/// comprueba que cada combinación texto/fondo sigue cumpliendo WCAG 2.1 AA
/// (contraste mínimo 4.5:1) y avisa de cuál falla.
///
/// Reglas:
/// - El color nunca es la única señal: los botones siempre llevan número,
///   icono y texto.
/// - Colores de categoría: oscuros, para texto blanco encima.
/// - Cada categoría debe distinguirse claramente de las demás.
class AppColors {
  AppColors._();

  // ========================================
  // Menú numerado: una categoría = un color
  // (fondo del botón con texto [onCategory])
  // ========================================

  /// 1 · Asistencia
  static const Color assistance = Color(0xFF1565C0); // azul

  /// 2 · Información
  static const Color information = Color(0xFFBF360C); // naranja oscuro

  /// 3 · WhatsApp
  static const Color whatsapp = Color(0xFF1B5E20); // verde

  /// 4 · Configuración
  static const Color settings = Color(0xFF6A1B9A); // morado

  /// 5 · Salud
  static const Color health = Color(0xFFAD1457); // rosa oscuro (frambuesa)

  /// Botón "Volver" de los submenús (neutro, distinto de las categorías)
  static const Color menuBack = Color(0xFF37474F); // gris azulado

  /// Colores de los contactos, por **posición** en la lista (1.º, 2.º, 3.º...).
  ///
  /// Cada contacto es un botón de un color distinto al de sus vecinos, con su
  /// número: así se distingue de un vistazo aunque se vea poco. Se repiten en
  /// ciclo a partir del 9.º. Todos oscuros, para texto blanco encima.
  static const List<Color> contactColors = [
    Color(0xFF1565C0), // 1 azul
    Color(0xFFBF360C), // 2 naranja oscuro
    Color(0xFF1B5E20), // 3 verde
    Color(0xFF6A1B9A), // 4 morado
    Color(0xFF00695C), // 5 verde azulado
    Color(0xFFB71C1C), // 6 rojo oscuro
    Color(0xFF4E342E), // 7 marrón
    Color(0xFFAD1457), // 8 rosa oscuro
  ];

  /// Color del contacto en la posición [index] (empieza en 0)
  static Color contactColor(int index) =>
      contactColors[index % contactColors.length];

  /// Texto, iconos y círculo del número sobre el color de categoría
  static const Color onCategory = Colors.white;

  /// Botón de voz mientras la app trabaja ("Un momento...")
  static const Color voiceBusy = Color(0xFF616161); // gris

  /// Texto sobre [voiceBusy]
  static const Color onVoiceBusy = Colors.white;

  /// Botón de voz cuando no hay internet (naranja oscuro: llama la atención)
  static const Color voiceOffline = Color(0xFFBF360C);

  /// Texto sobre [voiceOffline]
  static const Color onVoiceOffline = Colors.white;

  /// Borde de los botones activos (escuchando) en el tema estándar
  static const Color activeBorder = Colors.white;

  // ========================================
  // Tema estándar
  // ========================================

  /// Color principal: barra superior, botón de voz en reposo, botones
  static const Color primary = Color(0xFF1565C0); // azul oscuro
  static const Color onPrimary = Colors.white;

  /// Color de acento
  static const Color secondary = Color(0xFFFF6F00); // naranja
  static const Color onSecondary = Colors.white;

  static const Color background = Colors.white;

  /// Texto principal
  static const Color text = Colors.black87;

  /// Errores y botón de voz mientras escucha
  static const Color error = Color(0xFFD32F2F); // rojo 700
  static const Color onError = Colors.white;

  // ========================================
  // Tema de alto contraste (fondo negro, elementos amarillos)
  // ========================================

  static const Color highContrastBackground = Color(0xFF000000); // negro
  static const Color highContrastSurface = Color(0xFF1A1A1A); // gris muy oscuro
  static const Color highContrastText = Color(0xFFFFFFFF); // blanco

  /// Amarillo: botones, iconos, títulos y bordes de foco
  static const Color highContrastAccent = Color(0xFFFFFF00);

  /// Texto sobre [highContrastAccent]
  static const Color highContrastOnAccent = Color(0xFF000000);

  /// Borde de los botones en alto contraste
  static const Color highContrastBorder = Color(0xFFFFFFFF);

  static const Color highContrastError = Color(0xFFFF0000);
  static const Color highContrastHint = Color(0xFFAAAAAA);

  // ========================================
  // Estado del teléfono (permisos): icono blanco sobre estos colores
  // ========================================

  /// Concedido / activado
  static const Color statusOk = Color(0xFF1B5E20); // verde
  /// Falta (el icono además cambia de forma: no depende solo del color)
  static const Color statusMissing = Color(0xFFB71C1C); // rojo oscuro
  /// Concedido solo en parte
  static const Color statusPartial = Color(0xFFBF360C); // naranja oscuro
  static const Color onStatus = Colors.white;

  // ========================================
  // Combinaciones que comprueba el test de contraste
  // ========================================

  /// (nombre, texto, fondo): todas deben tener ≥ 4.5:1
  static List<(String, Color, Color)> get contrastPairs => [
    for (var i = 0; i < contactColors.length; i++)
      ('Contacto ${i + 1}', onCategory, contactColors[i]),
    ('Asistencia', onCategory, assistance),
    ('Información', onCategory, information),
    ('WhatsApp', onCategory, whatsapp),
    ('Configuración', onCategory, settings),
    ('Salud', onCategory, health),
    ('Volver', onCategory, menuBack),
    ('Botón de voz ocupado', onVoiceBusy, voiceBusy),
    ('Botón de voz sin internet', onVoiceOffline, voiceOffline),
    ('Botón de voz en reposo', onPrimary, primary),
    ('Botón de voz escuchando', onError, error),
    ('Barra superior', onPrimary, primary),
    ('Estado: concedido', onStatus, statusOk),
    ('Estado: falta', onStatus, statusMissing),
    ('Estado: parcial', onStatus, statusPartial),
    ('Alto contraste: texto', highContrastText, highContrastBackground),
    ('Alto contraste: amarillo', highContrastAccent, highContrastBackground),
    ('Alto contraste: sobre amarillo', highContrastOnAccent, highContrastAccent),
  ];
}
