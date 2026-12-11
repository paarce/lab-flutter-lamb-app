import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/widgets.dart';

/// Sabe si hay internet de verdad (no solo wifi conectado).
///
/// Comprueba abriendo una conexión al servidor de voz: una red wifi sin salida
/// cuenta como "sin internet". Se vuelve a comprobar cada pocos segundos, al
/// volver a la app y cuando el reconocimiento de voz falla por la red.
///
/// Empieza asumiendo que hay conexión, para no avisar de más al arrancar.
class ConnectivityService extends ChangeNotifier with WidgetsBindingObserver {
  ConnectivityService({
    Future<bool> Function()? probe,
    this.interval = const Duration(seconds: 15),
  }) : _probe = probe ?? _defaultProbe;

  static const String _host = 'api.elevenlabs.io';

  final Future<bool> Function() _probe;

  /// Cada cuánto se comprueba la conexión mientras la app está abierta
  final Duration interval;

  bool _isOnline = true;
  bool _checking = false;
  bool _started = false;
  Timer? _timer;

  /// ¿Hay internet? (último resultado conocido)
  bool get isOnline => _isOnline;

  static Future<bool> _defaultProbe() async {
    try {
      final socket = await Socket.connect(
        _host,
        443,
        timeout: const Duration(seconds: 3),
      );
      socket.destroy();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Empieza a vigilar la conexión
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(interval, (_) => check());
    check();
  }

  /// Comprueba ahora y devuelve el resultado
  Future<bool> check() async {
    if (_checking) return _isOnline;
    _checking = true;
    try {
      _set(await _probe());
    } finally {
      _checking = false;
    }
    return _isOnline;
  }

  /// Algo ha fallado por la red (por ejemplo la conexión de voz): se marca
  /// sin internet sin esperar a la siguiente comprobación.
  void reportOffline() => _set(false);

  void _set(bool online) {
    if (online == _isOnline) return;
    _isOnline = online;
    developer.log(
      online ? 'Conexión recuperada' : 'Sin conexión a internet',
      name: 'ConnectivityService',
    );
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) check();
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
