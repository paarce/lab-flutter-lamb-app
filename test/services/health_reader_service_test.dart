import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/models/health_reading.dart';
import 'package:lamb/models/image_chat_turn.dart';
import 'package:lamb/services/health_reader_service.dart';
import 'package:lamb/services/llm/llm_request.dart';

import '../helpers/fake_llm_client.dart';

void main() {
  final photo = Uint8List.fromList([1, 2, 3]);

  test('read: envía la foto con la instrucción de Salud y punto de caché', () async {
    final client = FakeLLMClient(reply: '{"legible": true, "kind": "medicine", "text": "En la caja pone: X."}');
    final service = HealthReaderService(client: client);

    final reading = await service.read(photo, HealthSubject.medicine);

    expect(reading.legible, isTrue);
    final request = client.requests.single;
    expect(request.system, contains('REGLA DE ORO'));
    expect(request.system, contains('envase de medicina'));
    final first = request.messages.single;
    expect(first.cacheBreakpoint, isTrue);
    expect(first.content.first, isA<LLMImage>());
  });

  test('informes y medicinas usan instrucciones distintas', () async {
    final client = FakeLLMClient(reply: '{"legible": true, "kind": "report", "text": "Informe."}');
    final service = HealthReaderService(client: client);
    await service.read(photo, HealthSubject.document);
    expect(client.requests.single.system, contains('papel de salud'));
    expect(client.requests.single.system, isNot(contains('envase de medicina')));
  });

  test('ask: mismo prefijo que la lectura (caché) y la pregunta al final', () async {
    final client = FakeLLMClient(reply: '{"text": "En la caja pone que caduca en marzo de 2027."}');
    final service = HealthReaderService(client: client);
    const reading = HealthReading(legible: true, kind: HealthDocKind.medicine, text: 'En la caja pone: X.');

    final answer = await service.ask(
      photo,
      subject: HealthSubject.medicine,
      reading: reading,
      history: const [ImageChatTurn(question: '¿qué es?', answer: 'Es X.')],
      question: '¿cuándo caduca?',
    );

    expect(answer, 'En la caja pone que caduca en marzo de 2027.');
    final messages = client.requests.single.messages;
    expect(messages.first.cacheBreakpoint, isTrue);
    expect(messages, hasLength(5));
    expect((messages.last.content.single as LLMText).text, '¿cuándo caduca?');
  });

  test('los errores de la IA salen con los códigos del lector de fotos', () async {
    final client = FakeLLMClient(
      error: AppError(
        category: ErrorCategory.llm,
        code: ErrorCodes.llmTimeout,
        technicalMessage: 'timeout',
        userMessage: 'x',
        canRetry: true,
      ),
    );
    final service = HealthReaderService(client: client);
    await expectLater(
      service.read(photo, HealthSubject.document),
      throwsA(isA<AppError>().having((e) => e.userMessage, 'mensaje', contains('tardó demasiado'))),
    );
  });

  test('respuesta vacía → VISION_EMPTY_RESPONSE', () async {
    final service = HealthReaderService(client: FakeLLMClient(reply: ''));
    await expectLater(
      service.read(photo, HealthSubject.document),
      throwsA(isA<AppError>().having((e) => e.code, 'code', ErrorCodes.visionEmptyResponse)),
    );
  });
}
