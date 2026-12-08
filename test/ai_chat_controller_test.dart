import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mood_tracker/core/l10n.dart';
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

  group('buildMoodChatSeed', () {
    final today = DateTime(2026, 12, 8);
    MoodEntry entry({DateTime? date, String note = '', List<String> tags = const []}) =>
        MoodEntry(
          date: date ?? today,
          mood: MoodType.sad,
          note: note,
          tags: tags,
          updatedAt: today,
        );

    test('mn: тэмдэглэл, шошготой', () {
      final text = buildMoodChatSeed(
        entry(note: ' Шалгалт муу өгсөн ', tags: const ['work', 'family']),
        const S('mn'),
        now: today,
      );
      expect(text, 'Өнөөдөр би гунигтай байна. Шалгалт муу өгсөн Холбоотой: ажил, гэр бүл.');
    });

    test('en: тэмдэглэл, шошготой', () {
      final text = buildMoodChatSeed(
        entry(note: 'Bad exam', tags: const ['work']),
        const S('en'),
        now: today,
      );
      expect(text, 'Today I feel sad. Bad exam Related: work.');
    });

    test('тэмдэглэлгүй бол зөвхөн мэдрэмжийн өгүүлбэр', () {
      expect(buildMoodChatSeed(entry(), const S('mn'), now: today), 'Өнөөдөр би гунигтай байна.');
      expect(buildMoodChatSeed(entry(), const S('en'), now: today), 'Today I feel sad.');
    });

    test('өнгөрсөн өдөр огноотой', () {
      final past = entry(date: DateTime(2026, 12, 5), note: 'Ядарсан');
      expect(
        buildMoodChatSeed(past, const S('mn'), now: today),
        '12 сарын 5-нд би гунигтай байсан. Ядарсан',
      );
      expect(
        buildMoodChatSeed(past, const S('en'), now: today),
        'On Dec 5 I felt sad. Ядарсан',
      );
    });
  });

  group('Чатын түүх хадгалах', () {
    test('restore өмнөх түүхийг эхэнд нэмж, шинэ мессежүүдийг onMessage-ээр дамжуулна', () async {
      final ai = FakeAiService(reply: 'Би энд байна');
      final saved = <AiMessage>[];
      final c = AiChatController(
        ai: ai,
        voice: FakeVoiceService(available: false),
        language: 'mn',
        onMessage: saved.add,
      );
      c.restore([
        AiMessage.user('Өчигдөр'),
        AiMessage.assistant([
          {'type': 'text', 'text': 'Өчигдрийн хариу'},
        ]),
      ]);
      expect(saved, isEmpty); // сэргээсэн мессежийг дахин хадгалахгүй

      await c.send('Өнөөдөр');
      expect(c.history.map((m) => m.text), ['Өчигдөр', 'Өчигдрийн хариу', 'Өнөөдөр', 'Би энд байна']);
      expect(saved.map((m) => m.role), ['user', 'assistant']);
      expect(saved.map((m) => m.text), ['Өнөөдөр', 'Би энд байна']);
      // AI өмнөх яриаг мэдэж хариулна
      expect(ai.chatCalls.last.length, 3);
    });

    test('алдаатай хүсэлтийн дараа retry хэрэглэгчийн мессежийг давхар хадгалахгүй', () async {
      final ai = FakeAiService(error: 'ai.err.network');
      final saved = <AiMessage>[];
      final c = AiChatController(
        ai: ai,
        voice: FakeVoiceService(available: false),
        language: 'mn',
        onMessage: saved.add,
      );
      await c.send('Сайн уу');
      ai.error = null;
      await c.retry();
      expect(saved.map((m) => m.role), ['user', 'assistant']);
    });

    test('AI руу зөвхөн сүүлийн мессежүүдийг, хэрэглэгчийнхээр эхлүүлж илгээнэ', () async {
      final ai = FakeAiService(reply: 'ok');
      final c = AiChatController(
        ai: ai,
        voice: FakeVoiceService(available: false),
        language: 'mn',
        maxContextMessages: 4,
      );
      c.restore([
        for (var i = 0; i < 6; i++)
          i.isEven
              ? AiMessage.user('a$i')
              : AiMessage.assistant([
                  {'type': 'text', 'text': 'b$i'},
                ]),
      ]);
      await c.send('шинэ');
      final sent = ai.chatCalls.last;
      expect(sent.length, lessThanOrEqualTo(4));
      expect(sent.first.isUser, isTrue);
      expect(sent.last.text, 'шинэ');
      expect(c.history.length, 8); // дэлгэц дээр бүх түүх хэвээр
    });

    test('clearHistory түүхийг цэвэрлэж, onClear дуудна', () async {
      var cleared = 0;
      final c = AiChatController(
        ai: FakeAiService(),
        voice: FakeVoiceService(available: false),
        language: 'mn',
        onClear: () async => cleared++,
      );
      await c.send('Сайн уу');
      expect(c.history, isNotEmpty);
      await c.clearHistory();
      expect(c.history, isEmpty);
      expect(cleared, 1);
    });
  });
}
