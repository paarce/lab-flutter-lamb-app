/// Códigos de error normalizados por categoría
///
/// Permite consistencia en debugging y traducción de errores
abstract class ErrorCodes {
  // PLATFORM CHANNEL
  static const String pcPermissionDenied = 'PERMISSION_DENIED';
  static const String pcAccessibilityServiceInactive =
      'ACCESSIBILITY_SERVICE_INACTIVE';
  static const String pcNativeException = 'NATIVE_EXCEPTION';
  static const String pcMethodNotImplemented = 'METHOD_NOT_IMPLEMENTED';

  // FIREBASE
  static const String fbNetworkError = 'NETWORK_ERROR';
  static const String fbAuthExpired = 'AUTH_EXPIRED';
  static const String fbFirestoreFailed = 'FIRESTORE_FAILED';
  static const String fbNotConnected = 'NOT_CONNECTED';

  // ELEVENLABS
  static const String elApiKeyInvalid = 'API_KEY_INVALID';
  static const String elRateLimitExceeded = 'RATE_LIMIT_EXCEEDED';
  static const String elInvalidAudio = 'INVALID_AUDIO';
  static const String elVoiceNotFound = 'VOICE_NOT_FOUND';
  static const String elNetworkFailed = 'NETWORK_FAILED';

  // WEBRTC
  static const String wrtcConnectionFailed = 'CONNECTION_FAILED';
  static const String wrtcPeerNotFound = 'PEER_NOT_FOUND';
  static const String wrtcIceTimeout = 'ICE_TIMEOUT';
  static const String wrtcMediaPermissionDenied = 'MEDIA_PERMISSION_DENIED';
  static const String wrtcSessionExpired = 'SESSION_EXPIRED';

  // NETWORK
  static const String netNoInternet = 'NO_INTERNET';
  static const String netTimeout = 'TIMEOUT';
  static const String netConnectionUnstable = 'CONNECTION_UNSTABLE';

  // CAPA DE IA (Feature 4.4, 6.4 - ver ADR-001)
  static const String llmApiKeyMissing = 'LLM_API_KEY_MISSING';
  static const String llmRequestFailed = 'LLM_REQUEST_FAILED';
  static const String llmApiKeyInvalid = 'LLM_API_KEY_INVALID';
  static const String llmRateLimitExceeded = 'LLM_RATE_LIMIT_EXCEEDED';
  static const String llmTimeout = 'LLM_TIMEOUT';
  static const String llmParseError = 'LLM_PARSE_ERROR';

  // VISIÓN / LECTOR DE IMÁGENES (Feature 6.4)
  static const String visionApiKeyMissing = 'VISION_API_KEY_MISSING';
  static const String visionRequestFailed = 'VISION_REQUEST_FAILED';
  static const String visionEmptyResponse = 'VISION_EMPTY_RESPONSE';

  // GALERÍA (Feature 6.4)
  static const String galleryPermissionDenied = 'GALLERY_PERMISSION_DENIED';
  static const String galleryLoadFailed = 'GALLERY_LOAD_FAILED';

  // MICRÓFONO (preguntas por voz, Feature 6.4 Fase 2)
  static const String micPermissionDenied = 'MIC_PERMISSION_DENIED';

  // UNKNOWN
  static const String unknownError = 'UNKNOWN_ERROR';
}
