import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/config/image_reader_config.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/models/image_chat_turn.dart';
import 'package:lamb/models/image_description.dart';
import 'package:lamb/services/image_reader_service.dart';
import 'package:lamb/services/llm/llm_errors.dart';
import 'package:lamb/services/llm/llm_request.dart';

import '../helpers/fake_llm_client.dart';

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);
  const description = ImageDescription(
    kind: ImageKind.medicalResults,
    spokenText: 'Son los resultados de un análisis de sangre.',
  );

  late FakeLLMClient client;
  late ImageReaderService service;

  setUp(() {
    client = FakeLLMClient();
    service = ImageReaderService(client: client);
  });

  group('describeImage', () {
    test('sends image + instruction with a cache breakpoint and low effort',
        () async {
      client.reply = '{"kind": "chat", "text": "Es un chat con María."}';

      final result = await service.describeImage(bytes);

      expect(result.kind, ImageKind.chatScreenshot);
      expect(result.spokenText, 'Es un chat con María.');

      final request = client.requests.single;
      expect(request.system, contains('baja visión'));
      expect(request.effort, ImageReaderConfig.effort);
      expect(request.maxTokens, ImageReaderConfig.maxOutputTokens);

      final message = request.messages.single;
      expect(message.role, LLMRole.user);
      expect(message.cacheBreakpoint, isTrue);
      expect((message.content[0] as LLMImage).bytes, bytes);
      expect(message.content[1], isA<LLMText>());
    });

    test('accepts custom prompts (reusable for other image features)',
        () async {
      service = ImageReaderService(
        client: client,
        systemPrompt: 'Lee la pantalla actual.',
        userInstruction: '¿Qué hay en pantalla?',
      );
      client.reply = '{"kind": "other", "text": "Una pantalla."}';

      await service.describeImage(bytes);

      final request = client.requests.single;
      expect(request.system, 'Lee la pantalla actual.');
      expect(
        (request.messages.single.content[1] as LLMText).text,
        '¿Qué hay en pantalla?',
      );
    });

    test('empty model text throws VISION_EMPTY_RESPONSE', () async {
      client.reply = '';
      await expectLater(
        service.describeImage(bytes),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.visionEmptyResponse)),
      );
    });

    test('maps generic LLM errors to photo-reader codes and messages',
        () async {
      client.error = LLMErrors.apiKeyMissing('fake');
      await expectLater(
        service.describeImage(bytes),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.visionApiKeyMissing)
            .having((e) => e.canRetry, 'canRetry', false)),
      );

      client.error = LLMErrors.fromHttpStatus('fake', 500, 'boom');
      await expectLater(
        service.describeImage(bytes),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.visionRequestFailed)),
      );

      client.error = LLMErrors.fromHttpStatus('fake', 429, 'slow');
      await expectLater(
        service.describeImage(bytes),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.llmRateLimitExceeded)
            .having((e) => e.userMessage, 'userMessage',
                contains('lector de fotos'))),
      );
    });

    test('network errors pass through unchanged', () async {
      final networkError = AppError(
        category: ErrorCategory.network,
        code: ErrorCodes.netNoInternet,
        userMessage: '',
        canRetry: true,
      );
      client.error = networkError;

      await expectLater(
        service.describeImage(bytes),
        throwsA(same(networkError)),
      );
    });
  });

  group('askAboutImage', () {
    test('builds the conversation with the same cached prefix', () async {
      client.reply = '{"text": "La glucosa sale 110."}';

      final answer = await service.askAboutImage(
        bytes,
        description: description,
        history: const [
          ImageChatTurn(question: '¿De qué fecha es?', answer: 'Del 3 de mayo.'),
        ],
        question: '¿Cuánto sale la glucosa?',
      );

      expect(answer, 'La glucosa sale 110.');

      final request = client.requests.single;
      final messages = request.messages;
      expect(messages, hasLength(5));

      // 1. Imagen + instrucción, idéntico a describeImage (caché)
      expect(messages[0].role, LLMRole.user);
      expect(messages[0].cacheBreakpoint, isTrue);
      expect((messages[0].content[0] as LLMImage).bytes, bytes);

      // 2. Descripción inicial en el formato JSON del modelo
      expect(messages[1].role, LLMRole.assistant);
      final described =
          jsonDecode((messages[1].content.single as LLMText).text) as Map;
      expect(described['kind'], 'medical_results');
      expect(described['text'], description.spokenText);

      // 3-4. Turno previo
      expect((messages[2].content.single as LLMText).text, '¿De qué fecha es?');
      expect(messages[3].role, LLMRole.assistant);

      // 5. Pregunta nueva al final
      expect(messages[4].role, LLMRole.user);
      expect(
        (messages[4].content.single as LLMText).text,
        '¿Cuánto sale la glucosa?',
      );
      expect(messages.skip(1).any((m) => m.cacheBreakpoint), isFalse);
      expect(request.maxTokens, ImageReaderConfig.maxAnswerTokens);
    });

    test('same system prompt and first message as describeImage', () async {
      client.reply = '{"kind": "photo", "text": "Una foto."}';
      await service.describeImage(bytes);
      client.reply = '{"text": "Sí."}';
      await service.askAboutImage(
        bytes,
        description: description,
        history: const [],
        question: '¿Hay alguien?',
      );

      final describe = client.requests[0];
      final ask = client.requests[1];
      expect(ask.system, describe.system);
      expect(ask.effort, describe.effort);
      expect(
        (ask.messages.first.content[1] as LLMText).text,
        (describe.messages.first.content[1] as LLMText).text,
      );
    });

    test('only sends the most recent turns', () async {
      client.reply = '{"text": "ok"}';
      final history = [
        for (var i = 0; i < ImageReaderConfig.maxHistoryTurns + 3; i++)
          ImageChatTurn(question: 'P$i', answer: 'R$i'),
      ];

      await service.askAboutImage(
        bytes,
        description: description,
        history: history,
        question: 'Última',
      );

      final messages = client.requests.single.messages;
      // imagen + descripción + N turnos (2 mensajes) + pregunta
      expect(messages, hasLength(2 + ImageReaderConfig.maxHistoryTurns * 2 + 1));
      expect((messages[2].content.single as LLMText).text, 'P3');
    });

    test('accepts a plain-text answer', () async {
      client.reply = 'La cita es a las diez.';
      final answer = await service.askAboutImage(
        bytes,
        description: description,
        history: const [],
        question: '¿A qué hora es la cita?',
      );
      expect(answer, 'La cita es a las diez.');
    });

    test('request failures get a question-specific message', () async {
      client.error = LLMErrors.fromHttpStatus('fake', 500, 'boom');
      await expectLater(
        service.askAboutImage(
          bytes,
          description: description,
          history: const [],
          question: '¿Qué dice?',
        ),
        throwsA(isA<AppError>()
            .having((e) => e.code, 'code', ErrorCodes.visionRequestFailed)
            .having((e) => e.userMessage, 'userMessage',
                contains('responder tu pregunta'))),
      );
    });
  });

  test('dispose closes the client', () {
    service.dispose();
    expect(client.disposed, isTrue);
  });
}
