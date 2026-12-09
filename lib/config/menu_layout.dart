/// Medidas del menú numerado: **el único sitio donde cambiar espaciados**
///
/// Valores en dp. Si se aumentan mucho, comprueba en un móvil real que las
/// 4 opciones de la pantalla principal siguen cabiendo sin desplazarse (hay
/// un test que lo verifica con un Samsung A17).
class MenuLayout {
  MenuLayout._();

  /// Separación vertical entre opciones numeradas (antes 16)
  static const double optionGap = 28;

  /// Separación entre contactos en las listas largas (recientes, búsqueda): algo
  /// menor que [optionGap] para que quepan más sin perder claridad
  static const double listItemGap = 20;

  /// Separación entre la cabecera (título o "Volver") y la primera opción
  static const double headerGap = 28;

  /// Separación entre el botón "Volver" y el título del submenú
  static const double backToTitleGap = 28;

  /// Separación entre los botones de una misma fila (Bajar / Subir)
  static const double rowActionGap = 16;

  /// Margen lateral de la pantalla
  static const double screenPadding = 16;

  /// Altura mínima de una opción numerada
  static const double optionMinHeight = 100;
}
