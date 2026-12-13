import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../config/guided_camera_config.dart';
import '../models/capture_subject.dart';
import '../services/camera/capture_hint_advisor.dart';
import '../services/camera/frame_quality.dart';
import '../services/camera/photo_processing.dart';
import '../services/camera/text_framing.dart';
import '../services/ocr/on_device_text_recognizer.dart';
import '../services/tts/tts_service.dart';
import '../utils/app_haptics.dart';
import '../widgets/accessible_button.dart';

/// Hace una foto con la cámara guiada y la devuelve lista para leer
/// (JPEG enderezado, lado mayor [GuidedCameraConfig.maxImageSide]), o `null`
/// si el usuario vuelve atrás. Se inyecta en las pantallas que la usan para
/// poder probarlas sin cámara.
typedef PhotoCapturer = Future<Uint8List?> Function(BuildContext context, CaptureSubject subject);

/// Cámara guiada (Funcionalidad 13.0): módulo reutilizable
///
/// Recibe qué se fotografía ([CaptureSubject]) y devuelve la foto con
/// `Navigator.pop`. Pensada para quien casi no ve la pantalla:
/// - Explica en voz alta cómo colocar el objeto.
/// - Mientras se apunta, analiza la vista previa (luz, nitidez, movimiento)
///   y avisa por voz: "hay poca luz", "mantén el móvil quieto", "ya se ve bien"
///   (con vibración). Todo local: funciona sin internet.
/// - Botón enorme "Hacer foto" y botón "Linterna".
/// - Después de la foto: "Usar foto" o "Repetir".
class GuidedCameraScreen extends StatefulWidget {
  final CaptureSubject subject;

  /// Reconocimiento de texto para los avisos de encuadre. Por defecto ML Kit
  /// en Android; en iOS no hay avisos de encuadre (ML Kit necesita otro
  /// formato de fotograma).
  final OnDeviceTextRecognizer? textRecognizer;

  const GuidedCameraScreen({super.key, required this.subject, this.textRecognizer});

  /// Abre la cámara guiada como pantalla nueva y espera la foto
  static Future<Uint8List?> capture(BuildContext context, CaptureSubject subject) {
    return Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(builder: (_) => GuidedCameraScreen(subject: subject)),
    );
  }

  @override
  State<GuidedCameraScreen> createState() => _GuidedCameraScreenState();
}

enum _Phase {
  /// Abriendo la cámara
  starting,

  /// Sin permiso de cámara
  permissionDenied,

  /// No hay cámara o no se pudo abrir
  unavailable,

  /// Vista previa con avisos: esperando a que el usuario haga la foto
  aiming,

  /// Haciendo y preparando la foto
  capturing,

  /// Foto hecha: usar o repetir
  review,
}

class _GuidedCameraScreenState extends State<GuidedCameraScreen> with WidgetsBindingObserver {
  late final TTSService _tts;
  final CaptureHintAdvisor _advisor = CaptureHintAdvisor();

  CameraController? _controller;
  _Phase _phase = _Phase.starting;
  bool _torchOn = false;
  bool _introSpoken = false;
  bool _starting = false;
  bool _disposed = false;

  Uint8List? _photo;
  CaptureHint? _shownHint;

  DateTime _lastAnalysis = DateTime.fromMillisecondsSinceEpoch(0);
  Uint8List? _previousCoarse;

  /// Últimas medidas, solo para afinar umbrales en depuración
  FrameAssessment? _debugAssessment;

  /// Avisos de encuadre con el texto reconocido en la vista previa
  OnDeviceTextRecognizer? _recognizer;
  bool _ownsRecognizer = false;
  bool _framingBusy = false;
  DateTime _lastFraming = DateTime.fromMillisecondsSinceEpoch(0);
  CaptureHint? _framingHint;
  DateTime? _framingAt;

  @override
  void initState() {
    super.initState();
    _tts = context.read<TTSService>();
    _recognizer = widget.textRecognizer;
    if (_recognizer == null && !kIsWeb && Platform.isAndroid) {
      _recognizer = MlKitTextRecognizer();
      _ownsRecognizer = true;
    }
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(_disposeController(controller));
    if (_ownsRecognizer) unawaited(_recognizer?.close());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // La cámara se libera al salir de la app (otra app puede necesitarla) y se
    // vuelve a abrir al volver, salvo si ya hay una foto hecha
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      final controller = _controller;
      if (controller == null) return;
      _controller = null;
      unawaited(_disposeController(controller));
      if (_phase == _Phase.aiming) _setPhase(_Phase.starting);
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && (_phase == _Phase.starting || _phase == _Phase.permissionDenied)) {
        unawaited(_start());
      }
    }
  }

  // ========================================
  // Cámara
  // ========================================

  Future<void> _start() async {
    // El diálogo de permiso pausa y reanuda la app: sin esto se abriría la
    // cámara dos veces
    if (_starting) return;
    _starting = true;
    _setPhase(_Phase.starting);
    try {
      final cameras = await availableCameras();
      if (_disposed) return;
      if (cameras.isEmpty) {
        await _fail(_Phase.unavailable, 'No cameras found');
        return;
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        // ~1080p: suficiente para la letra pequeña de una caja sin saturar
        // el análisis de la vista previa
        ResolutionPreset.veryHigh,
        enableAudio: false,
        // NV21 en Android: lo que necesita el reconocimiento de texto. Los dos
        // formatos empiezan por el canal de luminancia, que es lo que mide
        // FrameQuality
        imageFormatGroup: !kIsWeb && Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      if (_disposed) {
        await controller.dispose();
        return;
      }
      _controller = controller;
      await _applyTorch();
      await _startAnalysis();
      _setPhase(_Phase.aiming);
      developer.log('Camera ready (${widget.subject.id})', name: 'GuidedCamera');

      if (!_introSpoken) {
        _introSpoken = true;
        unawaited(_tts.speak(widget.subject.intro));
      }
    } on CameraException catch (e) {
      final denied = e.code.startsWith('CameraAccessDenied') || e.code == 'cameraPermission';
      await _fail(denied ? _Phase.permissionDenied : _Phase.unavailable, '${e.code}: ${e.description}');
    } catch (e) {
      await _fail(_Phase.unavailable, e.toString());
    } finally {
      _starting = false;
    }
  }

  Future<void> _fail(_Phase phase, String reason) async {
    developer.log('Camera not available: $reason', name: 'GuidedCamera');
    if (_disposed) return;
    _setPhase(phase);
    await _tts.speak(
      phase == _Phase.permissionDenied
          ? 'Necesito permiso para usar la cámara.'
          : 'No pude abrir la cámara. Toca Intentar de nuevo o vuelve atrás.',
    );
  }

  Future<void> _disposeController(CameraController controller) async {
    try {
      if (controller.value.isStreamingImages) await controller.stopImageStream();
    } catch (_) {
      // Ya parada
    }
    await controller.dispose();
  }

  Future<void> _startAnalysis() async {
    final controller = _controller;
    if (controller == null || controller.value.isStreamingImages) return;
    _advisor.reset();
    _previousCoarse = null;
    _shownHint = null;
    _framingHint = null;
    _framingAt = null;
    await controller.startImageStream(_onFrame);
  }

  Future<void> _stopAnalysis() async {
    final controller = _controller;
    if (controller == null || !controller.value.isStreamingImages) return;
    try {
      await controller.stopImageStream();
    } catch (e) {
      developer.log('Failed to stop image stream', name: 'GuidedCamera', error: e);
    }
  }

  void _onFrame(CameraImage image) {
    final now = DateTime.now();
    if (_disposed || _phase != _Phase.aiming) return;
    if (now.difference(_lastAnalysis) < GuidedCameraConfig.analysisInterval) return;
    _lastAnalysis = now;

    final plane = image.planes.first;
    final assessment = FrameQuality.assess(
      LumaFrame(
        bytes: plane.bytes,
        width: image.width,
        height: image.height,
        rowStride: plane.bytesPerRow,
      ),
      previousCoarse: _previousCoarse,
    );
    _previousCoarse = assessment.coarse;

    _maybeCheckFraming(image, now);
    final framingAt = _framingAt;
    final framing = framingAt != null && now.difference(framingAt) <= GuidedCameraConfig.framingValidFor
        ? _framingHint
        : null;
    final hint = TextFraming.combine(FrameQuality.hintFor(assessment), framing);
    final toSpeak = _advisor.update(hint, now, canSpeak: !_tts.isSpeaking);
    if (_advisor.current != _shownHint || GuidedCameraConfig.showMetrics) {
      setState(() {
        _shownHint = _advisor.current;
        _debugAssessment = assessment;
      });
    }
    if (toSpeak != null) {
      if (toSpeak == CaptureHint.good) AppHaptics.success();
      unawaited(_tts.speak(toSpeak.message));
    }
  }

  /// Busca texto en un fotograma (cada [GuidedCameraConfig.framingInterval],
  /// sin solaparse) para avisar si se corta o se ve pequeño
  void _maybeCheckFraming(CameraImage image, DateTime now) {
    final recognizer = _recognizer;
    final controller = _controller;
    if (recognizer == null || controller == null || _framingBusy) return;
    if (image.format.group != ImageFormatGroup.nv21) return;
    if (now.difference(_lastFraming) < GuidedCameraConfig.framingInterval) return;
    _lastFraming = now;
    _framingBusy = true;
    unawaited(() async {
      try {
        final page = await recognizer.readNv21(
          image.planes.first.bytes,
          width: image.width,
          height: image.height,
          rotationDegrees: _rotationDegrees(controller),
        );
        _framingHint = TextFraming.hintFor(page);
        _framingAt = DateTime.now();
      } catch (e) {
        // Sin avisos de encuadre: los de luz y nitidez siguen funcionando
        developer.log('Live text recognition failed', name: 'GuidedCamera', error: e);
      } finally {
        _framingBusy = false;
      }
    }());
  }

  /// Cuánto hay que girar el fotograma para verlo derecho (sensor + posición del móvil)
  int _rotationDegrees(CameraController controller) {
    const deviceDegrees = {
      DeviceOrientation.portraitUp: 0,
      DeviceOrientation.landscapeLeft: 90,
      DeviceOrientation.portraitDown: 180,
      DeviceOrientation.landscapeRight: 270,
    };
    final sensor = controller.description.sensorOrientation;
    final device = deviceDegrees[controller.value.deviceOrientation] ?? 0;
    return controller.description.lensDirection == CameraLensDirection.front
        ? (sensor + device) % 360
        : (sensor - device + 360) % 360;
  }

  Future<void> _applyTorch() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.setFlashMode(_torchOn ? FlashMode.torch : FlashMode.off);
    } catch (e) {
      developer.log('Torch not available', name: 'GuidedCamera', error: e);
    }
  }

  Future<void> _toggleTorch() async {
    AppHaptics.tap();
    setState(() => _torchOn = !_torchOn);
    await _applyTorch();
    unawaited(_tts.speak(_torchOn ? 'Linterna encendida.' : 'Linterna apagada.'));
  }

  // ========================================
  // Foto
  // ========================================

  Future<void> _takePhoto() async {
    final controller = _controller;
    if (controller == null || _phase != _Phase.aiming) return;
    AppHaptics.strong();
    _setPhase(_Phase.capturing);
    unawaited(_tts.stop());

    try {
      await _stopAnalysis();
      final file = await controller.takePicture();
      final raw = await file.readAsBytes();
      unawaited(_deleteQuietly(file.path));
      unawaited(_tts.speak('Foto hecha. Un momento.'));

      final prepared = await compute(
        preparePhotoForReading,
        PhotoJob(raw, maxSide: GuidedCameraConfig.maxImageSide, quality: GuidedCameraConfig.jpegQuality),
      );
      if (_disposed) return;
      if (prepared == null) throw StateError('Photo could not be decoded');

      developer.log('Photo ready (${prepared.length} bytes)', name: 'GuidedCamera');
      _photo = prepared;
      _setPhase(_Phase.review);
      await _tts.speak('Foto hecha. Toca Usar foto para que te la lea, o Repetir para hacer otra.');
    } catch (e, stackTrace) {
      developer.log('Failed to take photo', name: 'GuidedCamera', error: e, stackTrace: stackTrace);
      if (_disposed) return;
      _setPhase(_Phase.aiming);
      await _startAnalysis();
      await _tts.speak('No pude hacer la foto. Inténtalo otra vez.');
    }
  }

  Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } catch (_) {
      // Archivo temporal: no pasa nada si queda
    }
  }

  void _usePhoto() {
    final photo = _photo;
    if (photo == null) return;
    AppHaptics.strong();
    unawaited(_tts.stop());
    Navigator.of(context).pop(photo);
  }

  Future<void> _retake() async {
    AppHaptics.tap();
    _photo = null;
    if (_controller == null) {
      await _start();
      return;
    }
    _setPhase(_Phase.aiming);
    await _startAnalysis();
    await _tts.speak('Vuelve a apuntar. Te iré diciendo cómo se ve.');
  }

  void _setPhase(_Phase phase) {
    if (_disposed) return;
    setState(() => _phase = phase);
  }

  // ========================================
  // Interfaz
  // ========================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Semantics(header: true, child: Text(widget.subject.title)),
        leading: Semantics(
          label: 'Volver',
          hint: 'Toca dos veces para salir de la cámara sin hacer la foto',
          button: true,
          excludeSemantics: true,
          child: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    switch (_phase) {
      case _Phase.starting:
        return _message('Abriendo la cámara...', progress: true);
      case _Phase.permissionDenied:
        return _message(
          'Necesito permiso para usar la cámara.',
          actions: [
            AccessibleButton(
              label: 'Abrir configuración',
              icon: Icons.settings,
              semanticHint: 'Toca dos veces para abrir la configuración y dar permiso de cámara',
              onPressed: () => openAppSettings(),
            ),
            AccessibleButton(
              label: 'Ya lo activé',
              icon: Icons.refresh,
              semanticHint: 'Toca dos veces para volver a intentar',
              onPressed: _start,
            ),
          ],
        );
      case _Phase.unavailable:
        return _message(
          'No pude abrir la cámara.',
          actions: [
            AccessibleButton(
              label: 'Intentar de nuevo',
              icon: Icons.refresh,
              onPressed: _start,
            ),
          ],
        );
      case _Phase.aiming:
      case _Phase.capturing:
        return _buildAiming();
      case _Phase.review:
        return _buildReview();
    }
  }

  Widget _buildAiming() {
    final controller = _controller;
    final capturing = _phase == _Phase.capturing;
    final hint = _shownHint;

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              if (controller != null && controller.value.isInitialized)
                Positioned.fill(
                  child: Semantics(
                    label: 'Vista de la cámara',
                    excludeSemantics: true,
                    child: Center(child: CameraPreview(controller)),
                  ),
                ),
              Positioned(
                left: 12,
                right: 12,
                top: 12,
                child: _HintBanner(
                  text: capturing
                      ? 'Haciendo la foto. No muevas el móvil.'
                      : (hint?.message ?? 'Apunta la cámara. Te diré cómo se ve.'),
                  good: hint == CaptureHint.good && !capturing,
                ),
              ),
              if (GuidedCameraConfig.showMetrics && _debugAssessment != null)
                Positioned(left: 12, bottom: 12, child: _DebugMetrics(_debugAssessment!)),
            ],
          ),
        ),
        Container(
          color: Theme.of(context).colorScheme.surface,
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: _BigButton(
                  icon: _torchOn ? Icons.flashlight_off : Icons.flashlight_on,
                  label: 'Linterna',
                  semanticLabel: _torchOn ? 'Apagar linterna' : 'Encender linterna',
                  hint: 'Toca dos veces para ${_torchOn ? 'apagar' : 'encender'} la luz del móvil',
                  onPressed: capturing ? null : _toggleTorch,
                  secondary: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _BigButton(
                  icon: Icons.camera_alt,
                  label: capturing ? 'Un momento' : 'Hacer foto',
                  hint: 'Toca dos veces para hacer la foto',
                  onPressed: capturing ? null : _takePhoto,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReview() {
    final photo = _photo!;
    return Column(
      children: [
        Expanded(
          child: Semantics(
            image: true,
            label: 'Foto hecha',
            excludeSemantics: true,
            child: Image.memory(photo, fit: BoxFit.contain, width: double.infinity),
          ),
        ),
        Container(
          color: Theme.of(context).colorScheme.surface,
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Expanded(
                child: _BigButton(
                  icon: Icons.replay,
                  label: 'Repetir',
                  hint: 'Toca dos veces para hacer otra foto',
                  onPressed: _retake,
                  secondary: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _BigButton(
                  icon: Icons.check,
                  label: 'Usar foto',
                  hint: 'Toca dos veces para que te lea esta foto',
                  onPressed: _usePhoto,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _message(String text, {bool progress = false, List<Widget> actions = const []}) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 48),
            if (progress)
              const Center(
                child: SizedBox(width: 80, height: 80, child: CircularProgressIndicator(strokeWidth: 6)),
              ),
            const SizedBox(height: 24),
            Semantics(
              liveRegion: true,
              child: Text(
                text,
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
            ),
            for (final action in actions) ...[
              const SizedBox(height: 24),
              action,
            ],
          ],
        ),
      ),
    );
  }
}

/// Aviso grande sobre la vista previa. Sin `liveRegion`: la voz ya lo dice y
/// TalkBack lo repetiría a cada cambio.
class _HintBanner extends StatelessWidget {
  final String text;
  final bool good;

  const _HintBanner({required this.text, required this.good});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(12),
        // El borde verde no es la única señal: el texto dice "ya se ve bien"
        border: Border.all(color: good ? Colors.greenAccent : Colors.white, width: good ? 6 : 2),
      ),
      child: Row(
        children: [
          Icon(good ? Icons.check_circle : Icons.info, color: Colors.white, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

/// Valores medidos (solo en depuración) para afinar los umbrales
class _DebugMetrics extends StatelessWidget {
  final FrameAssessment assessment;

  const _DebugMetrics(this.assessment);

  @override
  Widget build(BuildContext context) {
    final motion = assessment.motion?.toStringAsFixed(1) ?? '-';
    return ExcludeSemantics(
      child: Container(
        color: Colors.black54,
        padding: const EdgeInsets.all(6),
        child: Text(
          'luz ${assessment.brightness.toStringAsFixed(0)} · '
          'nitidez ${assessment.sharpness.toStringAsFixed(0)} · mov $motion',
          style: const TextStyle(fontSize: 16, color: Colors.white),
        ),
      ),
    );
  }
}

/// Botón de la cámara: 120 dp de alto, icono y texto grandes
class _BigButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? semanticLabel;
  final String hint;
  final VoidCallback? onPressed;
  final bool secondary;

  const _BigButton({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onPressed,
    this.semanticLabel,
    this.secondary = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: semanticLabel ?? label,
      hint: hint,
      button: true,
      enabled: onPressed != null,
      excludeSemantics: true,
      child: SizedBox(
        height: 120,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            // Secundario en gris azulado (contraste >= 4.5:1, ver AppColors)
            backgroundColor: secondary ? AppColors.menuBack : scheme.primary,
            foregroundColor: secondary ? AppColors.onCategory : scheme.onPrimary,
            disabledBackgroundColor: Theme.of(context).disabledColor,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 48),
                Text(label, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
