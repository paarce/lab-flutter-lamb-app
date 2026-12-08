import 'package:lamb/services/llm/llm_client.dart';
import 'package:lamb/services/llm/llm_request.dart';
import 'package:lamb/services/llm/llm_response.dart';

/// [LLMClient] que registra las peticiones y responde lo que diga el test
class FakeLLMClient implements LLMClient {
  FakeLLMClient({this.reply = '', this.error});

  /// Texto de la respuesta
  String reply;

  /// Si no es null, `complete` falla con este error
  Object? error;

  final List<LLMRequest> requests = [];
  bool disposed = false;

  @override
  String get providerName => 'fake';

  @override
  Future<LLMResponse> complete(LLMRequest request) async {
    requests.add(request);
    if (error != null) throw error!;
    return LLMResponse(text: reply, stopReason: 'end_turn');
  }

  @override
  void dispose() => disposed = true;
}
