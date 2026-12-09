import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/phone_check.dart';
import 'package:lamb/providers/phone_status_provider.dart';

import '../helpers/phone_status_fakes.dart';

void main() {
  const denied = PhoneCheckState.denied;
  const granted = PhoneCheckState.granted;

  late FakePhoneStatusService service;
  late MemoryPhoneStatusStorage storage;
  late PhoneStatusProvider provider;

  void build({Map<PhoneCheckId, PhoneCheckState>? states}) {
    service = FakePhoneStatusService(states: states);
    storage = MemoryPhoneStatusStorage();
    provider = PhoneStatusProvider(service: service, storage: storage);
  }

  group('requestAtStartup', () {
    test('pide en orden los permisos con diálogo y no toca accesibilidad ni batería',
        () async {
      build(states: {
        for (final id in PhoneCheckId.values) id: denied,
      });

      await provider.requestAtStartup();

      expect(service.requested, [
        PhoneCheckId.microphone,
        PhoneCheckId.contacts,
        PhoneCheckId.photos,
        PhoneCheckId.notifications,
      ]);
      expect(service.settingsOpened, isEmpty);
    });

    test('no vuelve a pedir lo que ya está concedido', () async {
      build(states: {
        PhoneCheckId.microphone: granted,
        PhoneCheckId.contacts: denied,
        PhoneCheckId.photos: PhoneCheckState.limited,
      });

      await provider.requestAtStartup();

      expect(service.requested, [PhoneCheckId.contacts]);
    });

    test('solo se hace la primera vez', () async {
      build(states: {PhoneCheckId.microphone: denied});

      await provider.requestAtStartup();
      expect(storage.done, isTrue);

      service.requested.clear();
      service.states[PhoneCheckId.microphone] = denied;
      final needsAccessibility = await provider.requestAtStartup();

      expect(service.requested, isEmpty);
      expect(needsAccessibility, isFalse);
      // Pero sí actualiza el estado
      expect(provider.stateOf(PhoneCheckId.microphone), denied);
    });

    test('avisa si falta la accesibilidad', () async {
      build(states: {PhoneCheckId.accessibility: denied});
      expect(await provider.requestAtStartup(), isTrue);
    });

    test('no avisa si la accesibilidad ya está activa', () async {
      build();
      expect(await provider.requestAtStartup(), isFalse);
    });

    test('en iOS (sin accesibilidad) nunca avisa', () async {
      service = FakePhoneStatusService(
        supported: [PhoneCheckId.microphone, PhoneCheckId.contacts, PhoneCheckId.photos],
        states: {PhoneCheckId.microphone: denied},
      );
      provider = PhoneStatusProvider(
        service: service,
        storage: MemoryPhoneStatusStorage(),
      );

      expect(await provider.requestAtStartup(), isFalse);
      expect(provider.checks.map((c) => c.id), isNot(contains(PhoneCheckId.accessibility)));
    });
  });

  group('estado', () {
    test('cuenta lo que falta; "en parte" cuenta como concedido', () async {
      build(states: {
        PhoneCheckId.microphone: denied,
        PhoneCheckId.photos: PhoneCheckState.limited,
        PhoneCheckId.battery: PhoneCheckState.blocked,
      });
      await provider.refresh();

      expect(provider.missingCount, 2);
      expect(provider.hasMissing, isTrue);
    });

    test('todo concedido: no falta nada', () async {
      build();
      await provider.refresh();
      expect(provider.hasMissing, isFalse);
    });

    test('antes de leer nada no avisa de faltas', () {
      build(states: {PhoneCheckId.microphone: denied});
      expect(provider.hasMissing, isFalse);
    });
  });

  group('fix', () {
    test('pide el permiso y actualiza el estado', () async {
      build(states: {PhoneCheckId.microphone: denied});
      await provider.refresh();

      await provider.fix(PhoneCheckId.microphone);

      expect(service.requested, [PhoneCheckId.microphone]);
      expect(provider.stateOf(PhoneCheckId.microphone), granted);
      expect(service.settingsOpened, isEmpty);
    });

    test('bloqueado para siempre: abre Ajustes y no muestra diálogo', () async {
      build(states: {PhoneCheckId.contacts: PhoneCheckState.blocked});
      await provider.refresh();

      await provider.fix(PhoneCheckId.contacts);

      expect(service.requested, isEmpty);
      expect(service.settingsOpened, [PhoneCheckId.contacts]);
    });

    test('si lo rechaza otra vez, la siguiente pulsación lleva a Ajustes', () async {
      build(states: {PhoneCheckId.photos: denied});
      service.answers[PhoneCheckId.photos] = PhoneCheckState.blocked;
      await provider.refresh();

      await provider.fix(PhoneCheckId.photos);
      expect(provider.stateOf(PhoneCheckId.photos), PhoneCheckState.blocked);

      await provider.fix(PhoneCheckId.photos);
      expect(service.settingsOpened, [PhoneCheckId.photos]);
    });

    test('lo ya concedido no hace nada', () async {
      build();
      await provider.refresh();
      await provider.fix(PhoneCheckId.microphone);
      expect(service.requested, isEmpty);
      expect(service.settingsOpened, isEmpty);
    });
  });
}
