import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Дууны үйлчилгээний хариу: амжилттай бол [value], алдаатай бол [error]
/// (l10n түлхүүр: `voice.err.network`, `voice.err.noKey`, `voice.err.empty`).
class VoiceResult<T> {
  const VoiceResult.ok(T this.value) : error = null;
  const VoiceResult.fail(this.error) : value = null;

  final T? value;
  final String? error;

  bool get ok => error == null && value != null;
}

/// Дуу → текст, текст → дуу. Бүх функц алдаа шидэхгүй: алдааг
/// [VoiceResult.error]-оор буцаана (AiService-тэй ижил зарчим).
abstract class VoiceService {
  const VoiceService();

  /// API түлхүүр тохируулагдсан эсэх. Үгүй бол микрофон, чанга яригч нуугдана.
  bool get isAvailable;

  /// [audioFilePath] дахь бичлэгийг текст болгоно. [language]: `mn` эсвэл `en`.
  Future<VoiceResult<String>> transcribe(
    String audioFilePath, {
    required String language,
  });

  /// [text]-ийг уншиж, mp3 байтаар буцаана.
  Future<VoiceResult<Uint8List>> synthesize(
    String text, {
    required String language,
  });
}

/// ElevenLabs: Scribe (STT) ба Text-to-Speech (түүхий HTTP).
class ElevenLabsVoiceService extends VoiceService {
  ElevenLabsVoiceService({
    http.Client? client,
    String? apiKey,
    String? voiceId,
    String? ttsModel,
    String? sttModel,
  })  : _client = client,
        _apiKey = apiKey ?? _envKey,
        _voiceId = voiceId ?? _envVoice,
        _ttsModel = ttsModel ?? _envTtsModel,
        _sttModel = sttModel ?? _envSttModel;

  static const String _envKey = String.fromEnvironment('ELEVENLABS_API_KEY');

  /// Docs-ийн жишээнд буй voice id. Өөр дуу сонгохдоо dart-define-аар солино.
  static const String _envVoice = String.fromEnvironment(
    'ELEVENLABS_VOICE_ID',
    defaultValue: 'JBFqnCBsd6RMkjVDRZzb',
  );

  /// Монгол хэлийг дэмждэг загвар (eleven_multilingual_v2, flash v2.5 дэмждэггүй).
  static const String _envTtsModel = String.fromEnvironment(
    'ELEVENLABS_TTS_MODEL',
    defaultValue: 'eleven_v4_turbo',
  );
  static const String _envSttModel = String.fromEnvironment(
    'ELEVENLABS_STT_MODEL',
    defaultValue: 'scribe_v3',
  );

  static const String _base = 'https://api.elevenlabs.io/v1';
  static const Duration timeout = Duration(seconds: 45);

  http.Client? _client;
  final String _apiKey;
  final String _voiceId;
  final String _ttsModel;
  final String _sttModel;

  http.Client get _http => _client ??= http.Client();

  @override
  bool get isAvailable => _apiKey.isNotEmpty && _voiceId.isNotEmpty;

  /// STT: ISO 639-3 (`mon`, `eng`).
  static String sttLanguage(String language) => language == 'mn' ? 'mon' : 'eng';

  /// TTS: ISO 639-1 (`mn`, `en`).
  static String ttsLanguage(String language) => language == 'mn' ? 'mn' : 'en';

  String? _errorFor(http.Response res) {
    final status = res.statusCode;
    var detailStatus = '';
    var message = '';
    try {
      final b = jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
      final d = b is Map ? b['detail'] : null;
      if (d is Map) {
        detailStatus = '${d['status'] ?? ''}';
        message = '${d['message'] ?? ''}';
      }
    } catch (_) {}
    debugPrint('[Voice] HTTP $status status=$detailStatus message=$message');
    if (detailStatus == 'quota_exceeded' || status == 402) return 'voice.err.quota';
    if (detailStatus == 'missing_permissions') return 'voice.err.keyPermission';
    if (status == 401 || status == 403) return 'voice.err.noKey';
    return 'voice.err.network';
  }

  @override
  Future<VoiceResult<String>> transcribe(
    String audioFilePath, {
    required String language,
  }) async {
    if (!isAvailable) return const VoiceResult.fail('voice.err.noKey');
    try {
      final request = http.MultipartRequest('POST', Uri.parse('$_base/speech-to-text'))
        ..headers['xi-api-key'] = _apiKey
        ..fields['model_id'] = _sttModel
        ..fields['language_code'] = sttLanguage(language)
        ..files.add(await http.MultipartFile.fromPath('file', audioFilePath));
      final streamed = await _http.send(request).timeout(timeout);
      final res = await http.Response.fromStream(streamed).timeout(timeout);
      if (res.statusCode != 200) return VoiceResult.fail(_errorFor(res));
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final text = body is Map ? body['text'] : null;
      if (text is! String || text.trim().isEmpty) {
        return const VoiceResult.fail('voice.err.empty');
      }
      return VoiceResult.ok(text.trim());
    } catch (e) {
      debugPrint('[Voice] exception: $e');
      // SocketException, TimeoutException, ClientException, FileSystemException г.м.
      return const VoiceResult.fail('voice.err.network');
    }
  }

  @override
  Future<VoiceResult<Uint8List>> synthesize(
    String text, {
    required String language,
  }) async {
    if (!isAvailable) return const VoiceResult.fail('voice.err.noKey');
    if (text.trim().isEmpty) return const VoiceResult.fail('voice.err.empty');
    try {
      final res = await _http
          .post(
            Uri.parse('$_base/text-to-speech/$_voiceId?output_format=mp3_44100_128'),
            headers: {
              'content-type': 'application/json',
              'xi-api-key': _apiKey,
            },
            body: jsonEncode({
              'text': text,
              'model_id': _ttsModel,
              'language_code': ttsLanguage(language),
            }),
          )
          .timeout(timeout);
      if (res.statusCode != 200) return VoiceResult.fail(_errorFor(res));
      if (res.bodyBytes.isEmpty) return const VoiceResult.fail('voice.err.empty');
      return VoiceResult.ok(res.bodyBytes);
    } catch (e) {
      debugPrint('[Voice] exception: $e');
      return const VoiceResult.fail('voice.err.network');
    }
  }
}
