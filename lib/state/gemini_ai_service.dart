import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';
import 'ai_service.dart';

/// Google Gemini API (түүхий HTTP, үнэгүй түвшинтэй). Prompt-ууд Claude-тэй
/// ижил ([AiPrompts]); алдааг [AiReply.error]-оор буцаана, хэзээ ч шидэхгүй.
class GeminiAiService extends AiService {
  GeminiAiService({
    http.Client? client,
    String? apiKey,
    String? model,
    List<String>? models,
    Duration? attemptTimeout,
    DateTime Function()? now,
  })  : _client = client,
        _apiKey = apiKey ?? _envKey,
        _models = _buildChain(models, model ?? _envModel),
        _attemptTimeout = attemptTimeout ?? timeout,
        _now = now ?? DateTime.now;

  static const String _envKey = String.fromEnvironment('GEMINI_API_KEY');
  static const String _envModel = String.fromEnvironment(
    'GEMINI_MODEL',
    defaultValue: 'gemini-3.8-flash',
  );

  /// Үндсэн загвар дүүрсэн (503 г.м.) үед дараалан туршиж үзэх загварууд.
  static const List<String> fallbackModels = ['gemini-3.6-flash', 'gemini-3.5-flash'];

  /// Загвар тус бүрийн оролдлогын хугацаа.
  static const Duration timeout = Duration(seconds: 30);

  /// Амжилттай загварыг хэр удаан "наалдуулах" вэ (дараа нь үндсэн рүү буцна).
  static const Duration stickyFor = Duration(minutes: 10);

  static List<String> _buildChain(List<String>? models, String primary) {
    final chain = <String>[];
    for (final m in models ?? [primary, ...fallbackModels]) {
      if (m.isNotEmpty && !chain.contains(m)) chain.add(m);
    }
    return chain;
  }

  /// Загвар бүрийн endpoint. Түлхүүрийг URL-д биш `x-goog-api-key` толгойд өгнө.
  Uri endpointFor(String model) => Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent');

  Uri get endpoint => endpointFor(_models.first);

  http.Client? _client;
  final String _apiKey;
  final List<String> _models;
  final Duration _attemptTimeout;
  final DateTime Function() _now;

  /// Сүүлд амжилттай хариулсан (үндсэн биш) загвар ба тэр үеийн цаг.
  String? _stickyModel;
  DateTime? _stickyAt;

  http.Client get _http => _client ??= http.Client();

  @override
  bool get isAvailable => _apiKey.isNotEmpty;

  @override
  Future<AiReply> moodFeedback({
    required MoodEntry entry,
    required List<MoodEntry> recent,
    required String language,
    String? userName,
  }) {
    return _send(
      system: AiPrompts.feedbackSystem(language),
      messages: [
        AiMessage.user(AiPrompts.feedbackUser(
          entry: entry,
          recent: recent,
          language: language,
          userName: userName,
        )),
      ],
    );
  }

  @override
  Future<AiReply> chat({
    required List<AiMessage> history,
    required String context,
    required String language,
  }) {
    return _send(
      system: AiPrompts.chatSystem(context: context, language: language),
      messages: history,
    );
  }

  /// Түүхийн мессеж -> Gemini `contents` элемент. Туслахын өмнөх хариуны
  /// түүхий `parts`-ийг (thoughtSignature-тай) хэвээр буцаана. Хариуг өөр
  /// загвар үүсгэсэн бол signature болон thought хэсгийг хасна.
  static Map<String, dynamic> _toContent(AiMessage m, String model) {
    if (m.isUser) {
      return {
        'role': 'user',
        'parts': [
          {'text': m.text},
        ],
      };
    }
    for (final b in m.content) {
      final raw = b[AiMessage.geminiPartsKey];
      if (raw is List && raw.isNotEmpty) {
        final from = b[AiMessage.geminiModelKey];
        if (from is String && from != model) {
          final clean = [
            for (final p in raw)
              if (p is Map && p['thought'] != true)
                {for (final e in p.entries) if (e.key != 'thoughtSignature') e.key: e.value},
          ];
          if (clean.isNotEmpty) return {'role': 'model', 'parts': clean};
          break;
        }
        return {'role': 'model', 'parts': raw};
      }
    }
    return {
      'role': 'model',
      'parts': [
        {'text': m.text},
      ],
    };
  }

  /// Эхлэх загварууд: наалдсан загвар (хугацаа дуусаагүй бол) эхэнд, үлдсэн нь дарааллаараа.
  List<String> _order() {
    final s = _stickyModel;
    final at = _stickyAt;
    if (s != null && at != null) {
      if (_now().difference(at) < stickyFor && _models.contains(s)) {
        return [s, ..._models.where((m) => m != s)];
      }
      _stickyModel = null;
      _stickyAt = null;
    }
    return _models;
  }

  static bool _retryable(int status) =>
      status == 429 || status == 500 || status == 502 || status == 503 || status == 504;

  Future<AiReply> _send({
    required String system,
    required List<AiMessage> messages,
  }) async {
    if (!isAvailable) return const AiReply.fail('ai.err.noKey');
    final order = _order();
    AiReply last = const AiReply.fail('ai.err.network');
    for (var i = 0; i < order.length; i++) {
      final model = order[i];
      final next = i + 1 < order.length ? order[i + 1] : null;
      String why;
      try {
        final res = await _http
            .post(
              endpointFor(model),
              headers: {
                'content-type': 'application/json',
                'x-goog-api-key': _apiKey,
              },
              body: jsonEncode({
                'systemInstruction': {
                  'parts': [
                    {'text': system},
                  ],
                },
                'contents': [for (final m in messages) _toContent(m, model)],
                'generationConfig': {
                  'maxOutputTokens': 4000,
                  // Хурдан хариулахын тулд бодолтыг бага байлгана.
                  'thinkingConfig': {'thinkingLevel': 'LOW'},
                },
              }),
            )
            .timeout(_attemptTimeout);
        last = _parse(res, model);
        if (last.ok) {
          _remember(model);
          return last;
        }
        // Зөвхөн ачаалал/квотын алдаанд л дараагийн загвар руу шилжинэ.
        if (!_retryable(res.statusCode)) return last;
        why = '${res.statusCode}';
      } on TimeoutException {
        debugPrint('[AI] gemini $model timeout');
        last = const AiReply.fail('ai.err.network');
        why = 'timeout';
      } catch (e) {
        // SocketException, ClientException г.м. - дахин оролдохгүй.
        debugPrint('[AI] gemini exception: $e');
        return const AiReply.fail('ai.err.network');
      }
      if (next != null) debugPrint('Gemini: $model $why → $next');
    }
    return last;
  }

  /// Амжилттай загварыг санана: үндсэн бол цэвэрлэнэ, өөр бол цагтай нь хамт хадгална.
  void _remember(String model) {
    if (model == _models.first) {
      _stickyModel = null;
      _stickyAt = null;
    } else if (_stickyModel != model) {
      _stickyModel = model;
      _stickyAt = _now();
    }
  }

  static const _refusalReasons = {
    'SAFETY',
    'PROHIBITED_CONTENT',
    'BLOCKLIST',
    'SPII',
    'RECITATION',
    'IMAGE_SAFETY',
  };

  AiReply _parse(http.Response res, String model) {
    final status = res.statusCode;
    if (status != 200) {
      // Алдааны биеийг аюулгүй задлана (түлхүүр, хүсэлтийн бие хэзээ ч хэвлэхгүй).
      var errStatus = '';
      var message = '';
      var reasons = '';
      try {
        final b = jsonDecode(utf8.decode(res.bodyBytes, allowMalformed: true));
        final err = b is Map ? b['error'] : null;
        if (err is Map) {
          errStatus = '${err['status'] ?? ''}';
          message = '${err['message'] ?? ''}';
          final details = err['details'];
          if (details is List) {
            reasons = details
                .whereType<Map>()
                .map((d) => '${d['reason'] ?? ''}')
                .join(',');
          }
        }
      } catch (_) {}
      debugPrint('[AI] gemini HTTP $status status=$errStatus message=$message');
      final invalidKey = reasons.contains('API_KEY_INVALID') ||
          message.toLowerCase().contains('api key not valid');
      if (status == 401 || status == 403 || (status == 400 && invalidKey)) {
        return const AiReply.fail('ai.err.noKey');
      }
      if (status == 429 || errStatus == 'RESOURCE_EXHAUSTED') {
        return const AiReply.fail('ai.err.quota');
      }
      if (status == 500 || status == 502 || status == 503 || status == 504) {
        return const AiReply.fail('ai.err.busy');
      }
      if (status == 400 || status == 404 || status == 413 || status == 422) {
        return const AiReply.fail('ai.err.request');
      }
      return const AiReply.fail('ai.err.network');
    }
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map<String, dynamic>) {
        return const AiReply.fail('ai.err.network');
      }
      final feedback = body['promptFeedback'];
      final blockReason = feedback is Map ? '${feedback['blockReason'] ?? ''}' : '';
      final candidates = body['candidates'];
      final cand = candidates is List && candidates.isNotEmpty && candidates.first is Map
          ? candidates.first as Map
          : null;
      if (cand == null) {
        final blocked = blockReason.isNotEmpty && blockReason != 'BLOCK_REASON_UNSPECIFIED';
        return AiReply.fail(blocked ? 'ai.err.refusal' : 'ai.err.network');
      }
      if (_refusalReasons.contains('${cand['finishReason'] ?? ''}')) {
        return const AiReply.fail('ai.err.refusal');
      }
      final content = cand['content'];
      final rawParts = content is Map && content['parts'] is List
          ? (content['parts'] as List)
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList()
          : <Map<String, dynamic>>[];
      // thought: true хэсгийг алгасна. MAX_TOKENS-д тулсан ч байгаа текстийг ашиглана.
      final text = rawParts
          .where((p) => p['thought'] != true && p['text'] is String)
          .map((p) => p['text'] as String)
          .join()
          .trim();
      if (text.isEmpty) return const AiReply.fail('ai.err.network');
      return AiReply.ok(text, [
        {
          'type': 'text',
          'text': text,
          // Түүхий parts (thoughtSignature-тай) дараагийн хүсэлтэд хэвээр буцна.
          AiMessage.geminiPartsKey: rawParts,
          AiMessage.geminiModelKey: model,
        },
      ]);
    } catch (_) {
      return const AiReply.fail('ai.err.network');
    }
  }
}
