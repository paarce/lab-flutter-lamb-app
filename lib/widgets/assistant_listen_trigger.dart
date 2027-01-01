import 'dart:async';

import 'package:flutter/widgets.dart';

import '../services/assistant_service.dart';

/// Llama a [onTrigger] cuando el sistema pide a lamb que escuche (lo invocó como
/// asistente digital): al arrancar la app, al volver a primer plano y cuando llega el
/// aviso con la app abierta. Cada petición se atiende **una sola vez**.
class AssistantListenTrigger extends StatefulWidget {
  const AssistantListenTrigger({
    super.key,
    required this.onTrigger,
    required this.child,
    this.service,
  });

  final VoidCallback onTrigger;
  final Widget child;

  /// Para las pruebas; por defecto el real
  final AssistantService? service;

  @override
  State<AssistantListenTrigger> createState() => _AssistantListenTriggerState();
}

class _AssistantListenTriggerState extends State<AssistantListenTrigger> with WidgetsBindingObserver {
  late final AssistantService _service = widget.service ?? PlatformAssistantService();
  StreamSubscription<void>? _subscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscription = _service.requests.listen((_) => _check());
    // Arranque en frío: la petición ya estaba esperando
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (!await _service.consumeListenRequest()) return;
    if (mounted) widget.onTrigger();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
