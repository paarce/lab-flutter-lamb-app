import 'package:flutter/material.dart';

import '../config/app_colors.dart';

/// Modos de tema disponibles en la app
enum AppThemeMode {
  /// Tema estandar con colores accesibles
  standard,

  /// Tema con alto contraste para baja vision
  highContrast,
}

/// Configuracion de temas accesibles
class AppTheme {
  /// Construye el tema estandar
  static ThemeData buildStandardTheme() {
    // Colores con buen contraste
    // Los colores viven en `lib/config/app_colors.dart`
    const primaryColor = AppColors.primary;
    const accentColor = AppColors.secondary;
    const backgroundColor = AppColors.background;
    const textColor = AppColors.text;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: const ColorScheme.light(
        primary: primaryColor,
        secondary: accentColor,
        surface: backgroundColor,
        error: AppColors.error,
        onPrimary: AppColors.onPrimary,
        onSecondary: AppColors.onSecondary,
        onSurface: textColor,
      ),
      textTheme: _buildAccessibleTextTheme(textColor),
      elevatedButtonTheme: _buildElevatedButtonTheme(),
      textButtonTheme: _buildTextButtonTheme(),
      iconButtonTheme: _buildIconButtonTheme(),
      inputDecorationTheme: _buildInputDecorationTheme(primaryColor),
      appBarTheme: _buildAppBarTheme(primaryColor),
      cardTheme: _buildCardTheme(),
      listTileTheme: _buildListTileTheme(),
    );
  }

  /// Construye el tema de alto contraste (Modo Oscuro Invertido)
  static ThemeData buildHighContrastTheme() {
    // Colores con contraste maximo - Fondo negro + elementos brillantes
    const primaryColor = AppColors.highContrastAccent;
    const accentColor = AppColors.highContrastText;
    const backgroundColor = AppColors.highContrastBackground;
    const textColor = AppColors.highContrastText;
    const surfaceColor = AppColors.highContrastSurface;

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,

      // Fondo general de la app
      scaffoldBackgroundColor: backgroundColor,

      colorScheme: ColorScheme.highContrastDark(
        primary: primaryColor,
        secondary: accentColor,
        surface: surfaceColor,
        background: backgroundColor,
        error: AppColors.highContrastError,
        onPrimary: AppColors.highContrastOnAccent,
        onSecondary: AppColors.highContrastOnAccent,
        onSurface: textColor,
        onBackground: textColor,
        onError: AppColors.highContrastText,
      ),
      textTheme: _buildAccessibleTextTheme(textColor),
      elevatedButtonTheme: _buildHighContrastElevatedButtonTheme(),
      textButtonTheme: _buildHighContrastTextButtonTheme(),
      iconButtonTheme: _buildHighContrastIconButtonTheme(),
      inputDecorationTheme: _buildHighContrastInputDecorationTheme(),
      appBarTheme: _buildHighContrastAppBarTheme(),
      cardTheme: _buildHighContrastCardTheme(),
      listTileTheme: _buildHighContrastListTileTheme(),
    );
  }

  static TextTheme _buildAccessibleTextTheme(Color textColor) {
    return TextTheme(
      displayLarge:
          TextStyle(fontSize: 57, fontWeight: FontWeight.bold, color: textColor),
      displayMedium:
          TextStyle(fontSize: 45, fontWeight: FontWeight.bold, color: textColor),
      displaySmall:
          TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: textColor),
      headlineLarge:
          TextStyle(fontSize: 32, fontWeight: FontWeight.w600, color: textColor),
      headlineMedium:
          TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: textColor),
      headlineSmall:
          TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: textColor),
      titleLarge:
          TextStyle(fontSize: 22, fontWeight: FontWeight.w500, color: textColor),
      titleMedium:
          TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: textColor),
      titleSmall:
          TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: textColor),
      bodyLarge: TextStyle(fontSize: 24, color: textColor),
      bodyMedium: TextStyle(fontSize: 24, color: textColor),
      bodySmall: TextStyle(fontSize: 20, color: textColor),
      labelLarge:
          TextStyle(fontSize: 24, fontWeight: FontWeight.w500, color: textColor),
      labelMedium:
          TextStyle(fontSize: 20, fontWeight: FontWeight.w500, color: textColor),
      labelSmall:
          TextStyle(fontSize: 18, fontWeight: FontWeight.w500, color: textColor),
    );
  }

  static ElevatedButtonThemeData _buildElevatedButtonTheme() {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(200, 80),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static TextButtonThemeData _buildTextButtonTheme() {
    return TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(150, 80),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
      ),
    );
  }

  static IconButtonThemeData _buildIconButtonTheme() {
    return IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(80, 80),
        iconSize: 40,
      ),
    );
  }

  static InputDecorationTheme _buildInputDecorationTheme(Color primaryColor) {
    return InputDecorationTheme(
      filled: true,
      fillColor: Colors.grey[100],
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey[400]!, width: 2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey[400]!, width: 2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: primaryColor, width: 3),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: AppColors.error, width: 3),
      ),
      labelStyle: const TextStyle(fontSize: 20),
      hintStyle: TextStyle(fontSize: 20, color: Colors.grey[600]),
    );
  }

  /// Barra superior azul oscuro con texto blanco (5.75:1).
  ///
  /// Antes solo definía texto e iconos blancos sin color de fondo: Material 3
  /// usaba su fondo claro por defecto y el título quedaba blanco sobre blanco.
  static AppBarTheme _buildAppBarTheme(Color primaryColor) {
    return AppBarTheme(
      centerTitle: true,
      backgroundColor: primaryColor,
      foregroundColor: AppColors.onPrimary,
      // Sin tinte de Material 3 al desplazar (cambiaría el color de fondo)
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: const TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.bold,
        color: AppColors.onPrimary,
      ),
      iconTheme: const IconThemeData(size: 32, color: AppColors.onPrimary),
      actionsIconTheme: const IconThemeData(size: 32, color: AppColors.onPrimary),
    );
  }

  static CardThemeData _buildCardTheme() {
    return CardThemeData(
      elevation: 4,
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }

  static ListTileThemeData _buildListTileTheme() {
    return const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      minVerticalPadding: 16,
    );
  }

  // === MÉTODOS ESPECÍFICOS PARA ALTO CONTRASTE ===

  static ElevatedButtonThemeData _buildHighContrastElevatedButtonTheme() {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(200, 80),
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        backgroundColor: AppColors.highContrastAccent, // Amarillo brillante
        foregroundColor: AppColors.highContrastOnAccent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.highContrastBorder, width: 3),
        ),
      ),
    );
  }

  static TextButtonThemeData _buildHighContrastTextButtonTheme() {
    return TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(150, 80),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        textStyle: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
        foregroundColor: AppColors.highContrastAccent, // Texto amarillo
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.highContrastBorder, width: 2),
        ),
      ),
    );
  }

  static IconButtonThemeData _buildHighContrastIconButtonTheme() {
    return IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(80, 80),
        iconSize: 40,
        foregroundColor: AppColors.highContrastAccent, // Íconos amarillos
      ),
    );
  }

  static InputDecorationTheme _buildHighContrastInputDecorationTheme() {
    return InputDecorationTheme(
      filled: true,
      fillColor: AppColors.highContrastSurface, // Gris muy oscuro
      contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.highContrastBorder, width: 3),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.highContrastBorder, width: 3),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.highContrastAccent, width: 4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.highContrastError, width: 4),
      ),
      labelStyle: const TextStyle(fontSize: 20, color: AppColors.highContrastBorder),
      hintStyle: const TextStyle(fontSize: 20, color: AppColors.highContrastHint),
    );
  }

  static AppBarTheme _buildHighContrastAppBarTheme() {
    return const AppBarTheme(
      centerTitle: true,
      backgroundColor: AppColors.highContrastBackground, // Negro puro
      foregroundColor: AppColors.highContrastAccent, // Amarillo
      titleTextStyle: TextStyle(
        fontSize: 28,
        fontWeight: FontWeight.bold,
        color: AppColors.highContrastAccent,
      ),
      iconTheme: IconThemeData(size: 32, color: AppColors.highContrastAccent),
    );
  }

  static CardThemeData _buildHighContrastCardTheme() {
    return CardThemeData(
      elevation: 0, // Sin sombra, usamos bordes
      color: AppColors.highContrastSurface, // Gris muy oscuro
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.highContrastBorder, width: 3),
      ),
    );
  }

  static ListTileThemeData _buildHighContrastListTileTheme() {
    return const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      minVerticalPadding: 16,
      textColor: AppColors.highContrastBorder,
      iconColor: AppColors.highContrastAccent,
    );
  }
}
