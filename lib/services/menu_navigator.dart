import 'dart:async';

import '../models/home_menu.dart';

/// Resultado de pulsar una opción en una pantalla de menú
enum MenuPressKind {
  /// Menú principal: se abrió una categoría
  opened,

  /// Dentro de una categoría: hay que ejecutar esta acción
  action,

  /// No existe esa opción
  noSuchOption,

  /// La opción tiene varios botones (Bajar / Subir) y no se dijo cuál
  needsAction,

  /// La opción no tiene ese botón
  noSuchAction,
}

class MenuPressResult {
  final MenuPressKind kind;
  final MenuAction? action;

  /// Cuántas opciones (o botones) hay, para `noSuchOption` / `noSuchAction`
  final int count;

  /// Frases de voz de los botones de la opción, para `needsAction`
  final List<String> phrases;

  const MenuPressResult(this.kind, {this.action, this.count = 0, this.phrases = const []});

  static const opened = MenuPressResult(MenuPressKind.opened);
}

/// Una pantalla de menú numerado (principal o categoría) que puede recibir
/// "abre la opción N" por voz.
abstract class MenuHost {
  /// Número de la categoría (1 = Asistencia...); `null` en el menú principal
  int? get category;

  /// Texto para decir dónde se está ("el menú", "Configuración")
  String get where;

  /// ¿Es la pantalla que se ve ahora? (no hay otra encima)
  bool get isCurrent;

  /// Pulsa la opción [number] (empieza en 1). [action] es el botón dentro de
  /// una opción con varios botones. En una categoría **no ejecuta** la
  /// acción: la devuelve, para ejecutarla quien llama.
  MenuPressResult press(int number, {int? action});
}

/// Lo que se hace con una opción en una categoría: lo comparten el menú y la voz
MenuPressResult pressInCategory(MenuCategory category, int number, {int? action}) {
  final entries = category.entries;
  if (number < 1 || number > entries.length) {
    return MenuPressResult(MenuPressKind.noSuchOption, count: entries.length);
  }
  final actions = entries[number - 1].allActions;
  if (actions.length == 1 && (action == null || action == 1)) {
    return MenuPressResult(MenuPressKind.action, action: actions.single);
  }
  if (action == null) {
    return MenuPressResult(
      MenuPressKind.needsAction,
      count: actions.length,
      phrases: [for (final a in actions) a.voicePhrase],
    );
  }
  if (action < 1 || action > actions.length) {
    return MenuPressResult(MenuPressKind.noSuchAction, count: actions.length);
  }
  return MenuPressResult(MenuPressKind.action, action: actions[action - 1]);
}

enum MenuNavKind {
  /// No hay un menú delante (otra pantalla, un diálogo...)
  notInMenu,

  /// Se abrió una categoría y ya está
  opened,

  /// Hay que ejecutar [MenuNavResult.action]
  action,

  noSuchOption,
  needsAction,
  noSuchAction,

  /// Se abrió la categoría pero la pantalla nueva no llegó a mostrarse
  failed,
}

class MenuNavResult {
  final MenuNavKind kind;
  final MenuAction? action;
  final int count;
  final String where;
  final List<String> phrases;

  const MenuNavResult(this.kind, {this.action, this.count = 0, this.where = '', this.phrases = const []});
}

/// Lleva "abre la opción 4" o "opción 4, 1" a la pantalla de menú que se está
/// viendo, entendiendo en qué nivel está el usuario:
///
/// - **Menú principal:** el primer número abre esa categoría; el segundo, una
///   opción de dentro; el tercero, un botón de esa opción.
/// - **Dentro de una categoría:** el primer número es una opción de esa
///   categoría; el segundo, un botón.
///
/// Las pantallas de menú se registran con [register] y dicen si son la visible.
class MenuNavigator {
  final List<MenuHost> _hosts = [];

  /// Cuánto se espera a que aparezca la categoría recién abierta
  final Duration waitForScreen;

  MenuNavigator({this.waitForScreen = const Duration(seconds: 3)});

  void register(MenuHost host) => _hosts.add(host);

  void unregister(MenuHost host) => _hosts.remove(host);

  /// El menú que se ve ahora, o `null` si delante hay otra cosa
  MenuHost? get current {
    for (final host in _hosts.reversed) {
      if (host.isCurrent) return host;
    }
    return null;
  }

  Future<MenuNavResult> go(List<int> path) async {
    var host = current;
    if (host == null || path.isEmpty) return const MenuNavResult(MenuNavKind.notInMenu);

    var rest = path;
    if (host.category == null) {
      // Menú principal: el primer número abre una categoría
      final opened = host.press(rest.first);
      if (opened.kind != MenuPressKind.opened) return _fromPress(opened, host);
      rest = rest.sublist(1);
      if (rest.isEmpty) return const MenuNavResult(MenuNavKind.opened);

      final next = await _waitForNewScreen(host);
      if (next == null) return const MenuNavResult(MenuNavKind.failed);
      host = next;
    }

    final pressed = host.press(rest.first, action: rest.length > 1 ? rest[1] : null);
    return _fromPress(pressed, host);
  }

  MenuNavResult _fromPress(MenuPressResult press, MenuHost host) => switch (press.kind) {
        MenuPressKind.opened => const MenuNavResult(MenuNavKind.opened),
        MenuPressKind.action => MenuNavResult(MenuNavKind.action, action: press.action, where: host.where),
        MenuPressKind.noSuchOption =>
          MenuNavResult(MenuNavKind.noSuchOption, count: press.count, where: host.where),
        MenuPressKind.needsAction =>
          MenuNavResult(MenuNavKind.needsAction, count: press.count, where: host.where, phrases: press.phrases),
        MenuPressKind.noSuchAction =>
          MenuNavResult(MenuNavKind.noSuchAction, count: press.count, where: host.where),
      };

  /// Espera a que la pantalla que se acaba de abrir sea la visible
  Future<MenuHost?> _waitForNewScreen(MenuHost previous) async {
    final deadline = DateTime.now().add(waitForScreen);
    while (DateTime.now().isBefore(deadline)) {
      final now = current;
      if (now != null && !identical(now, previous)) return now;
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    return null;
  }
}
