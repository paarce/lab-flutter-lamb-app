import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/config/app_colors.dart';
import 'package:lamb/models/app_theme.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/models/home_menu.dart';

/// Contraste WCAG entre dos colores (1:1 a 21:1)
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (light, dark) = la > lb ? (la, lb) : (lb, la);
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  group('menu structure (agreed with the product owner)', () {
    test('home has 5 numbered options in this order (Salud is new and last)', () {
      expect(
        HomeMenu.categories.map((c) => c.label),
        ['Asistencia', 'Información', 'WhatsApp', 'Configuración', 'Salud'],
      );
    });

    test('5 · Salud: leer informe o receta, leer medicina, mis fotos de salud', () {
      final entries = HomeMenu.categories[4].entries;
      expect(entries.map((e) => e.displayLabel),
          ['Leer informe o receta', 'Leer medicina', 'Mis fotos de salud']);
      expect(entries.map((e) => e.allActions.single.command),
          [CommandType.readHealthDocument, CommandType.readMedicine, CommandType.openHealthPhotos]);
      expect(HomeMenu.pathTo(CommandType.readMedicine), 'toca 5 y luego 2');
    });

    test('1 · Asistencia: ponme al día, compartir pantalla, tutorial, leer mis fotos, buscar en YouTube', () {
      final entries = HomeMenu.categories[0].entries;
      expect(entries.map((e) => e.displayLabel), [
        'Ponme al día',
        'Compartir pantalla',
        'Tutorial',
        'Leer mis fotos',
        'Buscar en YouTube',
      ]);
      expect(entries.map((e) => e.allActions.single.command), [
        CommandType.startTheDay,
        CommandType.shareScreen,
        CommandType.playTutorial,
        CommandType.openImageReader,
        CommandType.searchOnApp,
      ]);
    });

    test('2 · Información: hora, fecha, batería, qué puedo decir', () {
      expect(
        HomeMenu.categories[1].entries
            .map((e) => e.allActions.single.command),
        [
          CommandType.getTime,
          CommandType.getDate,
          CommandType.getBatteryLevel,
          CommandType.listCommands,
        ],
      );
    });

    test('3 · WhatsApp: abrir WhatsApp, mis contactos, chats sin leer, todos los chats', () {
      expect(
        HomeMenu.categories[2].entries
            .map((e) => e.allActions.single.command),
        [
          CommandType.openWhatsApp,
          CommandType.openWhatsAppContacts,
          CommandType.whatsAppUnread,
          CommandType.openWhatsAppAll,
        ],
      );
      expect(HomeMenu.pathTo(CommandType.whatsAppUnread), 'toca 3 y luego 3');
    });

    test('4 · Configuración: datos móviles, volumen, máximo, silencio, contraste, velocidad, actualizar',
        () {
      final entries = HomeMenu.categories[3].entries;
      expect(entries, hasLength(7));
      // Reiniciar datos móviles es la primera: pasa a menudo y debe ser lo más fácil de encontrar
      expect(entries[0].displayLabel, 'Reiniciar datos móviles');
      expect(entries[0].allActions.single.command, CommandType.resetMobileData);
      expect(entries[1].displayLabel, 'Volumen de la voz');
      expect(entries[1].allActions.map((a) => a.command),
          [CommandType.adjustVolumeDown, CommandType.adjustVolumeUp]);
      expect(entries.skip(2).take(3).map((e) => e.allActions.single.command), [
        CommandType.setVolumeMax,
        CommandType.setVolumeMin,
        CommandType.toggleContrast,
      ]);
      expect(entries[5].displayLabel, 'Velocidad de la voz');
      expect(entries[5].allActions.map((a) => a.command),
          [CommandType.decreaseSpeechSpeed, CommandType.increaseSpeechSpeed]);
      // La última: no mueve ningún número que ya se conociera
      expect(entries[6].displayLabel, 'Actualizar la app');
      expect(entries[6].allActions.map((a) => a.command),
          [CommandType.checkAppUpdate, CommandType.installAppUpdate]);
      expect(HomeMenu.pathTo(CommandType.installAppUpdate), 'toca 4 y luego 7');
    });

    test('every command appears only once in the menu', () {
      final commands = [
        for (final c in HomeMenu.categories)
          for (final e in c.entries)
            for (final a in e.allActions) a.command,
      ];
      expect(commands.toSet(), hasLength(commands.length));
    });

    test('every action has a hint and a voice phrase', () {
      for (final c in HomeMenu.categories) {
        for (final e in c.entries) {
          for (final a in e.allActions) {
            expect(a.hint, startsWith('Toca dos veces'), reason: a.label);
            expect(a.voicePhrase, isNotEmpty, reason: a.label);
          }
        }
      }
    });
  });

  group('colors (WCAG 2.1 AA, white text)', () {
    test('every text/background pair of the palette has >= 4.5:1 contrast',
        () {
      // La lista sale de lib/config/app_colors.dart (único sitio de colores)
      for (final (name, text, background) in AppColors.contrastPairs) {
        expect(contrast(text, background), greaterThanOrEqualTo(4.5),
            reason: '$name: ${contrast(text, background).toStringAsFixed(2)}:1');
      }
    });

    test('contact list colors: 8 different ones, neighbors never repeat', () {
      expect(AppColors.contactColors.toSet(), hasLength(8));
      for (var i = 0; i < 20; i++) {
        expect(AppColors.contactColor(i), isNot(AppColors.contactColor(i + 1)),
            reason: 'items $i and ${i + 1} must be told apart');
      }
      // A partir del 9.º se repite en ciclo
      expect(AppColors.contactColor(8), AppColors.contactColor(0));
    });

    test('the menu uses the colors defined in AppColors', () {
      expect(HomeMenu.categories.map((c) => c.color), [
        AppColors.assistance,
        AppColors.information,
        AppColors.whatsapp,
        AppColors.settings,
        AppColors.health,
      ]);
    });

    test('category colors are all different', () {
      final colors = HomeMenu.categories.map((c) => c.color).toSet();
      expect(colors, hasLength(HomeMenu.categories.length));
    });

    test('standard theme app bar title is readable (was white on white)', () {
      final appBar = AppTheme.buildStandardTheme().appBarTheme;
      expect(appBar.backgroundColor, AppColors.primary);
      expect(
        contrast(appBar.backgroundColor!, appBar.titleTextStyle!.color!),
        greaterThanOrEqualTo(4.5),
      );
      expect(appBar.foregroundColor, AppColors.onPrimary);
    });
  });

  group('spoken texts', () {
    test('overview reads the numbered options', () {
      expect(
        HomeMenu.spokenOverview,
        'Opción 1, Asistencia. Opción 2, Información. Opción 3, WhatsApp. '
        'Opción 4, Configuración. Opción 5, Salud.',
      );
    });

    test('category summary read when entering a submenu', () {
      expect(
        HomeMenu.spokenCategory(HomeMenu.categories[0]),
        'Asistencia. Hay 5 opciones. Opción 1, ponme al día. Opción 2, compartir pantalla. '
        'Opción 3, tutorial. Opción 4, leer mis fotos. Opción 5, buscar en youtube.',
      );
    });

    test('voice commands of a category mention its number and phrases', () {
      final text = HomeMenu.spokenVoiceCommands(HomeMenu.categories[3]);
      expect(text, startsWith('Opción 4 del menú, Configuración.'));
      expect(text, contains('"bajar volumen"'));
      expect(text, contains('"subir volumen"'));
      expect(text, contains('"alto contraste"'));
      expect(text, contains('"habla más despacio"'));
      expect(text, contains('"habla más rápido"'));
      expect(text, endsWith('"busca actualizaciones" y "actualiza la app".'));
      expect(text, contains('Puedes tocar el número o decirme: "resetea los datos móviles", "bajar volumen"'));
    });

    test('WhatsApp voice commands also mention "chat de María"', () {
      final text = HomeMenu.spokenVoiceCommands(HomeMenu.categories[2]);
      expect(text, contains('"abrir WhatsApp"'));
      expect(text, contains('"mis contactos"'));
      expect(text, contains('"chat de María"'));
    });

    test('pathTo gives the "press 1, then 3" route', () {
      expect(HomeMenu.pathTo(CommandType.openImageReader), 'toca 1 y luego 4');
      expect(HomeMenu.pathTo(CommandType.startTheDay), 'toca 1 y luego 1');
      expect(HomeMenu.pathTo(CommandType.adjustVolumeUp), 'toca 4 y luego 2');
      expect(HomeMenu.pathTo(CommandType.resetMobileData), 'toca 4 y luego 1');
      expect(HomeMenu.pathTo(CommandType.cancel), isNull);
    });

    test('contents summary for TalkBack hints', () {
      expect(HomeMenu.categories[0].contentsSummary,
          'ponme al día, compartir pantalla, tutorial, leer mis fotos y buscar en youtube');
    });
  });
}
