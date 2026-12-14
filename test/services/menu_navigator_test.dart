import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/home_menu.dart';
import 'package:lamb/services/menu_navigator.dart';

/// Pantalla de menú simulada
class FakeMenuHost implements MenuHost {
  FakeMenuHost({this.category, this.where = 'el menú', this.current = true, this.onPress});

  @override
  final int? category;
  @override
  final String where;
  bool current;
  final MenuPressResult Function(int number, int? action)? onPress;
  final List<(int, int?)> pressed = [];

  @override
  bool get isCurrent => current;

  @override
  MenuPressResult press(int number, {int? action}) {
    pressed.add((number, action));
    return onPress?.call(number, action) ?? MenuPressResult.opened;
  }
}

void main() {
  group('pressInCategory (lo que hace una opción dentro de una categoría)', () {
    final config = HomeMenu.categories[3]; // Configuración
    final assistance = HomeMenu.categories[0];

    test('una opción con un botón devuelve su acción', () {
      final r = pressInCategory(assistance, 1);
      expect(r.kind, MenuPressKind.action);
      expect(r.action!.command, CommandType.startTheDay);
    });

    test('número fuera de rango', () {
      final r = pressInCategory(config, 9);
      expect(r.kind, MenuPressKind.noSuchOption);
      expect(r.count, config.entries.length);
      expect(pressInCategory(config, 0).kind, MenuPressKind.noSuchOption);
    });

    test('una opción con dos botones pide cuál: Bajar / Subir', () {
      final r = pressInCategory(config, 2);
      expect(r.kind, MenuPressKind.needsAction);
      expect(r.count, 2);
      expect(r.phrases, ['bajar volumen', 'subir volumen']);
    });

    test('con el segundo número se elige el botón', () {
      expect(pressInCategory(config, 2, action: 1).action!.command, CommandType.adjustVolumeDown);
      expect(pressInCategory(config, 2, action: 2).action!.command, CommandType.adjustVolumeUp);
      expect(pressInCategory(config, 2, action: 3).kind, MenuPressKind.noSuchAction);
    });

    test('en una opción de un solo botón, "1" como botón vale; otro número no', () {
      expect(pressInCategory(assistance, 1, action: 1).kind, MenuPressKind.action);
      expect(pressInCategory(assistance, 1, action: 2).kind, MenuPressKind.noSuchAction);
    });
  });

  group('MenuNavigator', () {
    test('sin ningún menú delante: notInMenu', () async {
      final nav = MenuNavigator();
      expect((await nav.go([1])).kind, MenuNavKind.notInMenu);

      final covered = FakeMenuHost(current: false);
      nav.register(covered);
      expect((await nav.go([1])).kind, MenuNavKind.notInMenu, reason: 'hay otra pantalla encima');
    });

    test('la pantalla visible es la última registrada que está delante', () {
      final nav = MenuNavigator();
      final home = FakeMenuHost();
      final cat = FakeMenuHost(category: 4, where: 'Configuración');
      nav.register(home);
      nav.register(cat);
      expect(nav.current, same(cat));

      home.current = true;
      cat.current = false; // otra pantalla encima de la categoría
      expect(nav.current, same(home));

      nav.unregister(home);
      expect(nav.current, isNull);
    });

    test('menú principal con un número: abre esa categoría y para', () async {
      final nav = MenuNavigator();
      final home = FakeMenuHost();
      nav.register(home);
      final r = await nav.go([4]);
      expect(r.kind, MenuNavKind.opened);
      expect(home.pressed, [(4, null)]);
    });

    test('menú principal con cadena: abre la categoría, espera su pantalla y pulsa la opción', () async {
      final nav = MenuNavigator(waitForScreen: const Duration(seconds: 1));
      final cat = FakeMenuHost(
        category: 4,
        where: 'Configuración',
        onPress: (n, a) => pressInCategory(HomeMenu.categories[3], n, action: a),
      );
      final home = FakeMenuHost(
        onPress: (n, a) {
          // La pantalla nueva aparece un momento después, como en la app
          Future.delayed(const Duration(milliseconds: 100), () {
            home_current(nav, cat);
          });
          return MenuPressResult.opened;
        },
      );
      nav.register(home);
      final r = await nav.go([4, 2, 1]);
      expect(r.kind, MenuNavKind.action);
      expect(r.action!.command, CommandType.adjustVolumeDown);
      expect(cat.pressed, [(2, 1)]);
    });

    test('si la categoría no llega a mostrarse: failed', () async {
      final nav = MenuNavigator(waitForScreen: const Duration(milliseconds: 150));
      nav.register(FakeMenuHost());
      expect((await nav.go([4, 1])).kind, MenuNavKind.failed);
    });

    test('dentro de una categoría, los números son relativos: opción y botón', () async {
      final nav = MenuNavigator();
      final cat = FakeMenuHost(
        category: 4,
        where: 'Configuración',
        onPress: (n, a) => pressInCategory(HomeMenu.categories[3], n, action: a),
      );
      nav.register(cat);

      final one = await nav.go([1]);
      expect(one.action!.command, CommandType.resetMobileData);
      final two = await nav.go([2, 2]);
      expect(two.action!.command, CommandType.adjustVolumeUp);
      expect((await nav.go([2])).kind, MenuNavKind.needsAction);
      expect((await nav.go([9])).kind, MenuNavKind.noSuchOption);
      expect((await nav.go([9])).where, 'Configuración');
    });

    test('menú principal con una categoría que no existe', () async {
      final nav = MenuNavigator();
      nav.register(FakeMenuHost(onPress: (n, a) => MenuPressResult(MenuPressKind.noSuchOption, count: 5)));
      final r = await nav.go([9]);
      expect(r.kind, MenuNavKind.noSuchOption);
      expect(r.count, 5);
    });
  });
}

/// Hace visible [next] (la anterior deja de serlo)
void home_current(MenuNavigator nav, FakeMenuHost next) {
  nav.current?.let();
  nav.register(next);
}

extension on MenuHost {
  void let() {
    if (this is FakeMenuHost) (this as FakeMenuHost).current = false;
  }
}
