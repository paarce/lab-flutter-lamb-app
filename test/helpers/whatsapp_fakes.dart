import 'package:lamb/errors/app_error.dart';
import 'package:lamb/models/device_contact.dart';
import 'package:lamb/services/device_contacts_service.dart';
import 'package:lamb/services/whatsapp_service.dart';

/// WhatsApp falso: registra lo que se abriría
class FakeWhatsAppService implements WhatsAppService {
  int opened = 0;
  final List<String> chatsOpened = [];

  /// Mensaje prellenado de cada chat abierto (null si se abrió sin mensaje)
  final List<String?> chatTexts = [];
  AppError? error;

  @override
  Future<void> openWhatsApp() async {
    if (error != null) throw error!;
    opened++;
  }

  @override
  Future<void> openChatByPhone(String phoneNumber, {String? text}) async {
    if (error != null) throw error!;
    chatsOpened.add(phoneNumber);
    chatTexts.add(text);
  }

  @override
  Future<bool> isInstalled() async => error == null;
}

/// Agenda falsa: permiso y contactos controlables desde el test
class FakeDeviceContactsService implements DeviceContactsService {
  FakeDeviceContactsService({
    this.access = ContactsAccess.granted,
    this.accessAfterRequest = ContactsAccess.granted,
    this.contacts = const [],
  });

  ContactsAccess access;

  /// Lo que responde el diálogo del sistema al pedir el permiso
  ContactsAccess accessAfterRequest;
  List<DeviceContact> contacts;

  int requests = 0;
  int settingsOpened = 0;
  int loads = 0;

  @override
  Future<ContactsAccess> status() async => access;

  @override
  Future<ContactsAccess> request() async {
    requests++;
    access = accessAfterRequest;
    return access;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<List<DeviceContact>> loadAll() async {
    loads++;
    return contacts;
  }
}

/// Un único móvil: se usa sin preguntar
const lopez = DeviceContact(
  id: 'c-lopez',
  name: 'María López',
  phones: [
    DevicePhone(
      raw: '600 11 12 22',
      international: '+34600111222',
      isMobile: true,
      label: 'Móvil',
    ),
  ],
);

/// Otra María: hace que "maría" sea ambiguo
const perez = DeviceContact(
  id: 'c-perez',
  name: 'María Pérez',
  phones: [
    DevicePhone(
      raw: '600 33 34 44',
      international: '+34600333444',
      isMobile: true,
      label: 'Móvil',
    ),
  ],
);

/// Dos números fijos y ningún móvil: hay que preguntar
const gomez = DeviceContact(
  id: 'c-gomez',
  name: 'Juan Gómez',
  phones: [
    DevicePhone(
      raw: '91 234 56 78',
      international: '+34912345678',
      isMobile: false,
      label: 'Casa',
    ),
    DevicePhone(
      raw: '91 345 67 89',
      international: '+34913456789',
      isMobile: false,
      label: 'Trabajo',
    ),
  ],
);

/// Dos móviles: hay que preguntar
const ruiz = DeviceContact(
  id: 'c-ruiz',
  name: 'Ana Ruiz',
  phones: [
    DevicePhone(
      raw: '611 11 11 11',
      international: '+34611111111',
      isMobile: true,
      label: 'Móvil',
    ),
    DevicePhone(
      raw: '622 22 22 22',
      international: '+34622222222',
      isMobile: true,
      label: 'Trabajo',
    ),
  ],
);
