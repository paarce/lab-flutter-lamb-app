import 'dart:async';
import 'dart:developer' as developer;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_colors.dart';
import '../models/health_reading.dart';
import '../models/image_chat_turn.dart';
import '../providers/health_reader_provider.dart';
import '../services/connectivity_service.dart';
import '../services/elevenlabs_service.dart';
import '../services/error_handler_service.dart';
import '../services/health_photo_store.dart';
import '../services/health_reader_service.dart';
import '../services/ocr/on_device_text_recognizer.dart';
import '../services/spoken_question_recorder.dart';
import '../services/tts/tts_service.dart';
import '../widgets/hold_to_talk_button.dart';
import 'guided_camera_screen.dart';

/// Salud: leer informes, recetas y medicinas (Funcionalidad 13.1 y 13.2)
///
/// Al abrirse, lanza la cámara guiada (13.0). Con la foto hecha:
/// - La IA la lee y se dice en voz alta, terminando siempre con "confírmalo
///   con tu médico o farmacéutico".
/// - Si no se lee con seguridad, no se lee nada: se dice por qué y cómo
///   repetir la foto ("Otra foto").
/// - Con la lectura hecha, "Preguntar" (mantener pulsado) permite preguntar.
///
/// Si el usuario sale de la cámara sin hacer la primera foto, se vuelve al
/// menú. Los parámetros opcionales sirven para inyectar fakes en los tests.
class HealthReaderScreen extends StatelessWidget {
  final HealthSubject subject;
  final PhotoCapturer? capturePhoto;
  final HealthReaderService? readerService;
  final ElevenLabsService? speechService;
  final Future<bool> Function()? requestMicPermission;

  /// Reconocimiento de texto para leer sin internet (por defecto ML Kit)
  final OnDeviceTextRecognizer? textRecognizer;

  /// Dónde se guardan las fotos y si ya se aceptó guardarlas (13.3)
  final HealthPhotoStore? photoStore;
  final HealthSaveConsent? saveConsent;

  const HealthReaderScreen({
    super.key,
    required this.subject,
    this.capturePhoto,
    this.readerService,
    this.speechService,
    this.requestMicPermission,
    this.textRecognizer,
    this.photoStore,
    this.saveConsent,
  });

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<HealthReaderProvider>(
      create: (context) {
        final speech = speechService ?? _readOptional<ElevenLabsService>(context);
        final connectivity = _readOptional<ConnectivityService>(context);
        return HealthReaderProvider(
          ocr: textRecognizer ?? (kIsWeb ? null : MlKitTextRecognizer()),
          connectivity: connectivity,
          store: photoStore ?? (kIsWeb ? null : PhotoManagerHealthPhotoStore()),
          consent: saveConsent ?? HiveHealthSaveConsent(),
          subject: subject,
          reader: readerService ?? HealthReaderService.fromConfig(),
          tts: context.read<TTSService>(),
          recorder: speech == null
              ? null
              : SpokenQuestionRecorder(
                  speech: speech,
                  connectivity: connectivity,
                  requestMicPermission: requestMicPermission,
                ),
        );
      },
      child: _HealthReaderView(capturePhoto: capturePhoto ?? GuidedCameraScreen.capture),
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

class _HealthReaderView extends StatefulWidget {
  final PhotoCapturer capturePhoto;

  const _HealthReaderView({required this.capturePhoto});

  @override
  State<_HealthReaderView> createState() => _HealthReaderViewState();
}

class _HealthReaderViewState extends State<_HealthReaderView> {
  final ScrollController _panelScroll = ScrollController();
  bool _showingError = false;
  bool _capturing = false;
  int _lastPanelSignature = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _capture(leaveIfCancelled: true));
  }

  @override
  void dispose() {
    _panelScroll.dispose();
    super.dispose();
  }

  /// Abre la cámara guiada y lee la foto.
  ///
  /// [leaveIfCancelled]: si se sale de la cámara sin foto, se vuelve al menú
  /// (la primera vez, y al repetir con el gesto de atrás: atrás desde la
  /// lectura lleva a la cámara, y atrás otra vez, al menú). Con "Otra foto",
  /// salir de la cámara deja la lectura anterior.
  Future<void> _capture({bool leaveIfCancelled = false}) async {
    if (_capturing) return;
    final provider = context.read<HealthReaderProvider>();
    _capturing = true;
    if (provider.isSpeaking) await provider.stopSpeaking();
    if (!mounted) return;
    final photo = await widget.capturePhoto(context, provider.subject.captureSubject);
    _capturing = false;
    if (!mounted) return;
    if (photo == null) {
      // pop y no maybePop: el PopScope de esta pantalla bloquea maybePop
      if (leaveIfCancelled) Navigator.of(context).pop();
      return;
    }
    await provider.readPhoto(photo);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HealthReaderProvider>();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showPendingError());

    // El gesto o botón de atrás del sistema repite la foto (abre la cámara). El
    // botón Volver de arriba sigue llevando al menú.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_capture(leaveIfCancelled: true));
      },
      child: Scaffold(
        appBar: AppBar(
          title: Semantics(header: true, child: Text(provider.subject.title)),
          leading: Semantics(
            label: 'Volver',
            hint: 'Toca dos veces para volver al menú',
            button: true,
            excludeSemantics: true,
            child: IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ),
        body: SafeArea(
          child: provider.photo == null
              ? _waitingForPhoto()
              : Column(
                  children: [
                    const _NoAdviceNotice(),
                    _PhotoStrip(photo: provider.photo!),
                    Expanded(child: _buildPanel(provider)),
                    if (_showAskButton(provider)) _buildAskBar(provider),
                    _buildControls(provider),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _waitingForPhoto() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'Abriendo la cámara...',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  // ========================================
  // Panel de lectura
  // ========================================

  Widget _buildPanel(HealthReaderProvider provider) {
    final theme = Theme.of(context);
    final reading = provider.reading;

    final List<Widget> children;
    switch (provider.status) {
      case HealthReaderStatus.waitingPhoto:
      case HealthReaderStatus.reading:
        children = [_progress('Leyendo, un momento...')];
      case HealthReaderStatus.readingOffline:
        children = [_progress(provider.offlineBecauseNoInternet
            ? 'Sin internet. Buscando el texto de la foto...'
            : 'Buscando el texto de la foto...')];
      case HealthReaderStatus.offlineDone:
        children = [
          _header(
            provider.offlineBecauseNoInternet ? Icons.wifi_off : Icons.text_snippet,
            provider.offlineBecauseNoInternet ? 'Lectura sin internet' : 'Lectura básica',
          ),
          const SizedBox(height: 12),
          _OfflineWarning(text: provider.offlineReading!.warningText),
          const SizedBox(height: 12),
          _body(provider.offlineReading!.displayText),
          const SizedBox(height: 12),
          _body(provider.offlineReading!.closingText),
        ];
      case HealthReaderStatus.offlineNoText:
        children = [
          _header(
            provider.offlineBecauseNoInternet ? Icons.wifi_off : Icons.text_snippet,
            'No reconozco texto',
          ),
          const SizedBox(height: 12),
          _body(provider.offlineReading!.noTextText),
        ];
      case HealthReaderStatus.failed:
        children = [_status('No pude leer la foto. Toca Reintentar u Otra foto.')];
      case HealthReaderStatus.unreadable:
        children = [
          _header(Icons.report_problem, 'No se lee bien'),
          const SizedBox(height: 12),
          _body(reading!.spokenText),
        ];
      case HealthReaderStatus.done:
        children = [
          _header(_iconFor(reading!.kind), reading.kind.label),
          const SizedBox(height: 12),
          _body(reading.spokenText),
          for (final turn in provider.turns) _buildTurn(turn),
          ..._questionStatus(provider),
        ];
    }

    _scrollPanelToEndIfChanged(provider);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: theme.colorScheme.primary, width: 3)),
      ),
      child: Semantics(
        container: true,
        label: 'Lo que pone',
        child: SingleChildScrollView(
          controller: _panelScroll,
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      ),
    );
  }

  Widget _header(IconData icon, String text) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      header: true,
      child: Row(
        children: [
          Icon(icon, size: 32, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: color)),
          ),
        ],
      ),
    );
  }

  Widget _body(String text) => Text(
        text,
        style: TextStyle(fontSize: 26, height: 1.4, color: Theme.of(context).colorScheme.onSurface),
      );

  Widget _status(String text) => Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      );

  Widget _progress(String text) => Row(
        children: [
          const SizedBox(width: 32, height: 32, child: CircularProgressIndicator(strokeWidth: 4)),
          const SizedBox(width: 16),
          Expanded(child: _status(text)),
        ],
      );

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
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 6),
            _body(turn.answer),
          ],
        ),
      ),
    );
  }

  List<Widget> _questionStatus(HealthReaderProvider provider) {
    switch (provider.questionState) {
      case HealthQuestionState.idle:
        return const [];
      case HealthQuestionState.listening:
        final transcript = provider.liveTranscript;
        return [
          const SizedBox(height: 20),
          _status('Te escucho. Suelta el botón cuando termines.'),
          if (transcript.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('"$transcript"', style: const TextStyle(fontSize: 24, fontStyle: FontStyle.italic)),
          ],
        ];
      case HealthQuestionState.transcribing:
        return [const SizedBox(height: 20), _progress('Un momento...')];
      case HealthQuestionState.answering:
        return [
          const SizedBox(height: 20),
          _progress('Buscando la respuesta a: "${provider.pendingQuestion ?? ''}"'),
        ];
    }
  }

  void _scrollPanelToEndIfChanged(HealthReaderProvider provider) {
    final signature = Object.hash(provider.turns.length, provider.questionState);
    if (signature == _lastPanelSignature) return;
    _lastPanelSignature = signature;
    if (provider.turns.isEmpty && provider.questionState == HealthQuestionState.idle) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_panelScroll.hasClients) return;
      _panelScroll.jumpTo(_panelScroll.position.maxScrollExtent);
    });
  }

  IconData _iconFor(HealthDocKind kind) => switch (kind) {
        HealthDocKind.medicine => Icons.medication,
        HealthDocKind.prescription => Icons.receipt_long,
        HealthDocKind.labResults => Icons.monitor_heart,
        HealthDocKind.report || HealthDocKind.other => Icons.description,
      };

  // ========================================
  // Botones
  // ========================================

  bool _showAskButton(HealthReaderProvider provider) =>
      provider.questionsAvailable &&
      (provider.status == HealthReaderStatus.done || provider.questionState != HealthQuestionState.idle);

  Widget _buildAskBar(HealthReaderProvider provider) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
      child: HoldToTalkButton(
        state: switch (provider.questionState) {
          HealthQuestionState.idle => HoldToTalkState.idle,
          HealthQuestionState.listening => HoldToTalkState.listening,
          HealthQuestionState.transcribing || HealthQuestionState.answering => HoldToTalkState.busy,
        },
        enabled: provider.canAsk || provider.questionState == HealthQuestionState.listening,
        onStart: provider.startQuestion,
        onFinish: provider.finishQuestion,
        idleLabel: 'Preguntar sobre lo que pone',
      ),
    );
  }

  Widget _buildControls(HealthReaderProvider provider) {
    final reading = provider.status == HealthReaderStatus.reading ||
        provider.status == HealthReaderStatus.readingOffline;
    return Container(
      color: Theme.of(context).colorScheme.surface,
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Expanded(
            child: _ControlButton(
              icon: Icons.camera_alt,
              label: 'Otra foto',
              hint: 'Toca dos veces para abrir la cámara y hacer otra foto',
              onPressed: reading ? null : () => _capture(),
            ),
          ),
          const SizedBox(width: 8),
          // En medio, como en el lector de fotos: Detener / Repetir / Reintentar
          Expanded(child: _mainAction(provider)),
          const SizedBox(width: 8),
          Expanded(
            child: _ControlButton(
              icon: provider.saved ? Icons.check : Icons.save_alt,
              label: provider.saved ? 'Guardada' : 'Guardar',
              hint: provider.saved
                  ? 'La foto ya está en el álbum ${provider.album.albumName}'
                  : 'Toca dos veces para guardar la foto en el álbum ${provider.album.albumName}',
              onPressed: provider.canSave ? _save : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _mainAction(HealthReaderProvider provider) {
    // Antes que "Detener": la voz dice justo "toca Leer con internet"
    if (provider.canReadOnline) {
      return _ControlButton(
        icon: Icons.cloud_done,
        label: 'Leer con internet',
        hint: 'Ya hay internet. Toca dos veces para una lectura más fiable de la misma foto',
        onPressed: provider.readWithInternet,
      );
    }
    if (provider.isSpeaking) {
      return _ControlButton(
        icon: Icons.stop,
        label: 'Detener',
        hint: 'Toca dos veces para dejar de leer',
        onPressed: provider.stopSpeaking,
      );
    }
    switch (provider.status) {
      case HealthReaderStatus.waitingPhoto:
      case HealthReaderStatus.reading:
      case HealthReaderStatus.readingOffline:
        return const _ControlButton(
          icon: Icons.hourglass_bottom,
          label: 'Leyendo',
          hint: 'Espera mientras leo la foto',
          onPressed: null,
        );
      case HealthReaderStatus.failed:
        return _ControlButton(
          icon: Icons.refresh,
          label: 'Reintentar',
          hint: 'Toca dos veces para intentar leer la misma foto otra vez',
          onPressed: provider.retryReading,
        );
      case HealthReaderStatus.done:
      case HealthReaderStatus.unreadable:
      case HealthReaderStatus.offlineDone:
      case HealthReaderStatus.offlineNoText:
        return _ControlButton(
          icon: Icons.replay,
          label: 'Repetir',
          hint: 'Toca dos veces para escucharlo otra vez',
          onPressed: provider.repeat,
        );
    }
  }

  /// Guardar en la galería. La primera vez se pregunta: la foto quedará en la
  /// galería y, si hay copia en la nube, también allí.
  Future<void> _save() async {
    final provider = context.read<HealthReaderProvider>();
    if (!await provider.needsSaveConsent()) {
      await provider.savePhoto();
      return;
    }
    if (!mounted) return;
    const question = 'La foto se guardará en la galería del teléfono, en un álbum de Lamb. '
        'Si tienes copia de las fotos en la nube, como Google Fotos, también se guardará allí. '
        '¿La guardo?';
    if (provider.isSpeaking) await provider.stopSpeaking();
    if (!mounted) return;
    unawaited(context.read<TTSService>().speak(question));
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Semantics(
          header: true,
          child: const Text('Guardar la foto', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
        ),
        content: const Text(question, style: TextStyle(fontSize: 24)),
        actions: [
          _DialogButton(label: 'Guardar', onPressed: () => Navigator.of(dialogContext).pop(true)),
          _DialogButton(label: 'No guardar', onPressed: () => Navigator.of(dialogContext).pop(false)),
        ],
      ),
    );
    if (!mounted) return;
    if (accepted == true) {
      await provider.savePhoto(consentGiven: true);
    } else {
      unawaited(context.read<TTSService>().speak('De acuerdo, no la guardo.'));
    }
  }

  Future<void> _showPendingError() async {
    if (!mounted || _showingError) return;
    final provider = context.read<HealthReaderProvider>();
    final error = provider.takePendingError();
    if (error == null) return;

    _showingError = true;
    developer.log('Showing error ${error.code}', name: 'HealthReaderScreen');
    await ErrorHandlerService.handleError(
      context: context,
      error: error,
      service: 'HealthReaderScreen',
      canRetry: error.canRetry,
      onRetry:
          provider.lastErrorSource == HealthErrorSource.reading ? provider.retryReading : provider.retryLastQuestion,
    );
    _showingError = false;
  }
}

/// Aviso fijo: la app lee, no aconseja
class _NoAdviceNotice extends StatelessWidget {
  const _NoAdviceNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.menuBack,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: const Text(
        'Solo leo lo que pone. No doy consejos médicos.',
        style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.onCategory),
      ),
    );
  }
}

/// Aviso de poca fiabilidad de la lectura sin internet (también se dice antes de leer)
class _OfflineWarning extends StatelessWidget {
  const _OfflineWarning({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.voiceOffline,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber, color: AppColors.onVoiceOffline, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.onVoiceOffline),
            ),
          ),
        ],
      ),
    );
  }
}

/// Miniatura de la foto (para que quien ayuda vea qué se leyó)
class _PhotoStrip extends StatelessWidget {
  final Uint8List photo;

  const _PhotoStrip({required this.photo});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Foto que se ha leído',
      excludeSemantics: true,
      child: Container(
        color: Colors.black,
        height: MediaQuery.of(context).size.height * 0.22,
        width: double.infinity,
        child: Image.memory(
          photo,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const Center(
            child: Icon(Icons.broken_image, size: 64, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Botón del aviso de guardar: ancho completo y 80 dp
class _DialogButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _DialogButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: SizedBox(
          width: double.infinity,
          height: 80,
          child: ElevatedButton(
            onPressed: onPressed,
            child: Text(label, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }
}

/// Botón de control: icono grande + texto, 88 dp de alto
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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 36),
                Text(label, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
