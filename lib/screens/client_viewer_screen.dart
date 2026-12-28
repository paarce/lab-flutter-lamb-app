import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';

import '../models/remote_command.dart';
import '../providers/remote_viewer_provider.dart';
import '../services/error_handler_service.dart';
import 'client_connect_screen.dart';

/// Screen for viewing remote host screen and sending touch events
///
/// Features:
/// - RTCVideoRenderer for displaying remote stream
/// - GestureDetector overlay: tap, long press and drag (swipe / scroll)
/// - Mouse wheel scrolls the phone
/// - Bottom bar with the phone buttons: Back, Home, Recents, Notifications
/// - Touch coordinate normalization (0.0-1.0)
/// - Connection status badge
/// - Disconnect button
/// - Auto-return to connect screen on disconnect
class ClientViewerScreen extends StatefulWidget {
  const ClientViewerScreen({super.key});

  @override
  State<ClientViewerScreen> createState() => _ClientViewerScreenState();
}

class _ClientViewerScreenState extends State<ClientViewerScreen> {
  final RTCVideoRenderer _renderer = RTCVideoRenderer();
  bool _rendererInitialized = false;

  /// Area where the video is drawn (positions are measured inside it)
  final GlobalKey _videoKey = GlobalKey();

  Offset? _dragStart;
  Offset? _dragLast;
  final Stopwatch _dragTime = Stopwatch();
  DateTime _lastWheel = DateTime.fromMillisecondsSinceEpoch(0);

  /// Smaller movements than this (in view pixels) are not a swipe
  static const double _minSwipeDistance = 12;

  @override
  void initState() {
    super.initState();
    _initRenderer();
  }

  Future<void> _initRenderer() async {
    try {
      await _renderer.initialize();
      setState(() => _rendererInitialized = true);
    } catch (e) {
      debugPrint('Failed to initialize renderer: $e');
    }
  }

  @override
  void dispose() {
    _renderer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Consumer<RemoteViewerProvider>(
          builder: (context, provider, child) {
            // Check for errors and display them using ErrorHandlerService
            if (provider.lastError != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && provider.lastError != null) {
                  ErrorHandlerService.handleError(
                    context: context,
                    error: provider.lastError!,
                    service: 'RemoteViewerProvider',
                    canRetry: provider.lastError!.canRetry,
                    onRetry: null, // Can't retry from viewer screen
                  );
                  provider.clearError();
                }
              });
            }

            // Listen for disconnections and navigate back
            if (provider.status == RemoteViewerStatus.disconnected &&
                ModalRoute.of(context)?.isCurrent == true) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (_) => const ClientConnectScreen(),
                    ),
                  );
                }
              });
            }

            // Update renderer when remote stream changes
            if (_rendererInitialized &&
                provider.remoteStream != null &&
                _renderer.srcObject != provider.remoteStream) {
              _renderer.srcObject = provider.remoteStream;
            }

            final stack = Stack(
              key: _videoKey,
              children: [
                // Video renderer (fills the area above the phone buttons)
                if (_rendererInitialized && provider.remoteStream != null)
                  Listener(
                    onPointerSignal: (event) => _handleWheel(event, provider),
                    child: GestureDetector(
                      onTapUp: (details) => _handleTap(details, provider),
                      onLongPressStart: (details) =>
                          _handleLongPress(details, provider),
                      onPanStart: (details) {
                        _dragStart = details.localPosition;
                        _dragLast = details.localPosition;
                        _dragTime
                          ..reset()
                          ..start();
                      },
                      onPanUpdate: (details) =>
                          _dragLast = details.localPosition,
                      onPanEnd: (_) => _handleDragEnd(provider),
                      onPanCancel: _resetDrag,
                      child: SizedBox.expand(
                        child: RTCVideoView(
                          _renderer,
                          objectFit: RTCVideoViewObjectFit
                              .RTCVideoViewObjectFitContain,
                          mirror: false,
                        ),
                      ),
                    ),
                  )
                else
                  // Loading placeholder
                  const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 4,
                        ),
                        SizedBox(height: 24),
                        Text(
                          'Esperando video...',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                          ),
                        ),
                      ],
                    ),
                  ),

                // Status badge (top-left)
                Positioned(
                  top: 16,
                  left: 16,
                  child: _StatusBadge(status: provider.status),
                ),

                // Disconnect button (top-right)
                Positioned(
                  top: 16,
                  right: 16,
                  child: Semantics(
                    label: 'Desconectar',
                    hint: 'Toca para terminar la sesión remota',
                    button: true,
                    child: FloatingActionButton(
                      onPressed: () => _disconnect(provider),
                      backgroundColor: Colors.red[700],
                      child: const Icon(
                        Icons.close,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),

                // Error message (if any)
                if (provider.errorMessage != null)
                  Positioned(
                    bottom: 16,
                    left: 16,
                    right: 16,
                    child: Card(
                      color: Colors.red[700],
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Text(
                          provider.errorMessage!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
              ],
            );

            return Column(
              children: [
                Expanded(child: stack),
                _PhoneButtonsBar(
                  enabled: provider.status == RemoteViewerStatus.connected,
                  onCommand: provider.sendCommand,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Position (0..1 on the phone screen) of a point inside the video area
  Offset? _normalize(Offset local, {bool clamp = false}) {
    final box = _videoKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return normalizeOnVideo(
      local: local,
      viewSize: box.size,
      videoSize: Size(
        _renderer.videoWidth.toDouble(),
        _renderer.videoHeight.toDouble(),
      ),
      clamp: clamp,
    );
  }

  /// Handles tap events on the video
  void _handleTap(TapUpDetails details, RemoteViewerProvider provider) {
    final point = _normalize(details.localPosition);
    if (point == null) return;
    provider.sendCommand(RemoteTap(point.dx, point.dy));
  }

  /// Touch and hold (context menus, selecting text, moving icons)
  void _handleLongPress(
    LongPressStartDetails details,
    RemoteViewerProvider provider,
  ) {
    final point = _normalize(details.localPosition);
    if (point == null) return;
    provider.sendCommand(RemoteLongPress(point.dx, point.dy));
  }

  /// Drag with the finger or the mouse = swipe on the phone (scroll, pages...)
  void _handleDragEnd(RemoteViewerProvider provider) {
    final start = _dragStart;
    final end = _dragLast;
    final elapsed = _dragTime.elapsedMilliseconds;
    _resetDrag();
    if (start == null || end == null) return;
    if ((end - start).distance < _minSwipeDistance) return;

    final from = _normalize(start);
    final to = _normalize(end, clamp: true);
    if (from == null || to == null) return;
    provider.sendCommand(RemoteSwipe.between(from, to, durationMs: elapsed));
  }

  void _resetDrag() {
    _dragStart = null;
    _dragLast = null;
    _dragTime.stop();
  }

  /// Mouse wheel / trackpad: scrolls the phone a quarter of the screen per
  /// notch (at most 3 per second so the phone is not flooded).
  void _handleWheel(PointerSignalEvent event, RemoteViewerProvider provider) {
    if (event is! PointerScrollEvent) return;
    final now = DateTime.now();
    if (now.difference(_lastWheel).inMilliseconds < 300) return;
    final center = _normalize(event.localPosition);
    if (center == null) return;
    _lastWheel = now;

    // Wheel down = content goes up = the finger moves up
    const step = 0.25;
    final dy = event.scrollDelta.dy.sign * step;
    final dx = event.scrollDelta.dx.sign * step;
    final from = Offset(
      (center.dx + dx / 2).clamp(0.05, 0.95),
      (center.dy + dy / 2).clamp(0.05, 0.95),
    );
    final to = Offset(
      (center.dx - dx / 2).clamp(0.05, 0.95),
      (center.dy - dy / 2).clamp(0.05, 0.95),
    );
    provider.sendCommand(RemoteSwipe.between(from, to, durationMs: 250));
  }

  /// Disconnects from the session
  Future<void> _disconnect(RemoteViewerProvider provider) async {
    // Show confirmation dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          '¿Terminar sesión?',
          style: TextStyle(fontSize: 26),
        ),
        content: const Text(
          '¿Estás seguro de que quieres desconectar?',
          style: TextStyle(fontSize: 22),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar', style: TextStyle(fontSize: 20)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red[700],
            ),
            child: const Text(
              'Desconectar',
              style: TextStyle(fontSize: 20, color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await provider.disconnect();
    }
  }
}

/// Bar with the phone's own buttons (Back, Home, Recents, Notifications,
/// volume) and, when opened, a field to type text into the phone
class _PhoneButtonsBar extends StatefulWidget {
  final bool enabled;
  final ValueChanged<RemoteCommand> onCommand;

  const _PhoneButtonsBar({required this.enabled, required this.onCommand});

  @override
  State<_PhoneButtonsBar> createState() => _PhoneButtonsBarState();
}

class _PhoneButtonsBarState extends State<_PhoneButtonsBar> {
  static const _icons = {
    RemoteButton.back: Icons.arrow_back,
    RemoteButton.home: Icons.circle_outlined,
    RemoteButton.recents: Icons.crop_square,
    RemoteButton.notifications: Icons.notifications_none,
    RemoteButton.volumeDown: Icons.volume_down,
    RemoteButton.volumeUp: Icons.volume_up,
  };

  /// Frases hechas para decir en el teléfono sin escribir
  static const _quickMessages = [
    'No toques la pantalla, te estoy ayudando.',
    'No atiendas la llamada ahora.',
    'Un momento, ya casi termino.',
    'Ya terminé. Puedes usar el teléfono.',
  ];

  final TextEditingController _text = TextEditingController();
  final TextEditingController _say = TextEditingController();
  bool _typing = false;
  bool _talking = false;

  @override
  void dispose() {
    _text.dispose();
    _say.dispose();
    super.dispose();
  }

  void _speak(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    widget.onCommand(RemoteSay(clean));
  }

  void _write({required bool replace}) {
    // "Reemplazar" con el cuadro vacío borra el campo del teléfono
    if (_text.text.isEmpty && !replace) return;
    widget.onCommand(RemoteText(_text.text, replace: replace));
    if (!replace) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.grey[900],
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_talking) _talkRow(),
          if (_typing) _textRow(),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final button in RemoteButton.values)
                _barButton(
                  label: button.label,
                  semantics: '${button.label} del teléfono',
                  hint: 'Pulsa ${button.label} en el teléfono',
                  icon: _icons[button]!,
                  onPressed: () => widget.onCommand(RemotePress(button)),
                ),
              _barButton(
                label: 'Escribir',
                semantics: _typing
                    ? 'Cerrar el cuadro para escribir en el teléfono'
                    : 'Escribir en el teléfono',
                hint: 'Abre un cuadro para escribir texto en el teléfono',
                icon: Icons.keyboard,
                selected: _typing,
                onPressed: () => setState(() {
                  _typing = !_typing;
                  if (_typing) _talking = false;
                }),
              ),
              _barButton(
                label: 'Hablar',
                semantics: _talking
                    ? 'Cerrar los mensajes de voz para el teléfono'
                    : 'Mandar un mensaje de voz al teléfono',
                hint: 'El teléfono lo dice en voz alta y lo muestra en letra grande',
                icon: Icons.record_voice_over,
                selected: _talking,
                onPressed: () => setState(() {
                  _talking = !_talking;
                  if (_talking) _typing = false;
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Mensajes que el teléfono dice en voz alta (y muestra en letra grande)
  Widget _talkRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final message in _quickMessages)
            _barButton(
              label: message,
              semantics: 'Decir en el teléfono: $message',
              hint: 'El teléfono lo dice en voz alta',
              icon: Icons.campaign,
              onPressed: () => _speak(message),
            ),
          SizedBox(
            width: 360,
            child: Semantics(
              label: 'Mensaje para decir en el teléfono',
              textField: true,
              child: TextField(
                controller: _say,
                enabled: widget.enabled,
                maxLength: RemoteSay.maxLength,
                style: const TextStyle(fontSize: 20, color: Colors.white),
                onSubmitted: (_) {
                  _speak(_say.text);
                  _say.clear();
                },
                decoration: InputDecoration(
                  hintText: 'Escribe lo que quieres decirle',
                  hintStyle: TextStyle(fontSize: 20, color: Colors.grey[400]),
                  counterText: '',
                  filled: true,
                  fillColor: Colors.grey[850],
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          ),
          _barButton(
            label: 'Decir',
            semantics: 'Decir el mensaje en el teléfono',
            hint: 'El teléfono lo dice en voz alta y lo muestra en letra grande',
            icon: Icons.send,
            onPressed: () {
              _speak(_say.text);
              _say.clear();
            },
          ),
        ],
      ),
    );
  }

  Widget _textRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          SizedBox(
            width: 360,
            child: Semantics(
              label: 'Texto para escribir en el teléfono',
              textField: true,
              child: TextField(
                controller: _text,
                enabled: widget.enabled,
                maxLength: RemoteText.maxLength,
                style: const TextStyle(fontSize: 20, color: Colors.white),
                onSubmitted: (_) => _write(replace: false),
                decoration: InputDecoration(
                  hintText: 'Texto para el teléfono',
                  hintStyle: TextStyle(fontSize: 20, color: Colors.grey[400]),
                  helperText:
                      'Antes toca el campo en la pantalla del teléfono',
                  helperStyle: TextStyle(color: Colors.grey[400]),
                  counterText: '',
                  filled: true,
                  fillColor: Colors.grey[850],
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          ),
          _barButton(
            label: 'Insertar',
            semantics: 'Insertar el texto en el teléfono',
            hint: 'Escribe el texto donde está el cursor del teléfono',
            icon: Icons.input,
            onPressed: () => _write(replace: false),
          ),
          _barButton(
            label: 'Reemplazar',
            semantics: 'Reemplazar el texto del campo del teléfono',
            hint: 'Cambia todo lo que hay en el campo; vacío lo borra',
            icon: Icons.find_replace,
            onPressed: () => _write(replace: true),
          ),
          _barButton(
            label: 'Intro',
            semantics: 'Pulsar Intro en el teléfono',
            hint: 'Busca o envía lo escrito en el campo del teléfono',
            icon: Icons.keyboard_return,
            onPressed: () => widget.onCommand(const RemoteEnter()),
          ),
        ],
      ),
    );
  }

  Widget _barButton({
    required String label,
    required String semantics,
    required String hint,
    required IconData icon,
    required VoidCallback onPressed,
    bool selected = false,
  }) {
    return Semantics(
      label: semantics,
      hint: hint,
      button: true,
      enabled: widget.enabled,
      child: Tooltip(
        message: semantics,
        child: ElevatedButton.icon(
          onPressed: widget.enabled ? onPressed : null,
          icon: Icon(icon, size: 28),
          label: Text(label, style: const TextStyle(fontSize: 18), textAlign: TextAlign.center),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 56),
            backgroundColor:
                selected ? Colors.blue[800] : Colors.blueGrey[700],
            foregroundColor: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Status badge widget showing connection state
class _StatusBadge extends StatelessWidget {
  final RemoteViewerStatus status;

  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    final config = _getStatusConfig(status);

    return Semantics(
      label: 'Estado: ${config.label}',
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: config.color,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              config.icon,
              color: Colors.white,
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              config.label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  _StatusConfig _getStatusConfig(RemoteViewerStatus status) {
    switch (status) {
      case RemoteViewerStatus.disconnected:
        return _StatusConfig(
          label: 'Desconectado',
          icon: Icons.cloud_off,
          color: Colors.grey[700]!,
        );
      case RemoteViewerStatus.connecting:
        return _StatusConfig(
          label: 'Conectando...',
          icon: Icons.sync,
          color: Colors.orange[700]!,
        );
      case RemoteViewerStatus.connected:
        return _StatusConfig(
          label: 'Conectado',
          icon: Icons.check_circle,
          color: Colors.green[700]!,
        );
      case RemoteViewerStatus.failed:
        return _StatusConfig(
          label: 'Error',
          icon: Icons.error,
          color: Colors.red[700]!,
        );
    }
  }
}

class _StatusConfig {
  final String label;
  final IconData icon;
  final Color color;

  _StatusConfig({
    required this.label,
    required this.icon,
    required this.color,
  });
}
