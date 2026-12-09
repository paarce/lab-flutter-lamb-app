import 'dart:async';
import 'dart:io';

import '../../errors/app_error.dart';
import '../../errors/error_category.dart';
import '../../errors/error_codes.dart';

/// Traducción de errores de transporte (HTTP, timeout, red) a [AppError]
///
/// Códigos genéricos de la capa de IA. Cada feature puede re-mapearlos a
/// mensajes propios (ej. `ImageReaderService` → códigos `VISION_*`).
abstract class LLMErrors {
  static AppError apiKeyMissing(String provider) => AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmApiKeyMissing,
        technicalMessage: 'API key or model not configured for $provider',
        userMessage: '',
        canRetry: false,
      );

  /// Traduce un código HTTP de error a [AppError]
  static AppError fromHttpStatus(String provider, int status, String body) {
    final String code;
    final bool canRetry;
    if (status == 401 || status == 403) {
      code = ErrorCodes.llmApiKeyInvalid;
      canRetry = false;
    } else if (status == 429) {
      code = ErrorCodes.llmRateLimitExceeded;
      canRetry = true;
    } else {
      code = ErrorCodes.llmRequestFailed;
      canRetry = true;
    }
    return AppError(
      category: ErrorCategory.llm,
      code: code,
      technicalMessage: '$provider HTTP $status: ${_truncate(body)}',
      userMessage: '',
      canRetry: canRetry,
    );
  }

  /// Envuelve errores de red/timeout. Los [AppError] pasan tal cual.
  static AppError wrap(String provider, Object error, StackTrace stackTrace) {
    if (error is AppError) return error;
    if (error is TimeoutException) {
      return AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmTimeout,
        technicalMessage: '$provider timeout: $error',
        userMessage: '',
        canRetry: true,
        stackTrace: stackTrace,
      );
    }
    if (error is SocketException) {
      return AppError(
        category: ErrorCategory.network,
        code: ErrorCodes.netNoInternet,
        technicalMessage: '$provider network error: $error',
        userMessage: '',
        canRetry: true,
        stackTrace: stackTrace,
      );
    }
    return AppError(
      category: ErrorCategory.llm,
      code: ErrorCodes.llmRequestFailed,
      technicalMessage: '$provider unexpected error: $error',
      userMessage: '',
      canRetry: true,
      stackTrace: stackTrace,
    );
  }

  static String _truncate(String text) =>
      text.length > 300 ? '${text.substring(0, 300)}...' : text;
}
