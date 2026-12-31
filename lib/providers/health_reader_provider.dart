import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import '../errors/app_error.dart';
import '../errors/error_category.dart';
import '../errors/error_codes.dart';
import '../models/health_reading.dart';
import '../models/image_chat_turn.dart';
import '../models/offline_reading.dart';
import '../services/connectivity_service.dart';
import '../services/health_photo_store.dart';
import '../services/health_reader_service.dart';
import '../services/ocr/on_device_text_recognizer.dart';
import '../services/spoken_question_recorder.dart';
import '../services/usage_analytics.dart';
import '../services/tts/tts_service.dart';

/// Estado de la lectura de la foto
enum HealthReaderStatus {
  /// Esperando la foto de la cámara guiada
  waitingPhoto,

  /// Esperando a la IA
  reading,

  /// Leída con seguridad
  done,

  /// La IA dice que no se lee bien (y por qué)
  unreadable,

  /// La IA falló (red, tiempo...). Solo se reintenta si el usuario lo pide.
  failed,

  /// Sin internet: leyendo el texto con el reconocimiento del teléfono
  readingOffline,

  /// Sin internet: texto reconocido leído con el aviso de poca fiabilidad
  offlineDone,

  /// Sin internet: no se reconoce ningún texto
  offlineNoText,
}

/// Pregunta por voz sobre lo leído
enum HealthQuestionState { idle, listening, transcribing, answering }

/// Qué falló, para elegir qué hace "Reintentar"
enum HealthErrorSource { reading, question }

/// Lectura de Salud (Funcionalidad 13.1 informes y recetas, 13.2 medicinas)
///
/// Recibe la foto de la cámara guiada, la lee con IA y la dice en voz alta.
/// Si la IA dice que no se lee con seguridad, NO se lee nada: se explica por
/// qué y cómo hacer otra foto ([HealthReading.spokenText]). Con la lectura
/// hecha, se puede preguntar por voz (como en el lector de fotos).
///
/// Sin internet (13.5): lee el texto con el reconocimiento del propio teléfono,
/// **siempre** con el aviso de poca fiabilidad antes ([OfflineReading]), sin
/// preguntas. También si la IA falla por la red. Cuando vuelve la conexión,
/// ofrece "Leer con internet".
///
/// Es dueño de [HealthReaderService], del [SpokenQuestionRecorder] y del
/// reconocimiento de texto.
class HealthReaderProvider extends ChangeNotifier {
  final HealthSubject subject;
  final HealthReaderService _reader;
  final TTSService _tts;
  final SpokenQuestionRecorder? _recorder;
  final OnDeviceTextRecognizer? _ocr;
  final ConnectivityService? _connectivity;
  final HealthPhotoStore? _store;
  final HealthSaveConsent? _consent;
  final DateTime Function() _now;

  HealthReaderProvider({
    required this.subject,
    required HealthReaderService reader,
    required TTSService tts,
    SpokenQuestionRecorder? recorder,
    OnDeviceTextRecognizer? ocr,
    ConnectivityService? connectivity,
    HealthPhotoStore? store,
    HealthSaveConsent? consent,
    DateTime Function()? now,
  })  : _store = store,
        _consent = consent,
        _now = now ?? DateTime.now,
        _reader = reader,
        _tts = tts,
        _recorder = recorder,
        _ocr = ocr,
        _connectivity = connectivity {
    _recorder?.onChanged = _notify;
    _recorder?.onUnavailable = () => _publishQuestionError(_noInternetError());
    _connectivity?.addListener(_onConnectivityChanged);
  }

  HealthReaderStatus _status = HealthReaderStatus.waitingPhoto;
  Uint8List? _photo;
  HealthReading? _reading;
  OfflineReading? _offlineReading;
  OfflineReason _offlineReason = OfflineReason.noInternet;
  bool _announcedOnline = false;
  bool _saved = false;
  bool _saving = false;
  final List<ImageChatTurn> _turns = [];
  HealthQuestionState _questionState = HealthQuestionState.idle;
  String? _pendingQuestion;
  String? _lastFailedQuestion;
  AppError? _pendingError;
  HealthErrorSource _lastErrorSource = HealthErrorSource.reading;
  bool _isSpeaking = false;
  bool _disposed = false;

  /// Cambia con cada foto nueva: una lectura o pregunta de la foto anterior
  /// que llegue tarde se descarta
  int _photoToken = 0;

  HealthReaderStatus get status => _status;
  Uint8List? get photo => _photo;
  HealthReading? get reading => _reading;
  OfflineReading? get offlineReading => _offlineReading;

  /// ¿La lectura básica es porque no hay internet (y no porque la IA falló)?
  bool get offlineBecauseNoInternet => _offlineReason == OfflineReason.noInternet;

  bool get isOnline => _connectivity?.isOnline ?? true;

  /// La foto actual ya está en la galería
  bool get saved => _saved;

  /// Se puede guardar la foto (13.3): con la lectura terminada, una sola vez
  bool get canSave =>
      _store != null &&
      _photo != null &&
      !_saved &&
      !_saving &&
      _status != HealthReaderStatus.reading &&
      _status != HealthReaderStatus.readingOffline;

  /// Álbum donde se guardará: según lo leído, o la opción del menú
  HealthAlbum get album => HealthAlbum.forReading(subject, _reading?.kind);

  /// Lectura sin internet en pantalla y ya hay conexión: "Leer con internet"
  bool get canReadOnline =>
      isOnline &&
      (_status == HealthReaderStatus.offlineDone || _status == HealthReaderStatus.offlineNoText);
  List<ImageChatTurn> get turns => List.unmodifiable(_turns);
  HealthQuestionState get questionState => _questionState;
  String? get pendingQuestion => _pendingQuestion;
  String get liveTranscript => _recorder?.liveTranscript ?? '';
  bool get isSpeaking => _isSpeaking;
  HealthErrorSource get lastErrorSource => _lastErrorSource;
  bool get questionsAvailable => _recorder != null;

  bool get canAsk =>
      _recorder != null && _status == HealthReaderStatus.done && _questionState == HealthQuestionState.idle;

  /// Devuelve el último error pendiente de mostrar y lo limpia
  AppError? takePendingError() {
    final error = _pendingError;
    _pendingError = null;
    return error;
  }

  // ========================================
  // Lectura
  // ========================================

  /// Lee una foto nueva (borra la lectura y las preguntas anteriores)
  Future<void> readPhoto(Uint8List photo) async {
    final token = ++_photoToken;
    if (_questionState != HealthQuestionState.idle) await cancelQuestion();
    final isNewPhoto = !identical(photo, _photo);
    if (isNewPhoto) _saved = false;
    _photo = photo;
    _reading = null;
    _offlineReading = null;
    _announcedOnline = false;
    _turns.clear();
    _lastFailedQuestion = null;

    if (!isOnline && _ocr != null) {
      await _readOffline(photo, token, OfflineReason.noInternet);
      return;
    }

    _status = HealthReaderStatus.reading;
    _notify();
    // "Foto hecha" se dice aquí y no en la cámara: dos frases seguidas se cortan
    unawaited(_speak(isNewPhoto ? 'Foto hecha. Leyendo, un momento.' : 'Leyendo, un momento.'));

    try {
      final reading = await _reader.read(photo, subject);
      if (_disposed || token != _photoToken) return;
      _reading = reading;
      _status = reading.legible ? HealthReaderStatus.done : HealthReaderStatus.unreadable;
      UsageAnalytics.instance.healthRead(
        subject: subject.name,
        result: reading.legible ? 'ok' : 'unreadable',
        detail: reading.legible ? null : reading.problem?.name,
      );
      _notify();
      await _speak(reading.spokenText);
    } catch (e, stackTrace) {
      if (_disposed || token != _photoToken) return;
      final error = _toAppError(e, stackTrace);
      developer.log('Reading failed: ${error.code}', name: 'HealthReaderProvider', error: error);
      if (_ocr != null) {
        // Cualquier fallo de la IA (se fue la red, clave rechazada, país sin
        // servicio, saturada, sin respuesta...): lectura básica en el teléfono,
        // con su aviso, en lugar de un error. Solo si no hay red se marca el
        // botón de voz como sin conexión.
        final noNetwork = error.category == ErrorCategory.network;
        if (noNetwork) _connectivity?.reportOffline();
        await _readOffline(
          photo,
          token,
          noNetwork ? OfflineReason.noInternet : OfflineReason.aiUnavailable,
          errorCode: error.code,
        );
        return;
      }
      UsageAnalytics.instance.healthRead(subject: subject.name, result: 'failed', detail: error.code);
      _status = HealthReaderStatus.failed;
      if (_isSpeaking) await stopSpeaking();
      _lastErrorSource = HealthErrorSource.reading;
      _pendingError = error;
      _notify();
    }
  }

  /// Sin internet: texto reconocido en el teléfono, con el aviso antes
  Future<void> _readOffline(Uint8List photo, int token, OfflineReason reason, {String? errorCode}) async {
    _offlineReason = reason;
    _status = HealthReaderStatus.readingOffline;
    _notify();
    if (_isSpeaking) await stopSpeaking();

    OfflineReading offline;
    try {
      offline = OfflineReading.fromPage(await _ocr!.readJpeg(photo), reason: reason);
    } catch (e) {
      developer.log('On-device text recognition failed', name: 'HealthReaderProvider', error: e);
      offline = OfflineReading(const [], reason: reason);
    }
    if (_disposed || token != _photoToken) return;

    _offlineReading = offline;
    _status = offline.hasText ? HealthReaderStatus.offlineDone : HealthReaderStatus.offlineNoText;
    developer.log('Offline reading: ${offline.lines.length} lines', name: 'HealthReaderProvider');
    UsageAnalytics.instance.healthRead(
      subject: subject.name,
      result: !offline.hasText
          ? 'no_text'
          : (reason == OfflineReason.noInternet ? 'basic_no_internet' : 'basic_ai_failed'),
      detail: errorCode,
    );
    _notify();
    await _speak(offline.spokenText);
  }

  /// ¿Hay que preguntar antes de guardar? (solo la primera vez)
  Future<bool> needsSaveConsent() async => !(await _consent?.isGranted() ?? true);

  /// Guarda la foto en su álbum de la galería. [consentGiven]: el usuario acaba
  /// de aceptar el aviso de la primera vez.
  Future<void> savePhoto({bool consentGiven = false}) async {
    final store = _store;
    final photo = _photo;
    if (!canSave || store == null || photo == null) return;
    if (consentGiven) await _consent?.grant();
    final album = this.album;
    _saving = true;
    _notify();
    final ok = await store.save(photo, album, _now());
    if (_disposed) return;
    _saving = false;
    _saved = ok;
    UsageAnalytics.instance.healthAction(subject: subject.name, action: 'save', ok: ok);
    _notify();
    await _speak(ok
        ? 'Foto guardada en el álbum ${album.albumName}. Para verla, ve a Mis fotos de salud.'
        : 'No pude guardar la foto. Pide ayuda a un familiar.');
  }

  /// "Leer con internet": la misma foto, con la IA
  Future<void> readWithInternet() {
    UsageAnalytics.instance.healthAction(subject: subject.name, action: 'read_online', ok: true);
    return retryReading();
  }

  void _onConnectivityChanged() {
    final offlineShown =
        _status == HealthReaderStatus.offlineDone || _status == HealthReaderStatus.offlineNoText;
    if (isOnline && offlineShown && !_announcedOnline && offlineBecauseNoInternet) {
      _announcedOnline = true;
      unawaited(_speak('Ya hay internet. Toca Leer con internet para una lectura más fiable.'));
    }
    _notify();
  }

  /// Vuelve a pedir la lectura de la misma foto (acción del usuario)
  Future<void> retryReading() async {
    final photo = _photo;
    if (photo != null) await readPhoto(photo);
  }

  /// Repite en voz alta la lectura (sin internet, con el aviso otra vez)
  Future<void> repeat() async {
    final offline = _offlineReading;
    if (offline != null) {
      await _speak(offline.spokenText);
      return;
    }
    final reading = _reading;
    if (reading != null) await _speak(reading.spokenText);
  }

  Future<void> stopSpeaking() async {
    _isSpeaking = false;
    _notify();
    try {
      await _tts.stop();
    } catch (e) {
      developer.log('Failed to stop TTS', name: 'HealthReaderProvider', error: e);
    }
  }

  // ========================================
  // Preguntas por voz
  // ========================================

  Future<void> startQuestion() async {
    final recorder = _recorder;
    if (!canAsk || recorder == null) return;
    _questionState = HealthQuestionState.listening;
    _lastFailedQuestion = null;
    _notify();
    if (_isSpeaking) await stopSpeaking();

    final result = await recorder.start();
    if (_disposed) return;
    switch (result) {
      case RecorderStartResult.listening:
        return;
      case RecorderStartResult.noInternet:
        _publishQuestionError(_noInternetError());
      case RecorderStartResult.micDenied:
        _publishQuestionError(AppError(
          category: ErrorCategory.platformChannel,
          code: ErrorCodes.micPermissionDenied,
          technicalMessage: 'Microphone permission denied',
          userMessage: '',
          canRetry: false,
        ));
      case RecorderStartResult.cancelled:
        await _speak('Listo. Mantén pulsado el botón Preguntar mientras hablas.');
    }
  }

  /// El usuario soltó "Preguntar"
  Future<void> finishQuestion() async {
    final recorder = _recorder;
    if (_questionState != HealthQuestionState.listening || recorder == null) return;
    final token = _photoToken;
    _questionState = HealthQuestionState.transcribing;
    _notify();

    final question = await recorder.finish();
    if (_disposed || token != _photoToken) return;
    if (question == null) {
      _questionState = HealthQuestionState.idle;
      _notify();
      return;
    }
    if (question.isEmpty) {
      _questionState = HealthQuestionState.idle;
      _notify();
      await _speak('No te escuché. Mantén pulsado el botón Preguntar mientras hablas.');
      return;
    }
    await _ask(question, token);
  }

  Future<void> cancelQuestion() async {
    if (_questionState == HealthQuestionState.idle) return;
    _questionState = HealthQuestionState.idle;
    _pendingQuestion = null;
    _notify();
    await _recorder?.cancel();
  }

  /// Vuelve a enviar la última pregunta que falló
  Future<void> retryLastQuestion() async {
    final question = _lastFailedQuestion;
    if (question == null || !canAsk) return;
    await _ask(question, _photoToken);
  }

  Future<void> _ask(String question, int token) async {
    final photo = _photo;
    final reading = _reading;
    if (photo == null || reading == null) return;

    _questionState = HealthQuestionState.answering;
    _pendingQuestion = question;
    _lastFailedQuestion = null;
    _notify();
    unawaited(_speak('Buscando la respuesta.'));

    try {
      final answer = await _reader.ask(
        photo,
        subject: subject,
        reading: reading,
        history: List.of(_turns),
        question: question,
      );
      if (_disposed || token != _photoToken) return;
      UsageAnalytics.instance.healthAction(subject: subject.name, action: 'question', ok: true);
      _turns.add(ImageChatTurn(question: question, answer: answer));
      _questionState = HealthQuestionState.idle;
      _pendingQuestion = null;
      _notify();
      await _speak(answer);
    } catch (e, stackTrace) {
      if (_disposed || token != _photoToken) return;
      final error = _toAppError(e, stackTrace);
      developer.log('Question failed: ${error.code}', name: 'HealthReaderProvider', error: error);
      UsageAnalytics.instance.healthAction(subject: subject.name, action: 'question', ok: false);
      if (_isSpeaking) await stopSpeaking();
      _lastFailedQuestion = question;
      _publishQuestionError(error);
    }
  }

  void _publishQuestionError(AppError error) {
    _questionState = HealthQuestionState.idle;
    _pendingQuestion = null;
    _lastErrorSource = HealthErrorSource.question;
    _pendingError = error;
    _notify();
  }

  AppError _noInternetError() => AppError(
        category: ErrorCategory.network,
        code: ErrorCodes.netNoInternet,
        technicalMessage: 'No internet to ask about the health photo',
        userMessage: '',
        canRetry: false,
      );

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
      developer.log('TTS failed', name: 'HealthReaderProvider', error: e);
      _isSpeaking = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity?.removeListener(_onConnectivityChanged);
    if (_isSpeaking) unawaited(_tts.stop());
    _recorder?.dispose();
    _reader.dispose();
    unawaited(_ocr?.close());
    super.dispose();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }
}
