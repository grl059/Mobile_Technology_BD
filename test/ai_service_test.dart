import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mood_tracker/models/models.dart';
import 'package:mood_tracker/state/ai_service.dart';

final _entry = MoodEntry(
  date: DateTime(2026, 11, 3),
  mood: MoodType.sad,
  note: 'Ядарсан өдөр',
  tags: const ['work'],
  updatedAt: DateTime(2026, 11, 3),
);

/// UTF-8 байтаар хариулна (Кирилл текстийг зөв тайлж байгааг шалгана).
http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      status,
      headers: {'content-type': 'application/json'},
    );

ClaudeAiService _service(MockClient client, {String key = 'k-test'}) =>
    ClaudeAiService(client: client, apiKey: key, model: 'claude-test');

Future<AiReply> _feedback(ClaudeAiService s) => s.moodFeedback(
      entry: _entry,
      recent: const [],
      language: 'mn',
      userName: 'Номин',
    );

Future<String?> _errorFor(int status) async {
  final s = _service(MockClient((_) async => _json({}, status)));
  return (await _feedback(s)).error;
}

void main() {
  group('ClaudeAiService', () {
    test('thinking блокийг алгасаж зөвхөн текстийг буцаана (Кирилл)', () async {
      final s = _service(MockClient((_) async => _json({
            'stop_reason': 'end_turn',
            'content': [
              {'type': 'thinking', 'thinking': 'hmm', 'signature': 'sig'},
              {'type': 'text', 'text': 'Сайн байна уу, '},
              {'type': 'text', 'text': 'Номин! Өнөөдөр амар.'},
            ],
          })));
      final r = await _feedback(s);
      expect(r.ok, isTrue);
      expect(r.text, 'Сайн байна уу, Номин! Өнөөдөр амар.');
      expect(r.content.length, 3); // түүхийн хувьд бүгдийг хадгална
      expect(AiMessage.assistant(r.content).text, r.text);
    });

    test('refusal -> ai.err.refusal', () async {
      final s = _service(MockClient((_) async => _json({
            'stop_reason': 'refusal',
            'content': [],
          })));
      expect((await _feedback(s)).error, 'ai.err.refusal');
    });

    test('max_tokens үед байгаа текстийг ашиглана', () async {
      final s = _service(MockClient((_) async => _json({
            'stop_reason': 'max_tokens',
            'content': [
              {'type': 'text', 'text': 'Хагас'},
            ],
          })));
      expect((await _feedback(s)).text, 'Хагас');
    });

    test('HTTP алдаа ба сүлжээний алдаа', () async {
      expect(await _errorFor(503), 'ai.err.busy');
      expect(await _errorFor(500), 'ai.err.busy');
      expect(await _errorFor(400), 'ai.err.request');
      expect(await _errorFor(418), 'ai.err.network');
      final credit = _service(MockClient((_) async => _json({
            'type': 'error',
            'error': {
              'type': 'invalid_request_error',
              'message': 'Your credit balance is too low to access the Anthropic API.',
            },
          }, 400)));
      expect((await _feedback(credit)).error, 'ai.err.billing');
      expect(await _errorFor(529), 'ai.err.busy');
      expect(await _errorFor(429), 'ai.err.busy');
      expect(await _errorFor(401), 'ai.err.noKey');
      final thrown =
          _service(MockClient((_) async => throw http.ClientException('x')));
      expect((await _feedback(thrown)).error, 'ai.err.network');
    });

    test('түлхүүргүй бол боломжгүй, хүсэлт явуулахгүй', () async {
      var called = false;
      final s = _service(
        MockClient((_) async {
          called = true;
          return _json({});
        }),
        key: '',
      );
      expect(s.isAvailable, isFalse);
      expect((await _feedback(s)).error, 'ai.err.noKey');
      expect(called, isFalse);
    });

    test('хүсэлтийн толгой, бие зөв; хориглосон талбаргүй', () async {
      late http.Request seen;
      final s = _service(MockClient((req) async {
        seen = req;
        return _json({
          'stop_reason': 'end_turn',
          'content': [
            {'type': 'text', 'text': 'ok'},
          ],
        });
      }));
      await s.chat(
        history: [
          AiMessage.user('Сайн уу'),
          AiMessage.assistant(const [
            {'type': 'thinking', 'thinking': 't', 'signature': 's'},
            {'type': 'text', 'text': 'Сайн'},
          ]),
          AiMessage.user('Өнөөдөр хэцүү байлаа'),
        ],
        context: 'recent: sad',
        language: 'mn',
      );
      expect(seen.method, 'POST');
      expect(seen.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(seen.headers['x-api-key'], 'k-test');
      expect(seen.headers['anthropic-version'], '2026-10-21');
      expect(seen.headers['anthropic-beta'], 'server-side-fallback-2026-07-01');
      expect(seen.headers['content-type'], contains('application/json'));

      final body = jsonDecode(utf8.decode(seen.bodyBytes)) as Map<String, dynamic>;
      for (final k in ['temperature', 'top_p', 'thinking', 'budget_tokens']) {
        expect(body.containsKey(k), isFalse, reason: k);
      }
      expect(body['fallbacks'], 'default');
      expect(body['model'], 'claude-test');
      expect(body['max_tokens'], 4000);
      expect(body['output_config'], {'effort': 'low'});
      final msgs = body['messages'] as List;
      expect(msgs.length, 3);
      expect(msgs.last['role'], 'user'); // prefill байхгүй
      // thinking блок хэвээр буцаж явна
      expect((msgs[1]['content'] as List).first['type'], 'thinking');
    });

    test('тэмдэглэл system-д биш, хэрэглэгчийн мессежид орно', () async {
      late Map<String, dynamic> body;
      final s = _service(MockClient((req) async {
        body = jsonDecode(utf8.decode(req.bodyBytes)) as Map<String, dynamic>;
        return _json({
          'stop_reason': 'end_turn',
          'content': [
            {'type': 'text', 'text': 'ok'},
          ],
        });
      }));
      await _feedback(s);
      expect(body['system'], isNot(contains('Ядарсан өдөр')));
      final content = (body['messages'] as List).first['content'] as List;
      expect(content.first['text'], contains('Ядарсан өдөр'));
      expect(content.first['text'], contains('work'));
    });
  });
}
