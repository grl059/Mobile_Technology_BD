import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mood_tracker/models/models.dart';
import 'package:mood_tracker/state/ai_chat_controller.dart';
import 'package:mood_tracker/state/ai_service.dart';

import 'fakes.dart';

/// Дуудлагыг гараар дуусгах хүртэл хүлээлгэдэг AI.
class _SlowAi extends FakeAiService {
  final List<Completer<AiReply>> pending = [];

  @override
  Future<AiReply> chat({
    required List<AiMessage> history,
    required String context,
    required String language,
  }) {
    chatCalls.add(List.of(history));
    final c = Completer<AiReply>();
    pending.add(c);
    return c.future;
  }
}

AiChatController _chat(
  FakeAiService ai,
  FakeVoiceService voice, {
  List<Uint8List>? audio,
}) =>
    AiChatController(
      ai: ai,
      voice: voice,
      language: 'mn',
      context: 'ctx',
      onAudio: audio == null ? null : (b) async => audio.add(b),
    );

void main() {
  test('илгээхэд хэрэглэгч ба туслахын мессеж нэмэгдэж, түүхий content буцна', () async {
    final ai = FakeAiService(reply: 'Сайн уу');
    final c = _chat(ai, FakeVoiceService(available: false));
    await c.send('  Сайн байна уу  ');
    expect(c.history.map((m) => m.role), ['user', 'assistant']);
    expect(c.history.first.text, 'Сайн байна уу');
    expect(c.history.last.text, 'Сайн уу');

    // Дараагийн дуудлагад өмнөх туслахын content хэвээр орно.
    final raw = c.history.last.content;
    await c.send('Баярлалаа');
    final second = ai.chatCalls.last;
    expect(second.length, 3);
    expect(identical(second[1].content, raw), isTrue);
    expect(second.last.isUser, isTrue);
  });

  test('алдаа гарвал хэрэглэгчийн мессеж үлдэж, retry хийнэ', () async {
    final ai = FakeAiService(error: 'ai.err.network');
    final c = _chat(ai, FakeVoiceService(available: false));
    await c.send('Сайн уу');
    expect(c.error, 'ai.err.network');
    expect(c.history.length, 1);
    expect(c.canRetry, isTrue);

    ai.error = null;
    await c.retry();
    expect(c.error, isNull);
    expect(c.history.map((m) => m.role), ['user', 'assistant']);
    expect(ai.chatCalls.last.length, 1);
  });

  test('хариу хүлээж байхад дахин илгээхгүй', () async {
    final ai = _SlowAi();
    final c = _chat(ai, FakeVoiceService(available: false));
    final first = c.send('нэг');
    expect(c.busy, isTrue);
    await c.send('хоёр');
    await c.sendVoice('/tmp/a.m4a');
    expect(ai.chatCalls.length, 1);
    expect(c.history.length, 1);
    ai.pending.first.complete(const AiReply.ok('ok', [
      {'type': 'text', 'text': 'ok'},
    ]));
    await first;
    expect(c.busy, isFalse);
    expect(c.history.length, 2);
  });

  test('дуут урсгал: transcribe, илгээх, синтез', () async {
    final ai = FakeAiService(reply: 'Би сонсож байна');
    final voice = FakeVoiceService(transcript: 'Өнөөдөр хэцүү байлаа');
    final audio = <Uint8List>[];
    final c = _chat(ai, voice, audio: audio);
    expect(c.speakerOn, isTrue);
    await c.sendVoice('/tmp/a.m4a');
    expect(voice.transcribeCalls, ['/tmp/a.m4a']);
    expect(c.history.first.text, 'Өнөөдөр хэцүү байлаа');
    expect(voice.synthCalls, ['Би сонсож байна']);
    expect(audio.length, 1);
  });

  test('чанга яригч унтраалттай бол синтез хийхгүй', () async {
    final voice = FakeVoiceService();
    final c = _chat(FakeAiService(), voice, audio: []);
    c.setSpeaker(false);
    await c.send('hi');
    expect(voice.synthCalls, isEmpty);
  });

  test('дуу ойлгогдохгүй бол алдаа, retry дахин transcribe хийнэ', () async {
    final ai = FakeAiService();
    final voice = FakeVoiceService(transcribeError: 'voice.err.empty');
    final c = _chat(ai, voice);
    await c.sendVoice('/tmp/a.m4a');
    expect(c.error, 'voice.err.empty');
    expect(c.history, isEmpty);
    expect(ai.chatCalls, isEmpty);
    voice.transcribeError = null;
    await c.retry();
    expect(voice.transcribeCalls.length, 2);
    expect(c.history.length, 2);
  });

  test('синтезийн алдаа чатыг тасалдуулахгүй', () async {
    final voice = FakeVoiceService(synthError: 'voice.err.network');
    final c = _chat(FakeAiService(), voice, audio: []);
    await c.send('hi');
    expect(c.error, isNull);
    expect(c.voiceError, 'voice.err.network');
    expect(c.history.length, 2);
  });

  test('buildChatContext: сүүлийн 7 бүртгэл, нэр', () {
    final entries = [
      for (var i = 1; i <= 9; i++)
        MoodEntry(
          date: DateTime(2026, 11, i),
          mood: MoodType.sad,
          note: i == 9 ? 'Ядарсан' : '',
          tags: const ['work'],
          updatedAt: DateTime(2026, 11, i),
        ),
    ];
    final ctx = buildChatContext(entries, name: 'Номин');
    expect(ctx, contains('Номин'));
    expect(ctx, contains('2026-11-09'));
    expect(ctx, contains('Ядарсан'));
    expect(ctx, isNot(contains('2026-11-02')));
    expect('- 2026'.allMatches(ctx).length, 7);
  });
}
