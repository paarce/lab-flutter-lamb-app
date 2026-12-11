import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/errors/app_error.dart';
import 'package:lamb/errors/error_category.dart';
import 'package:lamb/errors/error_codes.dart';
import 'package:lamb/providers/image_reader_provider.dart';
import 'package:lamb/services/connectivity_service.dart';
import 'package:lamb/services/gallery_service.dart';

import '../helpers/image_reader_fakes.dart';

void main() {
  const dwell = Duration(seconds: 2);
  final bytes = Uint8List.fromList([1, 2, 3]);

  late FakeGalleryService gallery;
  late FakeImageReaderService reader;
  late FakeTTSService tts;

  ImageReaderProvider buildProvider({int pageSize = 50}) => ImageReaderProvider(
        gallery: gallery,
        reader: reader,
        tts: tts,
        dwellDuration: dwell,
        pageSize: pageSize,
      );

  setUp(() {
    gallery = FakeGalleryService(count: 3, bytes: bytes);
    reader = FakeImageReaderService();
    tts = FakeTTSService();
  });

  group('initialize', () {
    test('loads images and becomes ready when permission is granted', () {
      fakeAsync((async) {
        final provider = buildProvider();
        provider.initialize();
        async.flushMicrotasks();

        expect(provider.status, ImageReaderStatus.ready);
        expect(provider.images.length, 3);
        expect(provider.currentIndex, 0);
        expect(provider.hasLimitedAccess, isFalse);
      });
    });

    test('flags limited access (Android 14+ "selected photos")', () {
      fakeAsync((async) {
        gallery.permission = GalleryPermission.limited;
        final provider = buildProvider();
        provider.initialize();
        async.flushMicrotasks();

        expect(provider.status, ImageReaderStatus.ready);
        expect(provider.hasLimitedAccess, isTrue);
      });
    });

    test('publishes a non-retryable error when permission is denied', () {
      fakeAsync((async) {
        gallery.permission = GalleryPermission.denied;
        final provider = buildProvider();
        provider.initialize();
        async.flushMicrotasks();

        expect(provider.status, ImageReaderStatus.permissionDenied);
        final error = provider.takePendingError();
        expect(error!.code, ErrorCodes.galleryPermissionDenied);
        expect(error.canRetry, isFalse);
        expect(provider.takePendingError(), isNull, reason: 'error is consumed');
      });
    });

    test('is empty when the gallery has no photos', () {
      fakeAsync((async) {
        gallery = FakeGalleryService(count: 0, bytes: bytes);
        final provider = buildProvider();
        provider.initialize();
        async.flushMicrotasks();

        expect(provider.status, ImageReaderStatus.empty);
      });
    });
  });

  group('dwell-to-read', () {
    test('does not call the AI before the dwell time', () {
      fakeAsync((async) {
        final provider = buildProvider();
        provider.initialize();
        async.elapse(const Duration(milliseconds: 1900));

        expect(reader.calls, 0);
        expect(provider.currentAnalysis.state, AnalysisState.idle);
      });
    });

    test('reads the photo aloud after the dwell time', () {
      fakeAsync((async) {
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell + const Duration(milliseconds: 1));

        expect(reader.calls, 1);
        expect(provider.currentAnalysis.state, AnalysisState.done);
        expect(provider.currentAnalysis.description!.spokenText, 'Descripción 1');
        expect(tts.spoken, contains('Leyendo la foto, un momento.'));
        expect(tts.spoken.last, 'Descripción 1');
        expect(provider.isSpeaking, isTrue);
      });
    });

    test('swiping before the dwell time cancels the reading', () {
      fakeAsync((async) {
        final provider = buildProvider();
        provider.initialize();
        async.elapse(const Duration(seconds: 1));
        provider.onPageChanged(1);
        async.elapse(const Duration(milliseconds: 1500));

        // 2.5 s en total, pero solo 1.5 s en la foto 1
        expect(reader.calls, 0);

        async.elapse(const Duration(milliseconds: 600));
        expect(reader.calls, 1);
        expect(provider.analysisFor(provider.images[0]).state, AnalysisState.idle);
        expect(provider.analysisFor(provider.images[1]).state, AnalysisState.done);
      });
    });

    test('returning to an already read photo reuses the cached description', () {
      fakeAsync((async) {
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell);
        expect(reader.calls, 1);

        provider.onPageChanged(1);
        async.elapse(dwell);
        expect(reader.calls, 2);

        provider.onPageChanged(0);
        async.elapse(dwell);

        expect(reader.calls, 2, reason: 'no new AI call for a cached photo');
        expect(tts.spoken.last, 'Descripción 1');
      });
    });

    test('changing photo stops the current speech', () {
      fakeAsync((async) {
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell);
        expect(provider.isSpeaking, isTrue);

        provider.onPageChanged(1);
        async.flushMicrotasks();

        expect(tts.stops, greaterThan(0));
        expect(provider.isSpeaking, isFalse);
      });
    });

    test('a late AI response is cached but not spoken if the user moved on', () {
      fakeAsync((async) {
        reader = FakeImageReaderService(manual: true);
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell);
        expect(provider.currentAnalysis.state, AnalysisState.analyzing);

        provider.onPageChanged(1);
        reader.pending.first.complete(FakeImageReaderService.describe(1));
        async.flushMicrotasks();

        expect(tts.spoken, isNot(contains('Descripción 1')));
        expect(
          provider.analysisFor(provider.images[0]).state,
          AnalysisState.done,
        );
      });
    });

    test('readCurrentNow skips the dwell wait', () {
      fakeAsync((async) {
        final provider = buildProvider();
        provider.initialize();
        async.flushMicrotasks();

        provider.readCurrentNow();
        async.flushMicrotasks();

        expect(reader.calls, 1);
        async.elapse(dwell);
        expect(reader.calls, 1, reason: 'dwell timer was cancelled');
      });
    });
  });

  group('errors (no automatic retries)', () {
    test('retryable error is published and the photo is not retried alone', () {
      fakeAsync((async) {
        reader.error = AppError(
          category: ErrorCategory.llm,
          code: ErrorCodes.visionRequestFailed,
          userMessage: '',
          canRetry: true,
        );
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell);

        expect(provider.currentAnalysis.state, AnalysisState.failed);
        expect(provider.takePendingError()!.code, ErrorCodes.visionRequestFailed);
        expect(provider.autoReadEnabled, isTrue);

        // Volver a la misma foto no reintenta automáticamente
        provider.onPageChanged(1);
        async.elapse(const Duration(milliseconds: 100));
        provider.onPageChanged(0);
        async.elapse(dwell * 2);
        expect(reader.calls, 1);
      });
    });

    test('retryCurrent asks the AI again', () {
      fakeAsync((async) {
        reader.error = AppError(
          category: ErrorCategory.llm,
          code: ErrorCodes.visionRequestFailed,
          userMessage: '',
          canRetry: true,
        );
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell);
        expect(reader.calls, 1);

        reader.error = null;
        provider.retryCurrent();
        async.flushMicrotasks();

        expect(reader.calls, 2);
        expect(provider.currentAnalysis.state, AnalysisState.done);
      });
    });

    test('configuration error pauses auto-reading for the next photos', () {
      fakeAsync((async) {
        reader.error = AppError(
          category: ErrorCategory.llm,
          code: ErrorCodes.visionApiKeyMissing,
          userMessage: '',
          canRetry: false,
        );
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell);

        expect(provider.takePendingError()!.code, ErrorCodes.visionApiKeyMissing);
        expect(provider.autoReadEnabled, isFalse);

        provider.onPageChanged(1);
        async.elapse(dwell * 2);
        expect(reader.calls, 1, reason: 'no repeated error dialogs per photo');
        expect(provider.takePendingError(), isNull);
      });
    });

    test('photo deleted from the gallery fails gracefully', () {
      fakeAsync((async) {
        gallery = FakeGalleryService(count: 3, bytes: null);
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell);

        expect(reader.calls, 0);
        expect(provider.currentAnalysis.state, AnalysisState.failed);
        expect(provider.takePendingError()!.code, ErrorCodes.galleryLoadFailed);
      });
    });
  });

  group('pagination', () {
    test('loads the next page when approaching the end', () {
      fakeAsync((async) {
        gallery = FakeGalleryService(count: 25, bytes: bytes);
        final provider = buildProvider(pageSize: 10);
        provider.initialize();
        async.flushMicrotasks();
        expect(provider.images.length, 10);

        provider.onPageChanged(6); // 10 - 5 (loadMoreThreshold) = 5
        async.flushMicrotasks();

        expect(gallery.requestedPages, [0, 1]);
        expect(provider.images.length, 20);
      });
    });

    test('stops requesting pages after a short page', () {
      fakeAsync((async) {
        gallery = FakeGalleryService(count: 12, bytes: bytes);
        final provider = buildProvider(pageSize: 10);
        provider.initialize();
        async.flushMicrotasks();

        provider.onPageChanged(6);
        async.flushMicrotasks();
        expect(provider.images.length, 12);

        provider.onPageChanged(11);
        async.flushMicrotasks();
        expect(gallery.requestedPages, [0, 1]);
      });
    });
  });

  group('voice questions (phase 2)', () {
    const grace = Duration(seconds: 3);
    late FakeSpeechService speech;
    late bool micGranted;

    ImageReaderProvider buildAskProvider({
      Future<bool> Function()? requestMicPermission,
      ConnectivityService? connectivity,
    }) =>
        ImageReaderProvider(
          gallery: gallery,
          reader: reader,
          tts: tts,
          speech: speech,
          connectivity: connectivity,
          requestMicPermission:
              requestMicPermission ?? () async => micGranted,
          dwellDuration: dwell,
          transcriptGrace: grace,
        );

    setUp(() {
      speech = FakeSpeechService();
      micGranted = true;
    });

    /// Provider con la primera foto ya leída
    ImageReaderProvider readyProvider(FakeAsync async) {
      final provider = buildAskProvider();
      provider.initialize();
      async.elapse(dwell);
      expect(provider.currentAnalysis.state, AnalysisState.done);
      return provider;
    }

    void ask(FakeAsync async, ImageReaderProvider provider, String question) {
      provider.startQuestion();
      async.flushMicrotasks();
      speech.say(question);
      async.flushMicrotasks();
      provider.finishQuestion();
      async.elapse(grace);
    }

    test('can only ask once the photo has been read', () {
      fakeAsync((async) {
        final provider = buildAskProvider();
        provider.initialize();
        async.flushMicrotasks();
        expect(provider.questionsAvailable, isTrue);
        expect(provider.canAsk, isFalse);

        async.elapse(dwell);
        expect(provider.canAsk, isTrue);
      });
    });

    test('not available without a speech service', () {
      fakeAsync((async) {
        final provider = buildProvider();
        provider.initialize();
        async.elapse(dwell);
        expect(provider.questionsAvailable, isFalse);
        expect(provider.canAsk, isFalse);
      });
    });

    test('records, transcribes, asks the AI and reads the answer', () {
      fakeAsync((async) {
        final provider = readyProvider(async);

        provider.startQuestion();
        async.flushMicrotasks();
        expect(provider.questionState, QuestionState.listening);
        expect(speech.starts, 1);
        expect(tts.stops, greaterThan(0), reason: 'reading stops before recording');

        speech.say('cuánto sale');
        speech.say('cuánto sale el colesterol');
        async.flushMicrotasks();
        expect(provider.liveTranscript, 'cuánto sale el colesterol');

        provider.finishQuestion();
        async.flushMicrotasks();
        expect(provider.questionState, QuestionState.transcribing);
        expect(speech.stops, 1);
        expect(reader.questions, isEmpty, reason: 'waits for final transcript');

        async.elapse(grace);

        expect(reader.questions, ['cuánto sale el colesterol']);
        expect(provider.questionState, QuestionState.idle);
        expect(provider.currentConversation.single.answer,
            'Respuesta a: cuánto sale el colesterol');
        expect(tts.spoken, contains('Buscando la respuesta.'));
        expect(tts.spoken.last, 'Respuesta a: cuánto sale el colesterol');
      });
    });

    test('sends the same image bytes as the reading (prompt cache)', () {
      fakeAsync((async) {
        final provider = readyProvider(async);
        ask(async, provider, '¿qué fecha es?');

        expect(reader.sentBytes, hasLength(2));
        expect(identical(reader.sentBytes[0], reader.sentBytes[1]), isTrue);
      });
    });

    test('follow-up questions include the previous turns', () {
      fakeAsync((async) {
        final provider = readyProvider(async);
        ask(async, provider, 'primera');
        ask(async, provider, 'segunda');

        expect(reader.histories[0], isEmpty);
        expect(reader.histories[1].single.question, 'primera');
        expect(provider.currentConversation, hasLength(2));
      });
    });

    test('empty transcript does not call the AI and explains what to do', () {
      fakeAsync((async) {
        final provider = readyProvider(async);
        provider.startQuestion();
        async.flushMicrotasks();
        provider.finishQuestion();
        async.elapse(grace);

        expect(reader.questions, isEmpty);
        expect(provider.questionState, QuestionState.idle);
        expect(tts.spoken.last, contains('No te escuché'));
      });
    });

    test('microphone permission denied shows a non-retryable error', () {
      fakeAsync((async) {
        micGranted = false;
        final provider = readyProvider(async);
        provider.startQuestion();
        async.flushMicrotasks();

        expect(speech.starts, 0);
        expect(provider.questionState, QuestionState.idle);
        expect(provider.lastErrorSource, ImageReaderErrorSource.question);
        final error = provider.takePendingError()!;
        expect(error.code, ErrorCodes.micPermissionDenied);
        expect(error.canRetry, isFalse);
      });
    });

    test('releasing the button during the permission dialog cancels', () {
      fakeAsync((async) {
        final permission = Completer<bool>();
        final provider =
            buildAskProvider(requestMicPermission: () => permission.future);
        provider.initialize();
        async.elapse(dwell);

        provider.startQuestion();
        async.flushMicrotasks();
        provider.finishQuestion();
        async.flushMicrotasks();
        expect(provider.questionState, QuestionState.idle);

        permission.complete(true);
        async.flushMicrotasks();

        expect(speech.starts, 0, reason: 'does not start recording afterwards');
        expect(tts.spoken.last, contains('Mantén pulsado'));
      });
    });

    test('changing photo while recording stops the microphone', () {
      fakeAsync((async) {
        final provider = readyProvider(async);
        provider.startQuestion();
        async.flushMicrotasks();
        speech.say('hola');

        provider.onPageChanged(1);
        async.elapse(grace);

        expect(provider.questionState, QuestionState.idle);
        expect(speech.stops, 1);
        expect(reader.questions, isEmpty);
      });
    });

    test('a late answer is stored but not spoken if the user moved on', () {
      fakeAsync((async) {
        reader = FakeImageReaderService(manual: true);
        final provider = buildAskProvider();
        provider.initialize();
        async.elapse(dwell);
        reader.pending.single.complete(FakeImageReaderService.describe(1));
        async.flushMicrotasks();

        provider.startQuestion();
        async.flushMicrotasks();
        speech.say('pregunta');
        provider.finishQuestion();
        async.elapse(grace);
        expect(provider.questionState, QuestionState.answering);

        provider.onPageChanged(1);
        reader.pendingAnswers.single.complete('Respuesta tardía');
        async.flushMicrotasks();

        expect(tts.spoken, isNot(contains('Respuesta tardía')));
        expect(
          provider.conversationFor(provider.images[0]).single.answer,
          'Respuesta tardía',
        );
        expect(provider.questionState, QuestionState.idle);
      });
    });

    test('a failed question is published and can be retried', () {
      fakeAsync((async) {
        final provider = readyProvider(async);
        reader.error = AppError(
          category: ErrorCategory.llm,
          code: ErrorCodes.visionRequestFailed,
          userMessage: 'No pude responder tu pregunta.',
          canRetry: true,
        );
        ask(async, provider, '¿qué dice?');

        expect(provider.questionState, QuestionState.idle);
        expect(provider.lastErrorSource, ImageReaderErrorSource.question);
        expect(provider.takePendingError()!.code, ErrorCodes.visionRequestFailed);
        expect(provider.currentConversation, isEmpty);

        reader.error = null;
        provider.retryLastQuestion();
        async.flushMicrotasks();

        expect(reader.questions, ['¿qué dice?', '¿qué dice?']);
        expect(provider.currentConversation.single.question, '¿qué dice?');
      });
    });

    test('dispose stops an active recording', () {
      fakeAsync((async) {
        final provider = readyProvider(async);
        provider.startQuestion();
        async.flushMicrotasks();

        provider.dispose();
        async.flushMicrotasks();

        expect(speech.stops, 1);
      });
    });

    group('without internet', () {
      test('asking while offline warns right away and never opens the microphone', () {
        fakeAsync((async) {
          final connectivity = ConnectivityService(probe: () async => false)..reportOffline();
          final provider = buildAskProvider(connectivity: connectivity);
          provider.initialize();
          async.elapse(dwell);

          provider.startQuestion();
          async.flushMicrotasks();

          expect(speech.starts, 0);
          expect(provider.questionState, QuestionState.idle);
          final error = provider.takePendingError();
          expect(error?.code, ErrorCodes.netNoInternet);
          expect(error?.category, ErrorCategory.network);
          expect(provider.lastErrorSource, ImageReaderErrorSource.question);
        });
      });

      test('if the voice service cannot connect, the question stops with the no-internet warning', () {
        fakeAsync((async) {
          final connectivity = ConnectivityService(probe: () async => true);
          final provider = buildAskProvider(connectivity: connectivity);
          provider.initialize();
          async.elapse(dwell);

          provider.startQuestion();
          async.flushMicrotasks();
          expect(provider.questionState, QuestionState.listening);

          speech.failToConnect();
          async.flushMicrotasks();

          expect(provider.questionState, QuestionState.idle);
          expect(connectivity.isOnline, isFalse, reason: 'el botón de voz se pone naranja');
          expect(provider.takePendingError()?.code, ErrorCodes.netNoInternet);

          // Soltar el botón después no hace nada raro
          provider.finishQuestion();
          async.flushMicrotasks();
          expect(reader.questions, isEmpty);
        });
      });
    });
  });

  test('dispose releases the reader service and stops speech', () {
    fakeAsync((async) {
      final provider = buildProvider();
      provider.initialize();
      async.elapse(dwell);
      expect(provider.isSpeaking, isTrue);

      provider.dispose();
      async.flushMicrotasks();

      expect(reader.disposed, isTrue);
      expect(tts.stops, greaterThan(0));
    });
  });
}
