import 'dart:async';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:haptic_feedback/haptic_feedback.dart';
import 'package:provider/provider.dart';

import '../config/image_reader_config.dart';
import '../models/image_chat_turn.dart';
import '../models/image_description.dart';
import '../providers/image_reader_provider.dart';
import '../services/connectivity_service.dart';
import '../services/elevenlabs_service.dart';
import '../services/error_handler_service.dart';
import '../services/gallery_service.dart';
import '../services/tts/tts_service.dart';
import '../services/image_reader_service.dart';
import '../widgets/accessible_button.dart';

/// Lector de Imágenes (Feature 6.4)
///
/// Muestra las fotos de la galería a pantalla completa. Al detenerse en una
/// foto ~2 segundos, la IA la interpreta y la lee en voz alta (chat, foto,
/// resultados médicos, documento...).
///
/// Fase 2: con la foto leída, el botón "Preguntar" (mantener pulsado, o
/// tocar para empezar y otra vez para terminar) permite hacer preguntas por
/// voz sobre la foto. Botón "Ampliar" para hacer zoom.
///
/// [galleryService], [readerService], [speechService] y
/// [requestMicPermission] son opcionales para inyectar fakes en tests; por
/// defecto se usan `photo_manager`, el proveedor de IA configurado y el
/// `ElevenLabsService` de la app (si no hay, no se muestra "Preguntar").
class ImageReaderScreen extends StatelessWidget {
  final GalleryService? galleryService;
  final ImageReaderService? readerService;
  final ElevenLabsService? speechService;
  final Future<bool> Function()? requestMicPermission;

  const ImageReaderScreen({
    super.key,
    this.galleryService,
    this.readerService,
    this.speechService,
    this.requestMicPermission,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ImageReaderProvider>(
      create: (context) => ImageReaderProvider(
        gallery: galleryService ?? PhotoManagerGalleryService(),
        reader: readerService ?? ImageReaderService.fromConfig(),
        tts: context.read<TTSService>(),
        speech: speechService ?? _readOptional<ElevenLabsService>(context),
        connectivity: _readOptional<ConnectivityService>(context),
        requestMicPermission: requestMicPermission,
      )..initialize(),
      child: const _ImageReaderView(),
    );
  }

  static T? _readOptional<T>(BuildContext context) {
    try {
      return context.read<T>();
    } on ProviderNotFoundException {
      return null;
    }
  }
}

class _ImageReaderView extends StatefulWidget {
  const _ImageReaderView();

  @override
  State<_ImageReaderView> createState() => _ImageReaderViewState();
}

class _ImageReaderViewState extends State<_ImageReaderView> {
  final PageController _pageController = PageController();

  final ScrollController _panelScroll = ScrollController();

  /// Panel de texto visible (se oculta para ver la foto completa)
  bool _panelVisible = true;

  /// Modo ampliar: zoom y desplazamiento en la foto actual. Desactiva el
  /// deslizamiento entre fotos para que no choquen los gestos.
  bool _zoomMode = false;

  bool _showingError = false;

  /// Contenido del panel la última vez que se pintó (para auto-scroll)
  int _lastPanelSignature = 0;

  @override
  void dispose() {
    _pageController.dispose();
    _panelScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ImageReaderProvider>();

    WidgetsBinding.instance.addPostFrameCallback((_) => _showPendingError());

    final isReady = provider.status == ImageReaderStatus.ready;

    return Scaffold(
      backgroundColor: isReady ? Colors.black : null,
      appBar: AppBar(
        title: Semantics(header: true, child: const Text('Mis fotos')),
        leading: Semantics(
          label: 'Volver',
          hint: 'Toca dos veces para regresar a la pantalla anterior',
          button: true,
          child: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        actions: [
          if (isReady)
            Semantics(
              label: _zoomMode ? 'Quitar zoom' : 'Ampliar foto',
              hint: _zoomMode
                  ? 'Toca dos veces para volver al tamaño normal y poder deslizar'
                  : 'Toca dos veces para ampliar la foto. Pellizca para ajustar',
              button: true,
              excludeSemantics: true,
              child: IconButton(
                iconSize: 32,
                icon: Icon(_zoomMode ? Icons.zoom_out_map : Icons.zoom_in),
                onPressed: _toggleZoom,
              ),
            ),
          if (isReady)
            Semantics(
              label: _panelVisible ? 'Ocultar texto' : 'Mostrar texto',
              hint: 'Toca dos veces para ver la foto completa o el texto',
              button: true,
              child: IconButton(
                iconSize: 32,
                icon: Icon(
                  _panelVisible ? Icons.fullscreen : Icons.subject,
                ),
                onPressed: _togglePanel,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: isReady
            ? _buildViewer(provider)
            : _buildStatusContent(provider),
      ),
    );
  }

  // ========================================
  // Estados sin fotos (cargando, permiso, vacío, error)
  // ========================================

  Widget _buildStatusContent(ImageReaderProvider provider) {
    switch (provider.status) {
      case ImageReaderStatus.initial:
      case ImageReaderStatus.requestingPermission:
      case ImageReaderStatus.loading:
      case ImageReaderStatus.ready:
        return _buildMessage(
          icon: null,
          message: 'Abriendo tus fotos...',
          showProgress: true,
        );
      case ImageReaderStatus.permissionDenied:
        return _buildMessage(
          icon: Icons.lock_outline,
          message: 'Necesito permiso para ver tus fotos.',
          actions: [
            AccessibleButton(
              label: 'Abrir configuración',
              icon: Icons.settings,
              semanticHint:
                  'Toca dos veces para abrir la configuración y dar permiso de fotos',
              onPressed: () => provider.gallery.openSettings(),
            ),
            AccessibleButton(
              label: 'Ya lo activé',
              icon: Icons.refresh,
              semanticHint: 'Toca dos veces para volver a intentar',
              onPressed: () => provider.initialize(),
            ),
          ],
        );
      case ImageReaderStatus.empty:
        return _buildMessage(
          icon: Icons.photo_library_outlined,
          message: 'No hay fotos en tu galería.',
        );
      case ImageReaderStatus.error:
        return _buildMessage(
          icon: Icons.error_outline,
          message: 'No pude abrir tus fotos.',
          actions: [
            AccessibleButton(
              label: 'Intentar de nuevo',
              icon: Icons.refresh,
              onPressed: () => provider.initialize(),
            ),
          ],
        );
    }
  }

  Widget _buildMessage({
    required IconData? icon,
    required String message,
    bool showProgress = false,
    List<Widget> actions = const [],
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 48),
          if (showProgress)
            const Center(
              child: SizedBox(
                width: 80,
                height: 80,
                child: CircularProgressIndicator(strokeWidth: 6),
              ),
            ),
          if (icon != null) Icon(icon, size: 96),
          const SizedBox(height: 24),
          Semantics(
            liveRegion: true,
            child: Text(
              message,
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
    );
  }

  // ========================================
  // Visor de fotos
  // ========================================

  Widget _buildViewer(ImageReaderProvider provider) {
    final images = provider.images;
    final current = provider.currentIndex;

    return Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              PageView.builder(
                controller: _pageController,
                itemCount: images.length,
                physics: _zoomMode ? const NeverScrollableScrollPhysics() : null,
                onPageChanged: (index) {
                  if (_zoomMode) setState(() => _zoomMode = false);
                  provider.onPageChanged(index);
                },
                itemBuilder: (context, index) => _GalleryPhoto(
                  key: ValueKey(images[index].id),
                  image: images[index],
                  gallery: provider.gallery,
                  semanticLabel: _photoSemanticLabel(provider, index),
                  zoomable: _zoomMode && index == current,
                  onTap: _togglePanel,
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                child: _buildCounter(
                  current + 1,
                  images.length,
                  provider.hasLimitedAccess,
                ),
              ),
            ],
          ),
        ),
        if (_panelVisible) _buildDescriptionPanel(provider),
        if (_showAskButton(provider)) _buildAskBar(provider),
        _buildControls(provider),
      ],
    );
  }

  String _photoSemanticLabel(ImageReaderProvider provider, int index) {
    final position = 'Foto ${index + 1} de ${provider.images.length}.';
    final description = provider.analysisFor(provider.images[index]).description;
    return description == null
        ? '$position Desliza con dos dedos para cambiar de foto.'
        : '$position ${description.spokenText}';
  }

  Widget _buildCounter(int position, int total, bool limited) {
    final text = limited
        ? 'Foto $position de $total (solo las que elegiste)'
        : 'Foto $position de $total';
    return ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 24,
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildDescriptionPanel(ImageReaderProvider provider) {
    final theme = Theme.of(context);
    final analysis = provider.currentAnalysis;
    final maxHeight = MediaQuery.of(context).size.height * 0.35;

    final Widget content;
    switch (analysis.state) {
      case AnalysisState.idle:
        content = _panelStatus(
          provider.autoReadEnabled
              ? 'Quédate en esta foto y te la leeré.'
              : 'Lectura automática pausada. Toca "Leer foto".',
        );
        break;
      case AnalysisState.analyzing:
        content = Row(
          children: [
            const SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(strokeWidth: 4),
            ),
            const SizedBox(width: 16),
            Expanded(child: _panelStatus('Leyendo la foto...')),
          ],
        );
        break;
      case AnalysisState.failed:
        content = _panelStatus('No pude leer esta foto.');
        break;
      case AnalysisState.done:
        final description = analysis.description!;
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Row(
                children: [
                  Icon(_iconFor(description.kind),
                      size: 32, color: theme.colorScheme.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      description.kind.label,
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              description.spokenText,
              style: TextStyle(
                fontSize: 24,
                height: 1.4,
                color: theme.colorScheme.onSurface,
              ),
            ),
            for (final turn in provider.currentConversation)
              _buildTurn(turn),
            ..._buildQuestionStatus(provider),
          ],
        );
        break;
    }

    _scrollPanelToEndIfChanged(provider);

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: theme.colorScheme.primary, width: 3),
        ),
      ),
      child: Semantics(
        container: true,
        label: 'Descripción de la foto',
        child: SingleChildScrollView(
          controller: _panelScroll,
          padding: const EdgeInsets.all(16),
          child: content,
        ),
      ),
    );
  }

  /// Pregunta + respuesta en el panel
  Widget _buildTurn(ImageChatTurn turn) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tu pregunta: ${turn.question}',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              turn.answer,
              style: TextStyle(
                fontSize: 24,
                height: 1.4,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Estado de la pregunta en curso, al final del panel
  List<Widget> _buildQuestionStatus(ImageReaderProvider provider) {
    switch (provider.questionState) {
      case QuestionState.idle:
        return const [];
      case QuestionState.listening:
        final transcript = provider.liveTranscript;
        return [
          const SizedBox(height: 20),
          _panelStatus('Te escucho. Suelta el botón cuando termines.'),
          if (transcript.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '"$transcript"',
              style: TextStyle(
                fontSize: 24,
                fontStyle: FontStyle.italic,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ];
      case QuestionState.transcribing:
        return [
          const SizedBox(height: 20),
          _progressStatus('Un momento...'),
        ];
      case QuestionState.answering:
        return [
          const SizedBox(height: 20),
          _progressStatus(
            'Buscando la respuesta a: "${provider.pendingQuestion ?? ''}"',
          ),
        ];
    }
  }

  Widget _progressStatus(String text) {
    return Row(
      children: [
        const SizedBox(
          width: 32,
          height: 32,
          child: CircularProgressIndicator(strokeWidth: 4),
        ),
        const SizedBox(width: 16),
        Expanded(child: _panelStatus(text)),
      ],
    );
  }

  /// Baja el panel al final cuando aparece una pregunta o respuesta nueva
  void _scrollPanelToEndIfChanged(ImageReaderProvider provider) {
    final signature = Object.hash(
      provider.currentIndex,
      provider.currentConversation.length,
      provider.questionState,
    );
    if (signature == _lastPanelSignature) return;
    final isNewQuestionContent = provider.currentConversation.isNotEmpty ||
        provider.questionState != QuestionState.idle;
    _lastPanelSignature = signature;
    if (!isNewQuestionContent) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_panelScroll.hasClients) return;
      _panelScroll.jumpTo(_panelScroll.position.maxScrollExtent);
    });
  }

  // ========================================
  // Preguntar (Fase 2)
  // ========================================

  bool _showAskButton(ImageReaderProvider provider) =>
      provider.questionsAvailable &&
      (provider.currentAnalysis.state == AnalysisState.done ||
          provider.questionState != QuestionState.idle);

  Widget _buildAskBar(ImageReaderProvider provider) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: _AskButton(
        state: provider.questionState,
        enabled: provider.canAsk ||
            provider.questionState == QuestionState.listening,
        onStart: provider.startQuestion,
        onFinish: provider.finishQuestion,
      ),
    );
  }

  Widget _panelStatus(String text) {
    return Semantics(
      liveRegion: true,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }

  IconData _iconFor(ImageKind kind) {
    switch (kind) {
      case ImageKind.chatScreenshot:
        return Icons.chat;
      case ImageKind.medicalResults:
        return Icons.monitor_heart;
      case ImageKind.document:
        return Icons.description;
      case ImageKind.photo:
        return Icons.photo_camera;
      case ImageKind.other:
        return Icons.image;
    }
  }

  Widget _buildControls(ImageReaderProvider provider) {
    final index = provider.currentIndex;
    final total = provider.images.length;

    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: Semantics(
        container: true,
        label: 'Controles de fotos',
        child: Row(
          children: [
            Expanded(
              child: _ControlButton(
                icon: Icons.chevron_left,
                label: 'Anterior',
                hint: 'Toca dos veces para ver la foto anterior',
                onPressed: index > 0 ? () => _goTo(index - 1) : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: _buildMainAction(provider)),
            const SizedBox(width: 8),
            Expanded(
              child: _ControlButton(
                icon: Icons.chevron_right,
                label: 'Siguiente',
                hint: 'Toca dos veces para ver la siguiente foto',
                onPressed: index < total - 1 ? () => _goTo(index + 1) : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Botón central: cambia según el estado de la lectura
  Widget _buildMainAction(ImageReaderProvider provider) {
    if (provider.isSpeaking) {
      return _ControlButton(
        icon: Icons.stop,
        label: 'Detener',
        hint: 'Toca dos veces para dejar de leer',
        onPressed: provider.stopSpeaking,
      );
    }

    switch (provider.currentAnalysis.state) {
      case AnalysisState.analyzing:
        return const _ControlButton(
          icon: Icons.hourglass_bottom,
          label: 'Leyendo',
          hint: 'Espera mientras leo la foto',
          onPressed: null,
        );
      case AnalysisState.failed:
        return _ControlButton(
          icon: Icons.refresh,
          label: 'Reintentar',
          hint: 'Toca dos veces para intentar leer la foto otra vez',
          onPressed: provider.retryCurrent,
        );
      case AnalysisState.done:
        return _ControlButton(
          icon: Icons.replay,
          label: 'Repetir',
          hint: 'Toca dos veces para escuchar la descripción otra vez',
          onPressed: provider.repeatCurrent,
        );
      case AnalysisState.idle:
        return _ControlButton(
          icon: Icons.record_voice_over,
          label: 'Leer foto',
          hint: 'Toca dos veces para leer esta foto ahora',
          onPressed: provider.readCurrentNow,
        );
    }
  }

  void _goTo(int index) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _pageController.jumpToPage(index);
    } else {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  void _togglePanel() => setState(() => _panelVisible = !_panelVisible);

  void _toggleZoom() => setState(() => _zoomMode = !_zoomMode);

  Future<void> _showPendingError() async {
    if (!mounted || _showingError) return;
    final provider = context.read<ImageReaderProvider>();
    final error = provider.takePendingError();
    if (error == null) return;

    _showingError = true;
    developer.log(
      'Showing error ${error.code}',
      name: 'ImageReaderScreen',
    );
    final Future<void> Function() onRetry;
    switch (provider.lastErrorSource) {
      case ImageReaderErrorSource.gallery:
        onRetry = provider.initialize;
        break;
      case ImageReaderErrorSource.reading:
        onRetry = provider.retryCurrent;
        break;
      case ImageReaderErrorSource.question:
        onRetry = provider.retryLastQuestion;
        break;
    }
    await ErrorHandlerService.handleError(
      context: context,
      error: error,
      service: 'ImageReaderScreen',
      canRetry: error.canRetry,
      onRetry: onRetry,
    );
    _showingError = false;
  }
}

/// Foto individual a pantalla completa (carga bajo demanda)
class _GalleryPhoto extends StatefulWidget {
  final GalleryImage image;
  final GalleryService gallery;
  final String semanticLabel;
  final VoidCallback onTap;

  /// Modo ampliar activo en esta foto
  final bool zoomable;

  const _GalleryPhoto({
    super.key,
    required this.image,
    required this.gallery,
    required this.semanticLabel,
    required this.onTap,
    this.zoomable = false,
  });

  @override
  State<_GalleryPhoto> createState() => _GalleryPhotoState();
}

class _GalleryPhotoState extends State<_GalleryPhoto> {
  /// Zoom inicial al activar el modo ampliar
  static const double _initialZoom = 2.0;

  late final Future<Uint8List?> _bytes;
  final TransformationController _transform = TransformationController();
  Size _viewport = Size.zero;

  @override
  void didUpdateWidget(covariant _GalleryPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.zoomable && !oldWidget.zoomable) {
      _zoomToCenter();
    } else if (!widget.zoomable && oldWidget.zoomable) {
      _transform.value = Matrix4.identity();
    }
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  /// Amplía alrededor del centro de la foto
  void _zoomToCenter() {
    final dx = -_viewport.width * (_initialZoom - 1) / 2;
    final dy = -_viewport.height * (_initialZoom - 1) / 2;
    _transform.value = Matrix4.identity()
      ..translate(dx, dy)
      ..scale(_initialZoom);
  }

  @override
  void initState() {
    super.initState();
    _bytes = widget.gallery.loadImageBytes(
      widget.image,
      maxSide: ImageReaderConfig.maxImageSide,
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final cacheWidth = (media.size.width * media.devicePixelRatio).round();

    return Semantics(
      image: true,
      label: widget.semanticLabel,
      hint: 'Toca dos veces para mostrar u ocultar el texto',
      onTap: widget.onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onTap,
        child: FutureBuilder<Uint8List?>(
          future: _bytes,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(color: Colors.white),
              );
            }
            final bytes = snapshot.data;
            if (bytes == null) {
              return const Center(
                child: Icon(Icons.broken_image, size: 96, color: Colors.white),
              );
            }
            final photo = SizedBox.expand(
              child: Image.memory(
                bytes,
                fit: BoxFit.contain,
                // En modo ampliar se decodifica a más resolución
                cacheWidth: cacheWidth > 0
                    ? (widget.zoomable ? cacheWidth * 2 : cacheWidth)
                    : null,
                gaplessPlayback: true,
                // Foto corrupta o formato no soportado
                errorBuilder: (_, __, ___) => const Center(
                  child: Icon(Icons.broken_image, size: 96, color: Colors.white),
                ),
              ),
            );
            // InteractiveViewer solo en modo ampliar: fuera de él sus gestos
            // bloquearían el deslizamiento entre fotos
            return LayoutBuilder(
              builder: (context, constraints) {
                _viewport = constraints.biggest;
                return InteractiveViewer(
                  transformationController: _transform,
                  panEnabled: widget.zoomable,
                  scaleEnabled: widget.zoomable,
                  minScale: 1,
                  maxScale: 6,
                  child: photo,
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Botón "Preguntar": mantener pulsado mientras se habla
///
/// Dos formas de uso, para que funcione también con TalkBack:
/// - Mantener pulsado (más de 200 ms) y soltar al terminar.
/// - Tocar para empezar a grabar y tocar otra vez para enviar (es lo que
///   hace el doble toque de TalkBack).
///
/// Feedback para baja visión (mismo patrón que el micrófono de la home, con
/// el paquete `haptic_feedback` por compatibilidad con Samsung/One UI):
/// 1. Al tocar: vibración media y cambio visual inmediato (rojo, borde
///    grueso y botón algo más pequeño), sin esperar al micrófono.
/// 2. Al empezar a escuchar de verdad: vibración fuerte.
/// 3. Al soltar o enviar: vibración fuerte.
class _AskButton extends StatefulWidget {
  final QuestionState state;
  final bool enabled;
  final Future<void> Function() onStart;
  final Future<void> Function() onFinish;

  const _AskButton({
    required this.state,
    required this.enabled,
    required this.onStart,
    required this.onFinish,
  });

  @override
  State<_AskButton> createState() => _AskButtonState();
}

class _AskButtonState extends State<_AskButton> {
  static const Duration _holdThreshold = Duration(milliseconds: 200);

  DateTime? _pressedAt;

  /// Esta pulsación fue la que empezó la grabación
  bool _pressStartedRecording = false;

  /// La grabación empezó con un toque corto: termina con otro toque
  bool _tapMode = false;

  /// Hay un dedo sobre el botón (feedback visual inmediato)
  bool _pressed = false;

  bool get _listening => widget.state == QuestionState.listening;

  @override
  void didUpdateWidget(covariant _AskButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_listening) _tapMode = false;

    // El micrófono acaba de empezar a escuchar: "AHORA sí te oigo".
    // También cubre el doble toque de TalkBack, que no genera pulsación.
    if (_listening && oldWidget.state != QuestionState.listening) {
      _vibrate(HapticsType.heavy);
    }
  }

  /// Vibración sin esperar ni romper nada si el dispositivo no la soporta
  void _vibrate(HapticsType type) {
    unawaited(
      Haptics.vibrate(type).catchError((Object error) {
        developer.log(
          'Haptic feedback failed',
          name: 'ImageReaderScreen',
          error: error,
        );
      }),
    );
  }

  Future<void> _onPointerDown() async {
    if (!widget.enabled) return;
    _pressedAt = DateTime.now();

    // Feedback inmediato: el usuario sabe que el botón registró su toque
    _vibrate(HapticsType.medium);
    setState(() => _pressed = true);

    if (_listening) {
      // Segundo toque en modo toque: se envía al soltar
      _pressStartedRecording = false;
      return;
    }
    _pressStartedRecording = true;
    await widget.onStart();
  }

  void _onPointerCancel() {
    _pressedAt = null;
    _pressStartedRecording = false;
    if (mounted && _pressed) setState(() => _pressed = false);
  }

  Future<void> _onPointerUp() async {
    final pressedAt = _pressedAt;
    _pressedAt = null;
    if (mounted && _pressed) setState(() => _pressed = false);
    if (pressedAt == null) return;

    final held = DateTime.now().difference(pressedAt) >= _holdThreshold;
    if (_pressStartedRecording && !held) {
      // Toque corto para empezar: seguir grabando hasta el siguiente toque
      _pressStartedRecording = false;
      if (mounted) setState(() => _tapMode = true);
      return;
    }
    _pressStartedRecording = false;
    _vibrate(HapticsType.heavy);
    await widget.onFinish();
  }

  /// Doble toque de TalkBack: alterna empezar / enviar
  Future<void> _onSemanticTap() async {
    if (!widget.enabled) return;
    if (_listening) {
      _vibrate(HapticsType.heavy);
      await widget.onFinish();
    } else {
      setState(() => _tapMode = true);
      await widget.onStart();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (IconData icon, String label, String hint) = switch (widget.state) {
      QuestionState.listening => (
          Icons.mic,
          _tapMode ? 'Toca para preguntar' : 'Suelta para preguntar',
          'Te estoy escuchando. Toca dos veces cuando termines tu pregunta',
        ),
      QuestionState.transcribing || QuestionState.answering => (
          Icons.hourglass_bottom,
          'Pensando...',
          'Espera mientras busco la respuesta',
        ),
      QuestionState.idle => (
          Icons.mic_none,
          'Preguntar sobre la foto',
          'Mantén presionado mientras haces tu pregunta, o toca dos veces '
              'para empezar y otra vez para terminar',
        ),
    };
    // Rojo + borde grueso mientras el dedo está puesto o se escucha: el
    // borde evita que el aviso dependa solo del color
    final active = _listening || _pressed;
    final background = active
        ? theme.colorScheme.error
        : (widget.enabled ? theme.colorScheme.secondary : theme.disabledColor);
    final foreground =
        active ? theme.colorScheme.onError : theme.colorScheme.onSecondary;

    return Semantics(
      label: label,
      hint: hint,
      button: true,
      enabled: widget.enabled,
      liveRegion: true,
      excludeSemantics: true,
      onTap: widget.enabled ? _onSemanticTap : null,
      child: Listener(
        onPointerDown: (_) => _onPointerDown(),
        onPointerUp: (_) => _onPointerUp(),
        onPointerCancel: (_) => _onPointerCancel(),
        // Sin animación (respeta "reducir animaciones"): el cambio es
        // instantáneo para que se note al tocar
        child: Transform.scale(
          scale: _pressed ? 0.96 : 1.0,
          child: Container(
            height: 88,
            width: double.infinity,
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(12),
              border: active
                  ? Border.all(color: Colors.white, width: 6)
                  : null,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 40, color: foreground),
                  const SizedBox(width: 12),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón de control: icono grande + texto, 88dp de alto
class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback? onPressed;

  const _ControlButton({
    required this.icon,
    required this.label,
    required this.hint,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: label,
      hint: hint,
      button: true,
      enabled: onPressed != null,
      excludeSemantics: true,
      child: SizedBox(
        height: 88,
        child: ElevatedButton(
          onPressed: onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.colorScheme.primary,
            foregroundColor: theme.colorScheme.onPrimary,
            disabledBackgroundColor: theme.disabledColor,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 36),
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
