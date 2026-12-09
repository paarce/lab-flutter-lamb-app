import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/command.dart';
import 'package:lamb/services/llm/llm_errors.dart';
import 'package:lamb/services/llm/llm_request.dart';
import 'package:lamb/services/llm_parser_service.dart';

import '../helpers/fake_llm_client.dart';

void main() {
  late FakeLLMClient client;
  late LLMParserService parser;

  setUp(() {
    client = FakeLLMClient();
    parser = LLMParserService(client: client);
  });

  test('parses the command JSON returned by the model', () async {
    client.reply = '{"type": "get_time", "params": {}}';

    final command = await parser.parse('qué hora es por favor');

    expect(command!.type, CommandType.getTime);
    expect(command.originalText, 'qué hora es por favor');
  });

  test('sends a fast, cached request (3 s timeout, low effort)', () async {
    client.reply = '{"type": "get_time"}';

    await parser.parse('dime la hora');

    final request = client.requests.single;
    expect(request.timeout, const Duration(seconds: 3));
    expect(request.effort, LLMEffort.low);
    expect(request.cacheSystem, isTrue);
    expect(request.system, isNotEmpty);
    expect((request.messages.single.content.single as LLMText).text,
        'dime la hora');
  });

  test('caches valid commands (no second call)', () async {
    client.reply = '{"type": "get_battery"}';

    await parser.parse('cuánta batería me queda');
    final second = await parser.parse('cuánta batería me queda');

    expect(second!.type, CommandType.getBatteryLevel);
    expect(client.requests, hasLength(1));
  });

  test('does not cache unknown commands', () async {
    client.reply = '{"type": "something_else"}';

    final command = await parser.parse('haz algo raro');
    await parser.parse('haz algo raro');

    expect(command!.type, CommandType.unknown);
    expect(client.requests, hasLength(2));
  });

  test('returns null (no exception) when the AI fails', () async {
    client.error = LLMErrors.apiKeyMissing('fake');
    expect(await parser.parse('qué hora es'), isNull);

    client.error = LLMErrors.fromHttpStatus('fake', 500, 'boom');
    expect(await parser.parse('qué hora es'), isNull);
  });

  test('returns null when the response has no JSON', () async {
    client.reply = 'No sé.';
    expect(await parser.parse('blablabla'), isNull);
  });

  test('ignores empty transcripts without calling the AI', () async {
    expect(await parser.parse('   '), isNull);
    expect(client.requests, isEmpty);
  });

  test('dispose closes the client', () {
    parser.dispose();
    expect(client.disposed, isTrue);
  });
}
