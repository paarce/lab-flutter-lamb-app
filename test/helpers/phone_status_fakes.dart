import 'package:lamb/models/phone_check.dart';
import 'package:lamb/services/phone_status_service.dart';

/// Servicio de estado del teléfono sin plugins nativos
class FakePhoneStatusService implements PhoneStatusService {
  FakePhoneStatusService({
    List<PhoneCheckId>? supported,
    Map<PhoneCheckId, PhoneCheckState>? states,
    Map<PhoneCheckId, PhoneCheckState>? answers,
  })  : supported = supported ?? PhoneCheckId.values,
        states = states ?? {},
        answers = answers ?? {};

  final List<PhoneCheckId> supported;

  /// Estado actual de cada cosa (por defecto: todo concedido)
  final Map<PhoneCheckId, PhoneCheckState> states;

  /// Qué responde el diálogo del sistema al pedir (por defecto: concede)
  final Map<PhoneCheckId, PhoneCheckState> answers;

  final List<PhoneCheckId> requested = [];
  final List<PhoneCheckId> settingsOpened = [];
  int appInfoOpened = 0;

  @override
  List<PhoneCheckId> get supportedChecks => supported;

  @override
  Future<PhoneCheckState> status(PhoneCheckId id) async =>
      states[id] ?? PhoneCheckState.granted;

  @override
  Future<PhoneCheckState> request(PhoneCheckId id) async {
    requested.add(id);
    final result = answers[id] ?? PhoneCheckState.granted;
    states[id] = result;
    return result;
  }

  @override
  Future<void> openSettings(PhoneCheckId id) async => settingsOpened.add(id);

  @override
  Future<void> openAppInfo() async => appInfoOpened++;
}

class MemoryPhoneStatusStorage implements PhoneStatusStorage {
  MemoryPhoneStatusStorage({this.done = false});

  bool done;

  @override
  Future<bool> startupRequestDone() async => done;

  @override
  Future<void> markStartupRequestDone() async => done = true;
}
