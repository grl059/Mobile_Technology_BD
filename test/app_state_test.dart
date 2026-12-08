import 'package:flutter_test/flutter_test.dart';
import 'package:mood_tracker/core/dates.dart';
import 'package:mood_tracker/core/l10n.dart';
import 'package:mood_tracker/core/l10n_strings.dart';
import 'package:mood_tracker/core/palette.dart';
import 'package:mood_tracker/models/models.dart';
import 'package:mood_tracker/state/achievements.dart';
import 'package:mood_tracker/state/ai_service.dart';
import 'package:mood_tracker/state/app_state.dart';
import 'package:mood_tracker/state/stats.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

late FakeAuthBackend auth;
late MemoryStore store;
late FakeCloudStore cloud;
late FakeAiService ai;

/// Ижил "төхөөрөмж" (store), Firebase (auth, cloud)-аар аппыг дахин ачаална.
Future<AppState> loadState() =>
    AppState.load(auth: auth, store: store, cloud: cloud, ai: ai, voice: FakeVoiceService());

/// Үүлэн рүү илгээх зэрэг хүлээгдээгүй ажлуудыг дуусгана.
Future<void> settle() => Future<void>.delayed(Duration.zero);

Future<AppState> freshState() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  auth = FakeAuthBackend();
  store = MemoryStore();
  cloud = FakeCloudStore();
  ai = FakeAiService();
  return loadState();
}

Future<AppState> registeredState() async {
  final state = await freshState();
  final error = await state.register(
    name: 'Номин Эрдэнэ',
    email: 'nomin@email.com',
    password: 'secret1',
  );
  expect(error, isNull);
  return state;
}

void main() {
  group('Нэвтрэлт', () {
    test('бүртгүүлж, гарч, дахин нэвтэрнэ', () async {
      final state = await freshState();
      expect(state.isLoggedIn, isFalse);

      final error = await state.register(
        name: 'Номин Эрдэнэ',
        email: ' Nomin@Email.com ',
        password: 'secret1',
      );
      expect(error, isNull);
      expect(state.isLoggedIn, isTrue);
      expect(state.user!.email, 'nomin@email.com');
      expect(state.user!.firstName, 'Номин');

      state.logout();
      expect(state.isLoggedIn, isFalse);

      expect(await state.login('nomin@email.com', 'wrong'), 'err.wrongPassword');
      expect(await state.login('nobody@email.com', 'secret1'), 'err.noAccount');
      expect(await state.login('NOMIN@email.com', 'secret1'), isNull);
      expect(state.isLoggedIn, isTrue);
    });

    test('давхар и-мэйлээр бүртгүүлэхийг хориглоно', () async {
      final state = await registeredState();
      state.logout();
      final error = await state.register(
        name: 'Өөр хүн',
        email: 'nomin@email.com',
        password: 'another1',
      );
      expect(error, 'err.emailTaken');
      expect(state.isLoggedIn, isFalse);
    });

    test('профайл шинэчилж, и-мэйл давхцахыг шалгана', () async {
      final state = await registeredState();
      state.logout();
      await state.register(name: 'Хоёр', email: 'two@email.com', password: 'secret2');

      final taken = state.updateProfile(
        name: 'Хоёр',
        email: 'nomin@email.com',
        avatar: 1,
      );
      expect(taken, 'err.emailTaken');

      final ok = state.updateProfile(
        name: 'Хоёр Шинэ',
        email: 'two@email.com',
        avatar: 3,
      );
      expect(ok, isNull);
      expect(state.user!.name, 'Хоёр Шинэ');
      expect(state.user!.avatar, 3);
    });

    test('хэрэглэгч бүрийн өгөгдөл тусдаа хадгалагдана', () async {
      final state = await registeredState();
      final today = dateOnly(DateTime.now());
      state.saveEntry(date: today, mood: MoodType.joyful, note: '', tags: const []);
      expect(state.allEntries.length, 1);

      state.logout();
      await state.register(name: 'Хоёр', email: 'two@email.com', password: 'secret2');
      expect(state.allEntries, isEmpty);

      state.logout();
      await state.login('nomin@email.com', 'secret1');
      expect(state.allEntries.length, 1);
    });
  });

  group('Мэдрэмжийн бүртгэл', () {
    test('хадгалж, дахин ачаалахад үлдэнэ; дараалал тоологдоно', () async {
      final state = await registeredState();
      final today = dateOnly(DateTime.now());

      state.saveEntry(
        date: today,
        mood: MoodType.happy,
        note: '  Сайхан өдөр  ',
        tags: const ['work'],
      );
      state.saveEntry(
        date: addDays(today, -1),
        mood: MoodType.calm,
        note: '',
        tags: const [],
      );
      state.saveEntry(
        date: addDays(today, -3),
        mood: MoodType.sad,
        note: '',
        tags: const [],
      );

      expect(state.entryFor(today)!.note, 'Сайхан өдөр');
      expect(state.streak, 2);

      final reloaded = await loadState();
      expect(reloaded.isLoggedIn, isTrue);
      expect(reloaded.allEntries.length, 3);
      expect(reloaded.entryFor(today)!.mood, MoodType.happy);
      expect(reloaded.entryFor(today)!.tags, ['work']);
    });

    test('засаж, устгана', () async {
      final state = await registeredState();
      final today = dateOnly(DateTime.now());
      state.saveEntry(date: today, mood: MoodType.happy, note: 'a', tags: const []);
      state.saveEntry(date: today, mood: MoodType.angry, note: 'b', tags: const []);
      expect(state.allEntries.length, 1);
      expect(state.entryFor(today)!.mood, MoodType.angry);

      state.deleteEntry(today);
      expect(state.entryFor(today), isNull);
      expect(state.streak, 0);
    });

    test('статистик: 7 хоногийн дундаж', () async {
      final state = await registeredState();
      final today = dateOnly(DateTime.now());
      state.saveEntry(date: today, mood: MoodType.joyful, note: '', tags: const ['work']);
      state.saveEntry(date: addDays(today, -1), mood: MoodType.calm, note: '', tags: const ['work']);
      state.saveEntry(date: addDays(today, -2), mood: MoodType.angry, note: '', tags: const []);

      final stats = computeStats(state, StatsRange.week, const S('en'), DateTime.now());
      expect(stats.buckets.length, 7);
      expect(stats.count, 3);
      expect(stats.avg, closeTo(3.0, 0.0001));
      expect(stats.topTag, 'work');
      expect(stats.buckets.last.avg, 5);
    });

    test('цэвэрлэх', () async {
      final state = await registeredState();
      state.saveEntry(
        date: DateTime.now(),
        mood: MoodType.happy,
        note: '',
        tags: const [],
      );
      state.clearAllData();
      expect(state.allEntries, isEmpty);
      expect(state.notifications.where((n) => n.id == 'welcome'), isEmpty);
    });
  });

  group('Мэдэгдэл', () {
    test('бүртгүүлэхэд угтах мэдэгдэл үүсч, уншсан болгоно', () async {
      final state = await registeredState();
      expect(state.notifications.any((n) => n.id == 'welcome'), isTrue);
      expect(state.unreadCount, greaterThan(0));
      state.markAllRead();
      expect(state.unreadCount, 0);
      state.removeNotification('welcome');
      expect(state.notifications.any((n) => n.id == 'welcome'), isFalse);
    });

    test('3 өдрийн дараалалд шагналын мэдэгдэл үүснэ', () async {
      final state = await registeredState();
      final today = dateOnly(DateTime.now());
      for (var i = 0; i < 3; i++) {
        state.saveEntry(
          date: addDays(today, -i),
          mood: MoodType.happy,
          note: '',
          tags: const [],
        );
      }
      expect(state.notifications.any((n) => n.type == 'streak'), isTrue);
    });
  });

  group('Тохиргоо', () {
    test('сэдэв, хэл, сануулга хадгалагдана', () async {
      final state = await registeredState();
      state.setLanguage('en');
      state.setThemeMode(AppThemeMode.dark);
      state.setFollowSystem(true);
      state.setReminder(const ReminderSettings(enabled: false, hour: 8, days: {0, 2}));

      final reloaded = await loadState();
      expect(reloaded.language, 'en');
      expect(reloaded.themeMode, AppThemeMode.dark);
      expect(reloaded.followSystem, isTrue);
      expect(reloaded.reminder.enabled, isFalse);
      expect(reloaded.reminder.hour, 8);
      expect(reloaded.reminder.days, {0, 2});

      state.setLanguage('xx'); // дэмжигдээгүй хэл үл тооно
      expect(state.language, 'en');
    });
  });

  group('Амжилт', () {
    MoodEntry entry(DateTime d, MoodType m, {String note = '', List<String> tags = const []}) =>
        MoodEntry(date: d, mood: m, updatedAt: d, note: note, tags: tags);

    test('longestStreak ба computeAchievements зөв тооцно', () {
      final today = dateOnly(DateTime.now());
      final entries = [
        for (final i in [0, 1, 2, 5, 6])
          entry(addDays(today, -i), MoodType.happy, note: i == 0 ? 'тэмдэглэл' : ''),
        entry(addDays(today, -10), MoodType.angry, tags: const ['work', 'sport']),
      ];
      expect(longestStreak(entries), 3);
      expect(longestStreak(const <MoodEntry>[]), 0);

      final list = computeAchievements(
        entries: entries,
        challengeLogged: 4,
      );
      expect(list.map((a) => a.id).toList(), achievementIds);
      AchievementStatus byId(String id) => list.firstWhere((a) => a.id == id);
      expect(byId('first').achieved, isTrue);
      expect(byId('streak3').achieved, isTrue);
      expect(byId('streak7').achieved, isFalse);
      expect(byId('streak7').progress, 3);
      expect(byId('total10').progress, 6);
      expect(byId('notes10').progress, 1);
      expect(byId('moods5').progress, 2);
      expect(byId('tags6').progress, 2);
      expect(byId('challenge30').progress, 4);
    });

    test('анхны бүртгэл "first" тэмдгийг нээж, мэдэгдэл үүсгэнэ', () async {
      final state = await registeredState();
      expect(state.unlockedCount, 0);
      final today = dateOnly(DateTime.now());

      final fresh = state.saveEntry(
        date: today,
        mood: MoodType.happy,
        note: '',
        tags: const [],
      );
      expect(fresh, ['first']);
      expect(state.isUnlocked('first'), isTrue);
      expect(state.unlockedOn('first'), today);
      expect(state.notifications.any((n) => n.id == 'badge-first'), isTrue);

      final again = state.saveEntry(
        date: today,
        mood: MoodType.calm,
        note: '',
        tags: const [],
      );
      expect(again, isEmpty);
      expect(state.notifications.where((n) => n.id == 'badge-first').length, 1);
    });

    test('тэмдэг бүртгэл устахад үлдэж, дахин ачаалахад хадгалагдана', () async {
      final state = await registeredState();
      final today = dateOnly(DateTime.now());
      for (var i = 0; i < 3; i++) {
        state.saveEntry(
          date: addDays(today, -i),
          mood: MoodType.happy,
          note: '',
          tags: const [],
        );
      }
      expect(state.isUnlocked('streak3'), isTrue);

      for (var i = 0; i < 3; i++) {
        state.deleteEntry(addDays(today, -i));
      }
      expect(state.isUnlocked('streak3'), isTrue);

      final reloaded = await loadState();
      expect(reloaded.isUnlocked('streak3'), isTrue);
      expect(reloaded.isUnlocked('first'), isTrue);
    });

    test('clearAllData тэмдэг, сорилтыг арилгана', () async {
      final state = await registeredState();
      state.saveEntry(
        date: DateTime.now(),
        mood: MoodType.happy,
        note: '',
        tags: const [],
      );
      state.startChallenge();
      state.clearAllData();

      expect(state.unlockedCount, 0);
      expect(state.challenge, isNull);

      final reloaded = await loadState();
      expect(reloaded.unlockedCount, 0);
      expect(reloaded.challenge, isNull);
    });
  });

  group('30 өдрийн сорилт', () {
    test('эхлүүлж, явц тоологдоно, зогсооно', () async {
      final state = await registeredState();
      expect(state.challengeStatus, ChallengeStatus.none);

      state.startChallenge();
      expect(state.challengeStatus, ChallengeStatus.active);
      expect(state.challengeDay, 1);
      expect(state.challengeLogged, 0);

      state.saveEntry(
        date: DateTime.now(),
        mood: MoodType.calm,
        note: '',
        tags: const [],
      );
      expect(state.challengeLogged, 1);

      final reloaded = await loadState();
      expect(reloaded.challengeStatus, ChallengeStatus.active);
      expect(reloaded.challengeLogged, 1);

      state.stopChallenge();
      expect(state.challengeStatus, ChallengeStatus.none);
      expect((await loadState()).challenge, isNull);
    });

    test('30 өдөр дүүрвэл completed болж, тэмдэг нээгдэнэ', () async {
      final state = await registeredState();
      final today = dateOnly(DateTime.now());
      state.startChallenge();
      for (var i = 0; i < Challenge.length; i++) {
        state.saveEntry(
          date: addDays(today, i),
          mood: MoodType.happy,
          note: '',
          tags: const [],
        );
      }
      expect(state.challengeLogged, Challenge.length);
      expect(state.challengeStatus, ChallengeStatus.completed);
      expect(state.isUnlocked('challenge30'), isTrue);
    });

    test('сорилтын төлөв хэрэглэгч бүрт тусдаа', () async {
      final state = await registeredState();
      state.startChallenge();
      state.logout();
      expect(state.challenge, isNull);

      await state.register(name: 'Бат', email: 'bat@email.com', password: 'secret2');
      expect(state.challengeStatus, ChallengeStatus.none);
      state.logout();
      await state.login('nomin@email.com', 'secret1');
      expect(state.challengeStatus, ChallengeStatus.active);
    });
  });

  group('Үүлэн синк (Cloud Firestore)', () {
    test('тэмдэглэл үүлэнд хадгалагдаж, устгагдана', () async {
      final state = await registeredState();
      final uid = auth.currentUid!;
      final today = dateOnly(DateTime.now());
      state.saveEntry(
        date: today,
        mood: MoodType.calm,
        note: 'үүл',
        tags: const ['work'],
      );
      await settle();
      expect(cloud.data[uid]![dateKey(today)]!['mood'], 'calm');
      expect(cloud.data[uid]![dateKey(today)]!['tags'], ['work']);

      state.deleteEntry(today);
      await settle();
      expect(cloud.data[uid]!.containsKey(dateKey(today)), isFalse);
    });

    test('шинэ утсаар нэвтрэхэд тэмдэглэл үүлнээс сэргэнэ', () async {
      final state = await registeredState();
      final today = dateOnly(DateTime.now());
      state.saveEntry(
        date: today,
        mood: MoodType.joyful,
        note: 'сайхан',
        tags: const [],
      );
      await settle();
      state.logout();

      // Шинэ утас: SQLite, тохиргоо хоосон; Firebase бүртгэл, үүл хэвээр.
      SharedPreferences.setMockInitialValues(<String, Object>{});
      store = MemoryStore();
      final phone2 = await loadState();
      expect(phone2.isLoggedIn, isFalse);
      expect(await phone2.login('nomin@email.com', 'secret1'), isNull);
      await phone2.syncWithCloud();
      expect(phone2.entryFor(today)?.mood, MoodType.joyful);
      expect(phone2.entryFor(today)?.note, 'сайхан');
      // SQLite (энд MemoryStore)-д ч хадгалагдсан
      expect(store.entries.values.single.length, 1);
    });

    test('AI чатын түүх Firestore-д зөвхөн текстээр хадгалагдаж, сэргэнэ', () async {
      final state = await registeredState();
      final uid = auth.currentUid!;
      expect(await state.loadChatHistory(), isEmpty);

      state.saveChatMessage(AiMessage.user('Өнөөдөр ядарлаа'));
      state.saveChatMessage(AiMessage.assistant([
        {'type': 'thinking', 'thinking': 'нууц бодол', 'signature': 'sig'},
        {'type': 'text', 'text': 'Амрах цаг гаргаарай.'},
      ]));
      state.saveChatMessage(AiMessage.user('   ')); // хоосон бол хадгалахгүй
      await settle();

      final rows = cloud.chats[uid]!;
      expect(rows.map((r) => r['role']), ['user', 'assistant']);
      expect(rows.last['text'], 'Амрах цаг гаргаарай.');
      expect(rows.last.keys, unorderedEquals(['role', 'text', 'createdAt']));
      expect((rows.last['createdAt'] as int) > (rows.first['createdAt'] as int), isTrue);

      final loaded = await state.loadChatHistory();
      expect(loaded.map((m) => m.role), ['user', 'assistant']);
      expect(loaded.first.text, 'Өнөөдөр ядарлаа');
      expect(loaded.last.text, 'Амрах цаг гаргаарай.');
      expect(loaded.last.content.single['type'], 'text');

      await state.clearChatHistory();
      expect(cloud.chats[uid], isNull);
      expect(await state.loadChatHistory(), isEmpty);
    });

    test('чатын түүх сүүлийн 50 мессежээр хязгаарлагдана', () async {
      final state = await registeredState();
      for (var i = 0; i < 60; i++) {
        state.saveChatMessage(i.isEven ? AiMessage.user('асуулт $i') : AiMessage.assistant([
          {'type': 'text', 'text': 'хариу $i'},
        ]));
      }
      await settle();
      final loaded = await state.loadChatHistory();
      expect(loaded.length, AppState.chatHistoryLimit);
      expect(loaded.first.text, 'асуулт 10');
      expect(loaded.last.text, 'хариу 59');
    });

    test('«Өгөгдлөө устгах» чатын түүхийг ч устгана, гарсны дараа хадгалахгүй', () async {
      final state = await registeredState();
      final uid = auth.currentUid!;
      state.saveChatMessage(AiMessage.user('сайн уу'));
      await settle();
      expect(cloud.chats[uid], hasLength(1));

      state.clearAllData();
      await settle();
      expect(cloud.chats[uid], isNull);

      state.logout();
      state.saveChatMessage(AiMessage.user('нэвтрээгүй'));
      await settle();
      expect(cloud.chats[uid], isNull);
      expect(await state.loadChatHistory(), isEmpty);
    });
  });

  group('Орчуулга', () {
    test('түлхүүр бүр 2 хэлтэй, хоосон биш', () {
      for (final entry in kStrings.entries) {
        expect(entry.value.length, 2, reason: entry.key);
        for (final text in entry.value) {
          expect(text.trim(), isNotEmpty, reason: entry.key);
        }
      }
    });

    test('орлуулагч ажиллана, хэл бүрээр өөр текст буцаана', () {
      const mn = S('mn');
      const en = S('en');
      expect(mn.f('cal.days', {'n': '5'}), '5 өдөр');
      expect(en.f('cal.days', {'n': '5'}), '5 days');
      expect(mn('nav.home'), isNot(en('nav.home')));
      expect(en('missing.key'), 'missing.key');
    });
    test('шинэ онцлогийн бүх түлхүүр байна', () {
      const mn = S('mn');
      for (final id in achievementIds) {
        expect(kStrings.containsKey('ach.$id'), isTrue, reason: id);
        expect(kStrings.containsKey('ach.$id.d'), isTrue, reason: id);
        expect(mn('ach.$id'), isNot('ach.$id'));
      }
      expect(kStrings.containsKey('notif.badge.title'), isTrue);
      expect(kStrings.containsKey('notif.badge.body'), isTrue);
    });

    test('хэл бүрт орлуулагчид ижил байна', () {
      final token = RegExp(r'\{(\w+)\}');
      for (final entry in kStrings.entries) {
        final sets = [
          for (final text in entry.value)
            token.allMatches(text).map((m) => m.group(1)!).toSet(),
        ];
        expect(sets[1], sets[0], reason: entry.key);
      }
    });
  });

  group('AI туслах', () {
    Future<void> save(AppState state, {MoodType mood = MoodType.happy}) async {
      state.saveEntry(
        date: DateTime.now(),
        mood: mood,
        note: 'тэмдэглэл',
        tags: const ['work'],
      );
      await state.requestMoodFeedback(DateTime.now());
    }

    test('хадгалахад санал авч кэшлээд, дахин ачаалахад үлдэнэ', () async {
      final state = await registeredState();
      await save(state);
      expect(ai.feedbackCalls.length, 1);
      expect(state.aiFeedbackFor(DateTime.now()), 'Сайхан байна!');
      expect(state.aiFeedbackLoading(DateTime.now()), isFalse);
      expect(state.aiFeedbackError(DateTime.now()), isNull);

      final again = await loadState();
      expect(again.aiFeedbackFor(DateTime.now()), 'Сайхан байна!');
    });

    test('дахин хадгалахад хуучин санал арилж, шинээр авна', () async {
      final state = await registeredState();
      await save(state);
      ai.reply = 'Шинэ санал';
      state.saveEntry(
        date: DateTime.now(),
        mood: MoodType.sad,
        note: '',
        tags: const [],
      );
      expect(state.aiFeedbackFor(DateTime.now()), isNull);
      await state.requestMoodFeedback(DateTime.now());
      expect(state.aiFeedbackFor(DateTime.now()), 'Шинэ санал');
    });

    test('устгахад санал устна', () async {
      final state = await registeredState();
      await save(state);
      state.deleteEntry(DateTime.now());
      expect(state.aiFeedbackFor(DateTime.now()), isNull);
      expect((await loadState()).aiFeedbackFor(DateTime.now()), isNull);
    });

    test('алдаа гарвал түлхүүр хадгалж, санал хадгалахгүй', () async {
      final state = await registeredState();
      ai.error = 'ai.err.network';
      await save(state);
      expect(state.aiFeedbackFor(DateTime.now()), isNull);
      expect(state.aiFeedbackError(DateTime.now()), 'ai.err.network');
      ai.error = null;
      await state.requestMoodFeedback(DateTime.now());
      expect(state.aiFeedbackError(DateTime.now()), isNull);
      expect(state.aiFeedbackFor(DateTime.now()), isNotNull);
    });

    test('унтраалттай эсвэл түлхүүргүй үед дуудахгүй', () async {
      final state = await registeredState();
      state.setAiEnabled(false);
      await save(state);
      expect(ai.feedbackCalls, isEmpty);
      expect(state.aiFeedbackFor(DateTime.now()), isNull);
      expect((await loadState()).aiEnabled, isFalse);

      state.setAiEnabled(true);
      ai.available = false;
      await state.requestMoodFeedback(DateTime.now());
      expect(ai.feedbackCalls, isEmpty);
    });
  });
}
