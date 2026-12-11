import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config/image_reader_config.dart';
import '../errors/app_error.dart';
import '../errors/error_category.dart';
import '../errors/error_codes.dart';
import '../models/image_chat_turn.dart';
import '../models/image_description.dart';
import '../services/connectivity_service.dart';
import '../services/elevenlabs_service.dart';
import '../services/gallery_service.dart';
import '../services/tts/tts_service.dart';
import '../services/image_reader_service.dart';

/// Estado general de la pantalla del lector de imágenes
enum ImageReaderStatus {
  /// Aún no se ha llamado a [ImageReaderProvider.initialize]
  initial,

  /// Esperando respuesta al diálogo de permiso del sistema
  requestingPermission,

  /// El usuario no dio permiso para ver las fotos
  permissionDenied,

  /// Cargando la primera página de fotos
  loading,

  /// La galería no tiene fotos
  empty,

  /// Fotos cargadas y listas para navegar
  ready,

  /// Error al cargar la galería
  error,
}

/// Estado de la lectura de UNA foto
enum AnalysisState {
  /// Todavía no se ha pedido a la IA
  idle,

  /// Esperando respuesta de la IA
  analyzing,

  /// Descripción disponible
  done,

  /// La IA falló. Solo se reintenta si el usuario lo pide.
  failed,
}

/// Estado de una pregunta por voz sobre la foto actual (Fase 2)
enum QuestionState {
  /// Sin pregunta en curso
  idle,

  /// Grabando la pregunta (el usuario mantiene pulsado "Preguntar")
  listening,

  /// El usuario soltó el botón: esperando la transcripción final
  transcribing,

  /// Esperando la respuesta de la IA
  answering,
}

/// Qué acción falló, para elegir qué hace el botón "Reintentar"
enum ImageReaderErrorSource {
  /// Permiso o carga de la galería → `initialize`
  gallery,

  /// Lectura de la foto → `retryCurrent`
  reading,

  /// Pregunta por voz → `retryLastQuestion`
  question,
}

class ImageAnalysis {
  final AnalysisState state;
  final ImageDescription? description;

  const ImageAnalysis._(this.state, [this.description]);

  static const idle = ImageAnalysis._(AnalysisState.idle);
  static const analyzing = ImageAnalysis._(AnalysisState.analyzing);
  static const failed = ImageAnalysis._(AnalysisState.failed);

  factory ImageAnalysis.done(ImageDescription description) =>
      ImageAnalysis._(AnalysisState.done, description);
}

/// Provider del Lector de Imágenes (Feature 6.4)
///
/// Flujo:
/// 1. Pide permiso de fotos y carga la galería (paginada)
/// 2. El usuario desliza entre fotos a pantalla completa
/// 3. Si una foto permanece en pantalla [dwellDuration] (2 s por defecto),
///    se envía a la IA de visión y la descripción se lee con TTS
/// 4. Las descripciones se guardan en memoria: volver a una foto ya leída
///    la repite sin coste
///
/// Sin reintentos automáticos: si una lectura falla, se publica el error en
/// [takePendingError] para que la pantalla lo muestre con
/// `ErrorHandlerService`, y solo se reintenta con [retryCurrent].
///
/// Fase 2 - preguntas por voz: con la foto ya leída, el usuario mantiene
/// pulsado "Preguntar" ([startQuestion] / [finishQuestion]), la pregunta se
/// transcribe con ElevenLabs y la IA responde sobre la misma foto. El
/// historial de preguntas se guarda por foto, en memoria.
///
/// Este provider es dueño de [ImageReaderService] y lo libera en [dispose].
/// [ElevenLabsService] es compartido por la app: solo se detiene, no se libera.
class ImageReaderProvider extends ChangeNotifier {
  final GalleryService _gallery;
  final ImageReaderService _reader;
  final TTSService _tts;
  final ElevenLabsService? _speech;
  final ConnectivityService? _connectivity;
  final Future<bool> Function() _requestMicPermission;
  final Duration _dwellDuration;
  final Duration _transcriptGrace;
  final int _pageSize;

  ImageReaderProvider({
    required GalleryService gallery,
    required ImageReaderService reader,
    required TTSService tts,
    ElevenLabsService? speech,
    ConnectivityService? connectivity,
    Future<bool> Function()? requestMicPermission,
    Duration dwellDuration = ImageReaderConfig.dwellDuration,
    Duration transcriptGrace = ImageReaderConfig.transcriptGrace,
    int pageSize = ImageReaderConfig.pageSize,
  })  : _gallery = gallery,
        _reader = reader,
        _tts = tts,
        _speech = speech,
        _connectivity = connectivity,
        _requestMicPermission =
            requestMicPermission ?? _defaultRequestMicPermission,
        _dwellDuration = dwellDuration,
        _transcriptGrace = transcriptGrace,
        _pageSize = pageSize;

  static Future<bool> _defaultRequestMicPermission() async =>
      (await Permission.microphone.request()).isGranted;

  ImageReaderStatus _status = ImageReaderStatus.initial;
  bool _hasLimitedAccess = false;

  final List<GalleryImage> _images = [];
  int _currentIndex = 0;
  int _nextPage = 0;
  bool _hasMorePages = true;
  bool _isLoadingMore = false;

  final Map<String, ImageAnalysis> _analyses = {};
  Timer? _dwellTimer;
  bool _isSpeaking = false;

  /// Se desactiva tras un error de configuración (ej. falta API key) para
  /// no repetir el mismo diálogo de error en cada foto.
  bool _autoReadEnabled = true;

  AppError? _pendingError;
  ImageReaderErrorSource _lastErrorSource = ImageReaderErrorSource.gallery;
  bool _disposed = false;

  // Fase 2: preguntas por voz
  final Map<String, List<ImageChatTurn>> _conversations = {};
  QuestionState _questionState = QuestionState.idle;
  String _liveTranscript = '';
  String? _pendingQuestion;
  String? _lastFailedQuestion;
  StreamSubscription<String>? _speechSubscription;

  /// Se incrementa al empezar o cancelar una pregunta: las operaciones
  /// asíncronas de una pregunta anterior lo comparan para saber si siguen
  /// vigentes.
  int _questionToken = 0;

  /// Bytes de la última imagen enviada a la IA. Las preguntas reenvían
  /// exactamente los mismos bytes para aprovechar la caché del proveedor.
  String? _sentBytesImageId;
  Uint8List? _sentBytes;

  // ========================================
  // Getters
  // ========================================

  ImageReaderStatus get status => _status;
  bool get hasLimitedAccess => _hasLimitedAccess;
  List<GalleryImage> get images => List.unmodifiable(_images);
  int get currentIndex => _currentIndex;
  bool get isSpeaking => _isSpeaking;
  bool get autoReadEnabled => _autoReadEnabled;
  GalleryService get gallery => _gallery;
  QuestionState get questionState => _questionState;

  /// Transcripción en tiempo real mientras se graba la pregunta
  String get liveTranscript => _liveTranscript;

  /// Pregunta que se está respondiendo (estado `answering`)
  String? get pendingQuestion => _pendingQuestion;

  /// Qué acción produjo el último error publicado en [takePendingError]
  ImageReaderErrorSource get lastErrorSource => _lastErrorSource;

  /// Las preguntas por voz están disponibles (hay STT configurado)
  bool get questionsAvailable => _speech != null;

  /// Se puede empezar una pregunta sobre la foto actual
  bool get canAsk =>
      _speech != null &&
      _status == ImageReaderStatus.ready &&
      currentAnalysis.state == AnalysisState.done &&
      _questionState == QuestionState.idle;

  /// Preguntas y respuestas sobre una foto (de la más antigua a la más reciente)
  List<ImageChatTurn> conversationFor(GalleryImage image) =>
      List.unmodifiable(_conversations[image.id] ?? const <ImageChatTurn>[]);

  List<ImageChatTurn> get currentConversation {
    final image = currentImage;
    return image == null ? const [] : conversationFor(image);
  }

  GalleryImage? get currentImage =>
      _images.isEmpty ? null : _images[_currentIndex];

  ImageAnalysis analysisFor(GalleryImage image) =>
      _analyses[image.id] ?? ImageAnalysis.idle;

  ImageAnalysis get currentAnalysis {
    final image = currentImage;
    return image == null ? ImageAnalysis.idle : analysisFor(image);
  }

  /// Devuelve el último error pendiente de mostrar y lo limpia
  AppError? takePendingError() {
    final error = _pendingError;
    _pendingError = null;
    return error;
  }

  // ========================================
  // Ciclo de vida
  // ========================================

  /// Pide permiso y carga la primera página de fotos
  Future<void> initialize() async {
    _setStatus(ImageReaderStatus.requestingPermission);

    final permission = await _gallery.requestPermission();
    if (_disposed) return;

    if (permission == GalleryPermission.denied) {
      _lastErrorSource = ImageReaderErrorSource.gallery;
      _pendingError = AppError(
        category: ErrorCategory.platformChannel,
        code: ErrorCodes.galleryPermissionDenied,
        technicalMessage: 'Photo permission denied',
        userMessage: '',
        canRetry: false,
      );
      _setStatus(ImageReaderStatus.permissionDenied);
      return;
    }
    _hasLimitedAccess = permission == GalleryPermission.limited;

    _setStatus(ImageReaderStatus.loading);
    _images.clear();
    _analyses.clear();
    _conversations.clear();
    _sentBytesImageId = null;
    _sentBytes = null;
    _currentIndex = 0;
    _nextPage = 0;
    _hasMorePages = true;

    try {
      await _loadNextPage();
    } on AppError catch (e) {
      _lastErrorSource = ImageReaderErrorSource.gallery;
      _pendingError = e;
      _setStatus(ImageReaderStatus.error);
      return;
    }
    if (_disposed) return;

    if (_images.isEmpty) {
      _setStatus(ImageReaderStatus.empty);
      return;
    }

    _setStatus(ImageReaderStatus.ready);
    _scheduleDwell();
  }

  /// Llamar cuando el usuario cambia de foto (swipe o botones)
  void onPageChanged(int index) {
    if (index < 0 || index >= _images.length || index == _currentIndex) return;

    developer.log('Page changed to $index', name: 'ImageReaderProvider');
    _currentIndex = index;
    _dwellTimer?.cancel();

    // La lectura y la pregunta de la foto anterior ya no tienen sentido
    if (_isSpeaking) unawaited(stopSpeaking());
    if (_questionState != QuestionState.idle) unawaited(cancelQuestion());

    _notify();
    _maybeLoadMore();
    _scheduleDwell();
  }

  /// Reintenta la lectura de la foto actual (acción explícita del usuario)
  Future<void> retryCurrent() async {
    final image = currentImage;
    if (image == null) return;
    _autoReadEnabled = true;
    _analyses.remove(image.id);
    await _analyze(image);
  }

  /// Lee la foto actual sin esperar el tiempo de permanencia
  Future<void> readCurrentNow() async {
    final image = currentImage;
    if (image == null) return;
    _dwellTimer?.cancel();
    final analysis = analysisFor(image);
    if (analysis.state == AnalysisState.done) {
      await _speak(analysis.description!.spokenText);
    } else if (analysis.state != AnalysisState.analyzing) {
      await _analyze(image);
    }
  }

  /// Vuelve a leer la descripción de la foto actual
  Future<void> repeatCurrent() => readCurrentNow();

  Future<void> stopSpeaking() async {
    _isSpeaking = false;
    _notify();
    try {
      await _tts.stop();
    } catch (e) {
      developer.log('Failed to stop TTS', name: 'ImageReaderProvider', error: e);
    }
  }

  // ========================================
  // Fase 2: preguntas por voz
  // ========================================

  /// Empieza a grabar una pregunta sobre la foto actual.
  ///
  /// Detiene la lectura en curso (el micrófono la captaría) y pide permiso
  /// de micrófono si hace falta.
  Future<void> startQuestion() async {
    final speech = _speech;
    final image = currentImage;
    if (!canAsk || speech == null || image == null) return;

    // Preguntar necesita internet dos veces (la voz y la IA): sin él, se avisa
    // enseguida en vez de dejar al usuario hablando al vacío.
    if (!(_connectivity?.isOnline ?? true)) {
      _publishNoInternet();
      return;
    }

    final token = ++_questionToken;
    _dwellTimer?.cancel();
    _questionState = QuestionState.listening;
    _liveTranscript = '';
    _lastFailedQuestion = null;
    _notify();
    if (_isSpeaking) await stopSpeaking();

    final granted = await _requestMicPermission();
    if (_disposed) return;

    if (!granted) {
      if (token == _questionToken) {
        _questionState = QuestionState.idle;
        _lastErrorSource = ImageReaderErrorSource.question;
        _pendingError = AppError(
          category: ErrorCategory.platformChannel,
          code: ErrorCodes.micPermissionDenied,
          technicalMessage: 'Microphone permission denied',
          userMessage: '',
          canRetry: false,
        );
        _notify();
      }
      return;
    }

    if (token != _questionToken) {
      // Soltó el botón mientras aparecía el diálogo de permiso
      await _speak('Listo. Mantén pulsado el botón Preguntar mientras hablas.');
      return;
    }

    developer.log('Listening for a question', name: 'ImageReaderProvider');
    _speechSubscription = speech.startListening().listen(
      (transcript) {
        if (transcript.isEmpty || token != _questionToken) return;
        _liveTranscript = transcript;
        _notify();
      },
      onError: (Object error) {
        developer.log(
          'Speech stream error',
          name: 'ImageReaderProvider',
          error: error,
        );
        if (error is SpeechUnavailableException && token == _questionToken) {
          // No se pudo conectar con el servicio de voz: la pregunta no puede seguir
          _connectivity?.reportOffline();
          _questionToken++;
          unawaited(_speechSubscription?.cancel());
          _speechSubscription = null;
          unawaited(speech.stopListening());
          _liveTranscript = '';
          _publishNoInternet();
        }
      },
    );
  }

  /// Avisa (diálogo + voz) de que preguntar necesita internet
  void _publishNoInternet() {
    _questionState = QuestionState.idle;
    _lastErrorSource = ImageReaderErrorSource.question;
    _pendingError = AppError(
      category: ErrorCategory.network,
      code: ErrorCodes.netNoInternet,
      technicalMessage: 'No internet to ask about the photo',
      userMessage: '',
      canRetry: false,
    );
    _notify();
  }

  /// El usuario soltó "Preguntar": transcribe y envía la pregunta a la IA.
  Future<void> finishQuestion() async {
    if (_questionState != QuestionState.listening) return;
    final image = currentImage;
    final subscription = _speechSubscription;

    if (subscription == null || image == null) {
      // Aún esperando el permiso de micrófono: se cancela la pregunta
      _questionToken++;
      _questionState = QuestionState.idle;
      _notify();
      return;
    }

    final token = _questionToken;
    _questionState = QuestionState.transcribing;
    _notify();

    await _speech?.stopListening();
    // La transcripción final llega unos instantes después del commit
    await Future<void>.delayed(_transcriptGrace);
    // Sin await: la cancelación no aporta nada que esperar
    unawaited(subscription.cancel());
    if (identical(_speechSubscription, subscription)) _speechSubscription = null;
    if (_disposed || token != _questionToken) return;

    final question = _liveTranscript.trim();
    if (question.isEmpty) {
      developer.log('No question transcribed', name: 'ImageReaderProvider');
      _questionState = QuestionState.idle;
      _notify();
      await _speak(
        'No te escuché. Mantén pulsado el botón Preguntar mientras hablas.',
      );
      return;
    }

    await _ask(image, question, token);
  }

  /// Cancela la pregunta en curso (por ejemplo, al cambiar de foto).
  ///
  /// Si la IA ya estaba respondiendo, la respuesta se guarda en el
  /// historial de esa foto, pero no se lee.
  Future<void> cancelQuestion() async {
    if (_questionState == QuestionState.idle) return;
    final wasRecording = _questionState == QuestionState.listening ||
        _questionState == QuestionState.transcribing;
    _questionToken++;
    _questionState = QuestionState.idle;
    _liveTranscript = '';
    _pendingQuestion = null;
    _notify();

    final subscription = _speechSubscription;
    _speechSubscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    if (wasRecording) await _speech?.stopListening();
  }

  /// Vuelve a enviar la última pregunta que falló (acción del usuario)
  Future<void> retryLastQuestion() async {
    final question = _lastFailedQuestion;
    final image = currentImage;
    if (question == null || image == null || !canAsk) return;
    await _ask(image, question, ++_questionToken);
  }

  Future<void> _ask(GalleryImage image, String question, int token) async {
    final description = analysisFor(image).description;
    if (description == null) return;

    developer.log('Asking about ${image.id}', name: 'ImageReaderProvider');
    _questionState = QuestionState.answering;
    _pendingQuestion = question;
    _lastFailedQuestion = null;
    _notify();
    unawaited(_speak('Buscando la respuesta.'));

    try {
      final bytes = await _bytesFor(image);
      final answer = await _reader.askAboutImage(
        bytes,
        description: description,
        history: conversationFor(image),
        question: question,
      );
      if (_disposed) return;

      _conversations
          .putIfAbsent(image.id, () => [])
          .add(ImageChatTurn(question: question, answer: answer));

      if (token != _questionToken) {
        _notify();
        return;
      }
      _questionState = QuestionState.idle;
      _pendingQuestion = null;
      _notify();

      // Solo leer si el usuario sigue mirando esta foto
      if (currentImage == image) await _speak(answer);
    } catch (e, stackTrace) {
      if (_disposed) return;
      final error = _toAppError(e, stackTrace);
      developer.log(
        'Question failed for ${image.id}: ${error.code}',
        name: 'ImageReaderProvider',
        error: error,
      );
      if (token != _questionToken) return;

      _questionState = QuestionState.idle;
      _pendingQuestion = null;
      if (_isSpeaking) await stopSpeaking();
      if (currentImage == image) {
        _lastFailedQuestion = question;
        _lastErrorSource = ImageReaderErrorSource.question;
        _pendingError = error;
      }
      _notify();
    }
  }

  /// Bytes JPEG de la foto: reutiliza los enviados en la lectura si es la
  /// misma foto (misma imagen byte a byte = lectura de caché en la IA).
  Future<Uint8List> _bytesFor(GalleryImage image) async {
    if (_sentBytesImageId == image.id && _sentBytes != null) return _sentBytes!;

    final bytes = await _gallery.loadImageBytes(
      image,
      maxSide: ImageReaderConfig.maxImageSide,
      quality: ImageReaderConfig.jpegQuality,
    );
    if (bytes == null) {
      throw AppError(
        category: ErrorCategory.platformChannel,
        code: ErrorCodes.galleryLoadFailed,
        technicalMessage: 'Image ${image.id} no longer available',
        userMessage: 'Esta foto ya no está disponible.',
        canRetry: false,
      );
    }
    _sentBytesImageId = image.id;
    _sentBytes = bytes;
    return bytes;
  }

  AppError _toAppError(Object e, StackTrace stackTrace) => e is AppError
      ? e
      : AppError(
          category: ErrorCategory.llm,
          code: ErrorCodes.visionRequestFailed,
          technicalMessage: e.toString(),
          userMessage: '',
          canRetry: true,
          stackTrace: stackTrace,
        );

  @override
  void dispose() {
    _disposed = true;
    _dwellTimer?.cancel();
    if (_isSpeaking) unawaited(_tts.stop());
    final subscription = _speechSubscription;
    _speechSubscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
      unawaited(_speech?.stopListening());
    }
    _reader.dispose();
    super.dispose();
  }

  // ========================================
  // Lógica interna
  // ========================================

  void _scheduleDwell() {
    _dwellTimer?.cancel();
    if (!_autoReadEnabled || currentImage == null) return;
    _dwellTimer = Timer(_dwellDuration, _onDwellElapsed);
  }

  void _onDwellElapsed() {
    final image = currentImage;
    if (_disposed || image == null) return;

    final analysis = analysisFor(image);
    switch (analysis.state) {
      case AnalysisState.idle:
        unawaited(_analyze(image));
        break;
      case AnalysisState.done:
        // Foto ya leída: repetir desde caché (sin coste)
        unawaited(_speak(analysis.description!.spokenText));
        break;
      case AnalysisState.analyzing:
      case AnalysisState.failed:
        // Ya en curso, o falló y espera a que el usuario pida reintentar
        break;
    }
  }

  Future<void> _analyze(GalleryImage image) async {
    _analyses[image.id] = ImageAnalysis.analyzing;
    _notify();
    unawaited(_speak('Leyendo la foto, un momento.'));

    try {
      final bytes = await _bytesFor(image);
      final description = await _reader.describeImage(bytes);
      if (_disposed) return;

      _analyses[image.id] = ImageAnalysis.done(description);
      _notify();

      // Solo leer si el usuario sigue mirando esta foto
      if (currentImage == image) {
        await _speak(description.spokenText);
      }
    } catch (e, stackTrace) {
      if (_disposed) return;
      final error = _toAppError(e, stackTrace);
      developer.log(
        'Analysis failed for ${image.id}: ${error.code}',
        name: 'ImageReaderProvider',
        error: error,
      );

      _analyses[image.id] = ImageAnalysis.failed;
      if (!error.canRetry) _autoReadEnabled = false;
      if (_isSpeaking) await stopSpeaking();

      // Solo molestar al usuario si sigue en esta foto
      if (currentImage == image) {
        _lastErrorSource = ImageReaderErrorSource.reading;
        _pendingError = error;
      }
      _notify();
    }
  }

  Future<void> _speak(String text) async {
    if (_disposed) return;
    _isSpeaking = true;
    _notify();
    try {
      await _tts.speak(
        text,
        onComplete: () {
          _isSpeaking = false;
          _notify();
        },
        onError: (_) {
          _isSpeaking = false;
          _notify();
        },
      );
    } catch (e) {
      // TTS no debe romper la navegación
      developer.log('TTS failed', name: 'ImageReaderProvider', error: e);
      _isSpeaking = false;
      _notify();
    }
  }

  void _maybeLoadMore() {
    final nearEnd =
        _currentIndex >= _images.length - ImageReaderConfig.loadMoreThreshold;
    if (nearEnd && _hasMorePages && !_isLoadingMore) {
      unawaited(_loadMoreSilently());
    }
  }

  /// Falla silenciosa: el usuario puede seguir con las fotos ya cargadas
  Future<void> _loadMoreSilently() async {
    try {
      await _loadNextPage();
    } catch (e) {
      developer.log('Failed to load more', name: 'ImageReaderProvider', error: e);
    }
  }

  Future<void> _loadNextPage() async {
    _isLoadingMore = true;
    try {
      final page = await _gallery.loadImages(
        page: _nextPage,
        pageSize: _pageSize,
      );
      if (_disposed) return;
      _images.addAll(page);
      _nextPage++;
      _hasMorePages = page.length == _pageSize;
      _notify();
    } finally {
      _isLoadingMore = false;
    }
  }

  void _setStatus(ImageReaderStatus status) {
    _status = status;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
