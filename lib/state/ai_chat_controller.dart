import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/dates.dart';
import '../core/l10n.dart';
import '../models/models.dart';
import 'ai_service.dart';
import 'voice_service.dart';

/// Бүртгэлийн тэмдэглэлээс чатын эхний мессеж (хэрэглэгч өөрөө ярьж буй
/// хэлбэрээр): мэдрэмж, тэмдэглэл, шошго. Өнөөдрийнх биш бол огноотой.
String buildMoodChatSeed(MoodEntry e, S s, {DateTime? now}) {
  final mood = s(e.mood.labelKey).toLowerCase();
  final isToday = sameDay(e.date, now ?? DateTime.now());
  final b = StringBuffer(
    isToday
        ? s.f('chat.seed.today', {'mood': mood})
        : s.f('chat.seed.past', {'date': s.shortDate(e.date), 'mood': mood}),
  );
  final note = e.note.trim();
  if (note.isNotEmpty) b.write(' $note');
  if (e.tags.isNotEmpty) {
    final tags = e.tags.map((t) => s('tag.$t').toLowerCase()).join(', ');
    b.write(' ${s.f('chat.seed.tags', {'tags': tags})}');
  }
  return b.toString();
}

/// Чатад өгөх "ар талын" мэдээлэл: нэр, сүүлийн [limit] бүртгэл
/// (огноо, мэдрэмж, шошго, богино тэмдэглэл).
String buildChatContext(
  List<MoodEntry> entries, {
  String? name,
  int limit = 7,
}) {
  final b = StringBuffer();
  if (name != null && name.trim().isNotEmpty) {
    b.writeln('User first name: ${name.trim()}');
  }
  final sorted = [...entries]..sort((a, b) => a.date.compareTo(b.date));
  final recent = sorted.length > limit ? sorted.sublist(sorted.length - limit) : sorted;
  if (recent.isNotEmpty) {
    b.writeln('Recent mood entries (oldest first):');
    for (final e in recent) {
      final parts = ['${dateKey(e.date)}: ${e.mood.name} (${e.mood.score}/5)'];
      if (e.tags.isNotEmpty) parts.add('tags: ${e.tags.join(', ')}');
      if (e.note.isNotEmpty) {
        final note = e.note.length > 80 ? '${e.note.substring(0, 80)}…' : e.note;
        parts.add('note: "$note"');
      }
      b.writeln('- ${parts.join(', ')}');
    }
  }
  return b.toString().trim();
}

/// AI-тай чатын төлөв (санах ойд). Түүх зөвхөн ӨСДӨГ: хэрэглэгчийн мессеж,
/// туслахын түүхий хариу ([AiReply.content]) хэвээр хадгалагдана.
/// Widget-гүйгээр тестлэхийн тулд аудио тоглуулалтыг [onAudio]-оор дамжуулна.
class AiChatController extends ChangeNotifier {
  AiChatController({
    required this.ai,
    required this.voice,
    required this.language,
    this.context = '',
    bool? speakerOn,
    this.onAudio,
  }) : speakerOn = (speakerOn ?? true) && voice.isAvailable;

  final AiService ai;
  final VoiceService voice;
  final String language;
  final String context;

  /// Хариуг дуугаар уншуулах эсэх (дуу боломжгүй бол үйлчлэхгүй).
  bool speakerOn;

  /// Синтезлэгдсэн mp3 байтыг тоглуулах callback (хуудас тоглуулна).
  final Future<void> Function(Uint8List bytes)? onAudio;

  final List<AiMessage> _history = [];
  bool _busy = false;
  bool _transcribing = false;
  bool _disposed = false;
  String? _error;
  String? _voiceError;
  String? _pendingAudio;

  List<AiMessage> get history => List.unmodifiable(_history);

  /// Хариу хүлээж байна эсвэл дууг бичвэр болгож байна: шинэ илгээлт хаагдана.
  bool get busy => _busy;
  bool get transcribing => _transcribing;

  /// Сүүлийн алдааны l10n түлхүүр (`ai.err.*` эсвэл `voice.err.*`), байхгүй бол null.
  String? get error => _error;

  /// Хариуг дуугаар уншихад гарсан зөөлөн алдаа (чат үргэлжилнэ).
  String? get voiceError => _voiceError;

  /// Алдааны дараа дахин оролдох боломжтой эсэх.
  bool get canRetry =>
      !_busy &&
      _error != null &&
      (_pendingAudio != null || (_history.isNotEmpty && _history.last.isUser));

  void setSpeaker(bool value) {
    speakerOn = value && voice.isAvailable;
    notifyListeners();
  }

  void clearVoiceError() {
    _voiceError = null;
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// Текст илгээнэ. Хоосон эсвэл өмнөх хүсэлт дуусаагүй бол юу ч хийхгүй.
  Future<void> send(String text) async {
    final t = text.trim();
    if (t.isEmpty || _busy) return;
    _busy = true;
    _error = null;
    _pendingAudio = null;
    _history.add(AiMessage.user(t));
    notifyListeners();
    await _ask();
  }

  /// Бичлэгийг бичвэр болгоод илгээнэ.
  Future<void> sendVoice(String audioPath) async {
    if (_busy) return;
    _busy = true;
    _error = null;
    _pendingAudio = audioPath;
    _transcribing = true;
    notifyListeners();
    await _transcribeAndAsk();
  }

  /// Алдаатай хүсэлтийг дахин илгээнэ (хэрэглэгчийн мессежийг давхар нэмэхгүй).
  Future<void> retry() async {
    if (!canRetry) return;
    _busy = true;
    _error = null;
    if (_pendingAudio != null) {
      _transcribing = true;
      notifyListeners();
      await _transcribeAndAsk();
    } else {
      notifyListeners();
      await _ask();
    }
  }

  Future<void> _transcribeAndAsk() async {
    final path = _pendingAudio!;
    final res = await voice.transcribe(path, language: language);
    _transcribing = false;
    if (!res.ok) {
      _error = res.error ?? 'voice.err.network';
      _busy = false;
      notifyListeners();
      return;
    }
    _pendingAudio = null;
    _history.add(AiMessage.user(res.value!));
    notifyListeners();
    await _ask();
  }

  /// Түүхийн сүүлийн хэрэглэгчийн мессежид хариу авна.
  Future<void> _ask() async {
    final reply = await ai.chat(
      history: List.of(_history),
      context: context,
      language: language,
    );
    if (reply.ok) {
      // Түүхий content-ийг (thinking блоктой) хэвээр хадгална.
      _history.add(AiMessage.assistant(reply.content));
    } else {
      _error = reply.error ?? 'ai.err.network';
    }
    _busy = false;
    notifyListeners();
    if (reply.ok) await _speak(reply.text!);
  }

  Future<void> _speak(String text) async {
    if (!speakerOn || !voice.isAvailable || onAudio == null) return;
    final res = await voice.synthesize(text, language: language);
    if (_disposed || !speakerOn) return;
    if (!res.ok) {
      _voiceError = res.error;
      notifyListeners();
      return;
    }
    await onAudio!(res.value!);
  }
}
