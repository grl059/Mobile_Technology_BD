import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mood_tracker/models/models.dart';
import 'package:mood_tracker/state/ai_service.dart';
import 'package:mood_tracker/state/gemini_ai_service.dart';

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

Map<String, dynamic> _ok(List<Map<String, dynamic>> parts, [String finish = 'STOP']) => {
      'candidates': [
        {
          'content': {'role': 'model', 'parts': parts},
          'finishReason': finish,
        },
      ],
    };

GeminiAiService _service(MockClient client, {String key = 'k-test'}) =>
    GeminiAiService(client: client, apiKey: key, model: 'gemini-test');

Future<AiReply> _feedback(GeminiAiService s) => s.moodFeedback(
      entry: _entry,
      recent: const [],
      language: 'mn',
      userName: 'Номин',
    );

Future<String?> _errorFor(int status, [Object body = const {}]) async {
  final s = _service(MockClient((_) async => _json(body, status)));
  return (await _feedback(s)).error;
}

void main() {
  group('GeminiAiService', () {
    test('thought хэсгийг алгасаж зөвхөн текстийг буцаана (Кирилл)', () async {
      final s = _service(MockClient((_) async => _json(_ok([
            {'text': 'бодож байна', 'thought': true},
            {'text': 'Сайн байна уу, '},
            {'text': 'Номин! Өнөөдөр амар.', 'thoughtSignature': 'sig'},
          ]))));
      final r = await _feedback(s);
      expect(r.ok, isTrue);
      expect(r.text, 'Сайн байна уу, Номин! Өнөөдөр амар.');
      expect(AiMessage.assistant(r.content).text, r.text);
    });

    test('хүсэлтийн толгой, бие зөв; түлхүүр URL-д байхгүй', () async {
      late http.Request seen;
      final s = _service(MockClient((req) async {
        seen = req;
        return _json(_ok([
          {'text': 'ok'},
        ]));
      }));
      await s.chat(
        history: [
          AiMessage.user('Сайн уу'),
          AiMessage.assistant(const [
            {'type': 'text', 'text': 'Сайн'},
          ]),
          AiMessage.user('Өнөөдөр хэцүү байлаа'),
        ],
        context: 'recent: sad',
        language: 'mn',
      );
      expect(seen.method, 'POST');
      expect(
        seen.url.toString(),
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-test:generateContent',
      );
      expect(seen.url.query, isEmpty);
      expect(seen.headers['x-goog-api-key'], 'k-test');
      expect(seen.headers['content-type'], contains('application/json'));

      final body = jsonDecode(utf8.decode(seen.bodyBytes)) as Map<String, dynamic>;
      final sys = body['systemInstruction']['parts'][0]['text'] as String;
      expect(sys, contains('Mindful'));
      expect(sys, contains('recent: sad'));
      final contents = body['contents'] as List;
      expect(contents.map((c) => c['role']), ['user', 'model', 'user']);
      expect(contents[2]['parts'][0]['text'], 'Өнөөдөр хэцүү байлаа');
      expect(body['generationConfig']['maxOutputTokens'], 4000);
    });

    test('Claude-тэй ижил prompt ашиглана', () async {
      late Map<String, dynamic> body;
      final s = _service(MockClient((req) async {
        body = jsonDecode(utf8.decode(req.bodyBytes)) as Map<String, dynamic>;
        return _json(_ok([
          {'text': 'ok'},
        ]));
      }));
      await _feedback(s);
      expect(body['systemInstruction']['parts'][0]['text'],
          AiPrompts.feedbackSystem('mn'));
      final user = body['contents'][0]['parts'][0]['text'] as String;
      expect(user, contains('Ядарсан өдөр'));
      expect(body['systemInstruction']['parts'][0]['text'],
          isNot(contains('Ядарсан өдөр')));
    });

    test('туслахын parts дараагийн хүсэлтэд хэвээр буцна', () async {
      final bodies = <Map<String, dynamic>>[];
      final parts = [
        {'text': 'Сайн байна уу', 'thoughtSignature': 'abc=='},
      ];
      final s = _service(MockClient((req) async {
        bodies.add(jsonDecode(utf8.decode(req.bodyBytes)) as Map<String, dynamic>);
        return _json(_ok(parts));
      }));
      final first = await s.chat(
        history: [AiMessage.user('Сайн уу')],
        context: '',
        language: 'mn',
      );
      await s.chat(
        history: [
          AiMessage.user('Сайн уу'),
          AiMessage.assistant(first.content),
          AiMessage.user('Баярлалаа'),
        ],
        context: '',
        language: 'mn',
      );
      expect(bodies[1]['contents'][1]['role'], 'model');
      expect(bodies[1]['contents'][1]['parts'], parts);
    });

    test('Claude түүхэнд gemini_parts түлхүүрийг илгээхгүй', () {
      final m = AiMessage.assistant([
        {
          'type': 'text',
          'text': 'x',
          AiMessage.geminiPartsKey: [
            {'text': 'x'},
          ],
        },
      ]);
      expect(m.toJson(stripExtras: true)['content'], [
        {'type': 'text', 'text': 'x'},
      ]);
    });

    test('SAFETY ба promptFeedback.blockReason -> ai.err.refusal', () async {
      final safety = _service(MockClient((_) async => _json(_ok([], 'SAFETY'))));
      expect((await _feedback(safety)).error, 'ai.err.refusal');
      final blocked = _service(MockClient((_) async => _json({
            'promptFeedback': {'blockReason': 'PROHIBITED_CONTENT'},
          })));
      expect((await _feedback(blocked)).error, 'ai.err.refusal');
      final empty = _service(MockClient((_) async => _json({})));
      expect((await _feedback(empty)).error, 'ai.err.network');
    });

    test('MAX_TOKENS үед байгаа текстийг ашиглана', () async {
      final s = _service(MockClient((_) async => _json(_ok([
            {'text': 'Хагас'},
          ], 'MAX_TOKENS'))));
      expect((await _feedback(s)).text, 'Хагас');
    });

    test('HTTP алдаа ба сүлжээний алдаа', () async {
      expect(await _errorFor(429, {
        'error': {'code': 429, 'status': 'RESOURCE_EXHAUSTED', 'message': 'quota'},
      }), 'ai.err.quota');
      expect(await _errorFor(429), 'ai.err.quota');
      expect(await _errorFor(400, {
        'error': {
          'code': 400,
          'status': 'INVALID_ARGUMENT',
          'message': 'API key not valid. Please pass a valid API key.',
          'details': [
            {'reason': 'API_KEY_INVALID'},
          ],
        },
      }), 'ai.err.noKey');
      expect(await _errorFor(400), 'ai.err.request');
      expect(await _errorFor(401), 'ai.err.noKey');
      expect(await _errorFor(403), 'ai.err.noKey');
      expect(await _errorFor(503), 'ai.err.busy');
      expect(await _errorFor(500), 'ai.err.busy');
      expect(await _errorFor(418), 'ai.err.network');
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
  });

  group('GeminiAiService fallback', () {
    final busy = {
      'error': {'code': 503, 'status': 'UNAVAILABLE', 'message': 'high demand'},
    };
    String modelOf(http.Request r) =>
        r.url.pathSegments.last.split(':').first;

    GeminiAiService svc(MockClient c, {DateTime Function()? now, Duration? t}) =>
        GeminiAiService(
          client: c,
          apiKey: 'k',
          models: const ['m1', 'm2', 'm3'],
          now: now,
          attemptTimeout: t,
        );

    test('503 -> дараагийн загвар, URL солигдоно', () async {
      final seen = <String>[];
      final s = svc(MockClient((req) async {
        seen.add(modelOf(req));
        return modelOf(req) == 'm1'
            ? _json(busy, 503)
            : _json(_ok([
                {'text': 'ok'},
              ]));
      }));
      final r = await _feedback(s);
      expect(r.ok, isTrue);
      expect(seen, ['m1', 'm2']);
      expect(r.content.first[AiMessage.geminiModelKey], 'm2');
    });

    test('429 -> загвар солино; 400/401/403 -> солихгүй', () async {
      for (final code in [400, 401, 403]) {
        final seen = <String>[];
        final s = svc(MockClient((req) async {
          seen.add(modelOf(req));
          return _json({}, code);
        }));
        await _feedback(s);
        expect(seen, ['m1'], reason: '$code');
      }
      final seen = <String>[];
      final s = svc(MockClient((req) async {
        seen.add(modelOf(req));
        return modelOf(req) == 'm1'
            ? _json({
                'error': {'status': 'RESOURCE_EXHAUSTED'},
              }, 429)
            : _json(_ok([
                {'text': 'ok'},
              ]));
      }));
      expect((await _feedback(s)).ok, isTrue);
      expect(seen, ['m1', 'm2']);
    });

    test('safety refusal -> солихгүй', () async {
      final seen = <String>[];
      final s = svc(MockClient((req) async {
        seen.add(modelOf(req));
        return _json(_ok([], 'SAFETY'));
      }));
      expect((await _feedback(s)).error, 'ai.err.refusal');
      expect(seen, ['m1']);
    });

    test('бүгд унавал сүүлийн алдаа (busy / quota)', () async {
      final seen = <String>[];
      final s = svc(MockClient((req) async {
        seen.add(modelOf(req));
        return _json(busy, 503);
      }));
      expect((await _feedback(s)).error, 'ai.err.busy');
      expect(seen, ['m1', 'm2', 'm3']);
      final q = svc(MockClient((_) async => _json({}, 429)));
      expect((await _feedback(q)).error, 'ai.err.quota');
    });

    test('timeout -> дараагийн загвар', () async {
      final seen = <String>[];
      final s = svc(
        MockClient((req) async {
          seen.add(modelOf(req));
          if (modelOf(req) == 'm1') {
            await Future<void>.delayed(const Duration(milliseconds: 300));
          }
          return _json(_ok([
            {'text': 'ok'},
          ]));
        }),
        t: const Duration(milliseconds: 50),
      );
      expect((await _feedback(s)).ok, isTrue);
      expect(seen, ['m1', 'm2']);
    });

    test('амжилттай загвар наалдаж, 10 минутын дараа үндсэн рүү буцна', () async {
      var clock = DateTime(2026, 1, 1);
      final seen = <String>[];
      final s = svc(
        MockClient((req) async {
          seen.add(modelOf(req));
          return modelOf(req) == 'm1'
              ? _json(busy, 503)
              : _json(_ok([
                  {'text': 'ok'},
                ]));
        }),
        now: () => clock,
      );
      await _feedback(s);
      await _feedback(s);
      expect(seen, ['m1', 'm2', 'm2']);
      clock = clock.add(const Duration(minutes: 11));
      await _feedback(s);
      expect(seen, ['m1', 'm2', 'm2', 'm1', 'm2']);
    });

    test('өөр загварт signature/thought хасна, ижил загварт хэвээр', () async {
      final bodies = <String, Map<String, dynamic>>{};
      final s = svc(MockClient((req) async {
        bodies[modelOf(req)] = jsonDecode(utf8.decode(req.bodyBytes));
        return _json(_ok([
          {'text': 'ok'},
        ]));
      }));
      final assistant = AiMessage.assistant([
        {
          'type': 'text',
          'text': 'Сайн',
          AiMessage.geminiModelKey: 'm1',
          AiMessage.geminiPartsKey: [
            {'text': 'бодол', 'thought': true},
            {'text': 'Сайн', 'thoughtSignature': 'sig'},
          ],
        },
      ]);
      final history = [AiMessage.user('a'), assistant, AiMessage.user('b')];
      await s.chat(history: history, context: '', language: 'mn');
      expect(bodies['m1']!['contents'][1]['parts'], [
        {'text': 'бодол', 'thought': true},
        {'text': 'Сайн', 'thoughtSignature': 'sig'},
      ]);
      // Өөр загвар руу шилжүүлнэ.
      final other = GeminiAiService(
        client: MockClient((req) async {
          bodies[modelOf(req)] = jsonDecode(utf8.decode(req.bodyBytes));
          return _json(_ok([
            {'text': 'ok'},
          ]));
        }),
        apiKey: 'k',
        models: const ['m2'],
      );
      await other.chat(history: history, context: '', language: 'mn');
      expect(bodies['m2']!['contents'][1]['parts'], [
        {'text': 'Сайн'},
      ]);
    });

    test('stripExtras gemini_model түлхүүрийг хасна', () {
      final m = AiMessage.assistant([
        {
          'type': 'text',
          'text': 'x',
          AiMessage.geminiPartsKey: [
            {'text': 'x'},
          ],
          AiMessage.geminiModelKey: 'm1',
        },
      ]);
      expect(m.toJson(stripExtras: true)['content'], [
        {'type': 'text', 'text': 'x'},
      ]);
    });
  });

  group('selectAiService', () {
    test('provider ба түлхүүрээр сонгоно', () {
      expect(selectAiService(provider: 'gemini', geminiKey: ''), isA<GeminiAiService>());
      expect(selectAiService(provider: 'claude', geminiKey: 'k'), isA<ClaudeAiService>());
      expect(selectAiService(provider: 'auto', geminiKey: 'k'), isA<GeminiAiService>());
      expect(selectAiService(provider: 'auto', geminiKey: ''), isA<ClaudeAiService>());
      expect(selectAiService(provider: 'GEMINI', geminiKey: ''), isA<GeminiAiService>());
    });
  });
}
