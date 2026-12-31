import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/feature_catalog.dart';
import 'package:lamb/models/home_menu.dart';

void main() {
  test('todo comando tiene una función en las estadísticas o está declarado como "no es una función"', () {
    for (final type in CommandType.values) {
      final has = FeatureCatalog.of(type) != null;
      final ignored = FeatureCatalog.ignored.contains(type);
      expect(has || ignored, isTrue, reason: '$type: añádelo a FeatureCatalog o a "ignored"');
      expect(has && ignored, isFalse, reason: '$type está en los dos sitios');
    }
  });

  test('las áreas son las que se esperan', () {
    final areas = {for (final t in CommandType.values) FeatureCatalog.of(t)?.area}..remove(null);
    expect(areas, {'telefono', 'salud', 'whatsapp', 'informacion', 'asistencia', 'actualizar'});
  });

  test('lo que se pregunta: ajustes del teléfono y Salud tienen su nombre', () {
    expect(FeatureCatalog.of(CommandType.adjustVolumeUp)!.area, 'telefono');
    expect(FeatureCatalog.of(CommandType.adjustVolumeUp)!.name, 'volumen_subir');
    expect(FeatureCatalog.of(CommandType.adjustVolumeDown)!.name, 'volumen_bajar');
    expect(FeatureCatalog.of(CommandType.resetMobileData)!.name, 'datos_moviles_reiniciar');
    expect(FeatureCatalog.of(CommandType.readMedicine)!.area, 'salud');
    expect(FeatureCatalog.of(CommandType.readMedicine)!.name, 'salud_medicina');
    expect(FeatureCatalog.of(CommandType.readHealthDocument)!.name, 'salud_informe');
  });

  test('los nombres son estables: solo minúsculas, números y guion bajo', () {
    for (final t in CommandType.values) {
      final f = FeatureCatalog.of(t);
      if (f == null) continue;
      expect(f.name, matches(RegExp(r'^[a-z0-9_]+$')), reason: '$t');
      expect(f.name.length, lessThan(40), reason: '$t (Analytics corta a 40)');
    }
  });

  test('cada menú tiene su propio nombre de pantalla, sin acentos', () {
    final names = HomeMenu.categories.map((c) => c.analyticsScreenName).toList();
    expect(names, containsAll(['Menu_Asistencia', 'Menu_Informacion', 'Menu_WhatsApp', 'Menu_Configuracion', 'Menu_Salud']));
    expect(names.toSet().length, names.length, reason: 'no se repiten');
    for (final n in names) {
      expect(n, matches(RegExp(r'^Menu_[A-Za-z0-9_]+$')));
    }
  });
}
