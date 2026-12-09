import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/app_theme.dart';
import 'package:lamb/widgets/accessible_button.dart';
import 'package:lamb/widgets/numbered_menu_button.dart';

void main() {
  /// [textScale]: la letra grande del sistema, que es lo habitual en baja visión.
  /// (Con la fuente de pruebas y escala 1.0 dos líneas "caben" en 80 dp justos;
  /// en un móvil real, con Roboto o con la letra ampliada, no.)
  Future<void> pumpIn(
    WidgetTester tester,
    Widget child, {
    double width = 360,
    double textScale = 1.5,
  }) {
    return tester.pumpWidget(MaterialApp(
      theme: AppTheme.buildStandardTheme(),
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: app!,
      ),
      home: Scaffold(
        body: Center(child: SizedBox(width: width, child: child)),
      ),
    ));
  }

  group('AccessibleButton: a two-line label is not cut', () {
    testWidgets('a short label keeps the 80 dp minimum height', (tester) async {
      await pumpIn(
        tester,
        AccessibleButton(label: 'Volver', onPressed: () {}),
        textScale: 1.0,
      );

      expect(tester.getSize(find.byType(ElevatedButton)).height, 80);
    });

    testWidgets('a label that needs two lines makes the button taller',
        (tester) async {
      const label = 'Escuchar las opciones del contacto';
      await pumpIn(
        tester,
        AccessibleButton(label: label, icon: Icons.volume_up, onPressed: () {}),
        width: 300,
      );

      final button = tester.getSize(find.byType(ElevatedButton));
      final text = tester.getSize(find.text(label));

      expect(text.height, greaterThan(60), reason: 'it really wraps to 2 lines');
      expect(button.height, greaterThan(80),
          reason: 'before: fixed 80 dp cut the second line');
      expect(text.height, lessThanOrEqualTo(button.height),
          reason: 'the whole text fits inside the button');
      expect(tester.takeException(), isNull);
    });

    testWidgets('it still fills the width of its parent', (tester) async {
      await pumpIn(
        tester,
        AccessibleButton(label: 'Aceptar', onPressed: () {}),
        width: 300,
      );

      expect(tester.getSize(find.byType(ElevatedButton)).width, 300);
    });
  });

  group('NumberedMenuButton: a long name wraps without being cut', () {
    testWidgets('two lines plus the phone fit inside the button',
        (tester) async {
      const name = 'María de los Ángeles Fernández de la Cruz';
      await pumpIn(
        tester,
        NumberedMenuButton(
          number: 1,
          label: name,
          subtitle: '+584141234567',
          icon: Icons.chat,
          color: const Color(0xFF1565C0),
          hint: 'Toca dos veces',
          onPressed: () {},
        ),
        width: 411,
      );

      final button = tester.getSize(find.byType(InkWell).first);
      final text = tester.getSize(find.text(name));
      final phone = tester.getSize(find.text('+584141234567'));

      expect(button.height, greaterThanOrEqualTo(100));
      expect(text.height + phone.height, lessThanOrEqualTo(button.height),
          reason: 'name and phone are fully visible');
      expect(tester.takeException(), isNull);
    });
  });
}
