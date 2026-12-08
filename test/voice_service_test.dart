import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mood_tracker/state/voice_service.dart';

ElevenLabsVoiceService _service(MockClient client, {String key = 'xi-test'}) =>
    ElevenLabsVoiceService(
      client: client,
      apiKey: key,
      voiceId: 'voice123',
      ttsModel: 'eleven_v4_turbo',
      sttModel: 'scribe_v3',
    );

late File _audio;

void main() {
  setUpAll(() {
    _audio = File('${Directory.systemTemp.path}/mindful_test_voice.m4a')
      ..writeAsBytesSync([0, 1, 2, 3, 4]);
  });
  tearDownAll(() {
    if (_audio.existsSync()) _audio.deleteSync();
  });

  group('ElevenLabsVoiceService.transcribe', () {
    test('Кирилл текстийг уншиж, model_id ба language_code mon илгээнэ', () async {
      late http.BaseRequest seen;
      var body = '';
      final svc = _service(MockClient((req) async {
        seen = req;
        body = utf8.decode(req.bodyBytes, allowMalformed: true);
        return http.Response.bytes(
          utf8.encode(jsonEncode({'text': ' Сайн байна уу, өнөөдөр хэцүү байлаа '})),
          200,
        );
      }));
      final res = await svc.transcribe(_audio.path, language: 'mn');
      expect(res.ok, isTrue);
      expect(res.value, 'Сайн байна уу, өнөөдөр хэцүү байлаа');
      expect(seen.url.toString(), 'https://api.elevenlabs.io/v1/speech-to-text');
      expect(seen.headers['xi-api-key'], 'xi-test');
      expect(body, contains('name="model_id"'));
      expect(body, contains('scribe_v3'));
      expect(body, contains('name="language_code"'));
      expect(body, contains('mon'));
      expect(body, contains('name="file"'));
    });

    test('англи хэлэнд eng', () async {
      var body = '';
      final svc = _service(MockClient((req) async {
        body = utf8.decode(req.bodyBytes, allowMalformed: true);
        return http.Response(jsonEncode({'text': 'hello'}), 200);
      }));
      await svc.transcribe(_audio.path, language: 'en');
      expect(body, contains('eng'));
    });

    test('түлхүүргүй бол хүсэлт явуулахгүй', () async {
      var calls = 0;
      final svc = _service(
        MockClient((_) async {
          calls++;
          return http.Response('{}', 200);
        }),
        key: '',
      );
      expect(svc.isAvailable, isFalse);
      final res = await svc.transcribe(_audio.path, language: 'mn');
      expect(res.error, 'voice.err.noKey');
      expect(calls, 0);
    });

    test('хоосон текст, 401, 500, сүлжээний алдаа', () async {
      Future<String?> errFor(MockClient c) async =>
          (await _service(c).transcribe(_audio.path, language: 'mn')).error;
      expect(
        await errFor(MockClient((_) async => http.Response('{"text":"  "}', 200))),
        'voice.err.empty',
      );
      expect(await errFor(MockClient((_) async => http.Response('', 401))), 'voice.err.noKey');
      expect(await errFor(MockClient((_) async => http.Response('', 500))), 'voice.err.network');
      expect(
        await errFor(MockClient((_) async => throw const SocketException('x'))),
        'voice.err.network',
      );
    });
  });

  group('ElevenLabsVoiceService.synthesize', () {
    test('mp3 байт буцааж, түлхүүр ба JSON илгээнэ', () async {
      late http.Request seen;
      final svc = _service(MockClient((req) async {
        seen = req;
        return http.Response.bytes(
          [9, 8, 7],
          200,
          headers: {'content-type': 'audio/mpeg'},
        );
      }));
      final res = await svc.synthesize('Сайн уу', language: 'mn');
      expect(res.ok, isTrue);
      expect(res.value, Uint8List.fromList([9, 8, 7]));
      expect(
        seen.url.toString(),
        'https://api.elevenlabs.io/v1/text-to-speech/voice123?output_format=mp3_44100_128',
      );
      expect(seen.headers['xi-api-key'], 'xi-test');
      final json = jsonDecode(seen.body) as Map<String, dynamic>;
      expect(json['text'], 'Сайн уу');
      expect(json['model_id'], 'eleven_v4_turbo');
      expect(json['language_code'], 'mn');
    });

    test('200 биш бол алдааны түлхүүр', () async {
      Future<String?> errFor(int code) async => (await _service(
            MockClient((_) async => http.Response('', code)),
          ).synthesize('hi', language: 'en'))
              .error;
      expect(await errFor(401), 'voice.err.noKey');
      expect(await errFor(429), 'voice.err.network');
      expect(await errFor(500), 'voice.err.network');
    });

    test('ElevenLabs detail.status -> квот / эрхийн алдаа', () async {
      Future<String?> errFor(int code, String status) async => (await _service(
            MockClient((_) async => http.Response(
                  jsonEncode({
                    'detail': {'status': status, 'message': 'x'},
                  }),
                  code,
                )),
          ).synthesize('hi', language: 'en'))
              .error;
      expect(await errFor(401, 'quota_exceeded'), 'voice.err.quota');
      expect(await errFor(401, 'missing_permissions'), 'voice.err.keyPermission');
    });

    test('түлхүүргүй бол хүсэлт явуулахгүй', () async {
      var calls = 0;
      final svc = _service(
        MockClient((_) async {
          calls++;
          return http.Response('', 200);
        }),
        key: '',
      );
      final res = await svc.synthesize('hi', language: 'en');
      expect(res.error, 'voice.err.noKey');
      expect(calls, 0);
    });
  });
}
