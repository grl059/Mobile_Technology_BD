import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mood_tracker/app.dart';
import 'package:mood_tracker/core/l10n.dart';
import 'package:mood_tracker/models/models.dart';
import 'package:mood_tracker/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';

const S mn = S('mn');

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<AppState> startRegistered(
  WidgetTester tester, {
  FakeAiService? ai,
  FakeVoiceService? voice,
}) async {
  tester.view.physicalSize = const Size(1080, 2800);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(<String, Object>{});
  final state = (await tester.runAsync(
    () => AppState.load(
      auth: FakeAuthBackend(),
      store: MemoryStore(),
      cloud: FakeCloudStore(),
      ai: ai ?? FakeAiService(),
      voice: voice ?? FakeVoiceService(),
    ),
  ))!;
  await tester.pumpWidget(MindfulApp(state: state));
  await tester.pumpAndSettle();

  await tapVisible(tester, find.byKey(const Key('tab_register')));
  await tester.enterText(find.byKey(const Key('auth_name')), 'Номин Эрдэнэ');
  await tester.enterText(find.byKey(const Key('auth_email')), 'nomin@email.com');
  await tester.enterText(find.byKey(const Key('auth_password')), 'secret1');
  await tapVisible(tester, find.text(mn('auth.terms')));
  await tapVisible(tester, find.byKey(const Key('auth_submit')));
  expect(find.text('Сайн уу, Номин'), findsOneWidget);
  return state;
}

void main() {
  testWidgets('амжилтын хуудас: сорилт эхлүүлж, зогсооно', (tester) async {
    final state = await startRegistered(tester);

    await tapVisible(tester, find.byKey(const Key('home_achievements')));
    expect(find.text(mn('chal.title')), findsOneWidget);
    expect(state.challengeStatus, ChallengeStatus.none);

    await tapVisible(tester, find.byKey(const Key('challenge_start')));
    expect(state.challengeStatus, ChallengeStatus.active);
    expect(find.byKey(const Key('challenge_stop')), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('challenge_stop')));
    await tapVisible(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(mn('chal.stop')),
      ),
    );
    expect(state.challengeStatus, ChallengeStatus.none);
    expect(find.byKey(const Key('challenge_start')), findsOneWidget);
  });

  testWidgets('мэдрэмж хадгалахад тэмдэг нээгдэж, мэдэгдэл ирнэ', (tester) async {
    final state = await startRegistered(tester);

    await tapVisible(tester, find.byKey(const Key('home_add_mood')));
    await tapVisible(tester, find.text(mn('mood.happy')));
    await tapVisible(tester, find.byKey(const Key('mood_save')));

    expect(state.isUnlocked('first'), isTrue);
    expect(state.notifications.any((n) => n.type == 'badge'), isTrue);
  });

  testWidgets('сөрөг мэдрэмж хадгалахад AI чат нээгдэж, тэмдэглэлд хариулна', (tester) async {
    final ai = FakeAiService(reply: 'Би сонсож байна');
    await startRegistered(tester, ai: ai, voice: FakeVoiceService(available: false));

    await tapVisible(tester, find.byKey(const Key('home_add_mood')));
    await tapVisible(tester, find.text(mn('mood.sad')));
    await tester.enterText(find.byType(TextField), 'Шалгалт муу өгсөн');
    await tapVisible(tester, find.byKey(const Key('mood_save')));

    expect(find.text(mn('chat.title')), findsOneWidget);
    expect(ai.chatCalls.length, 1);
    final first = ai.chatCalls.single.first;
    expect(first.isUser, isTrue);
    expect(first.text, contains('Шалгалт муу өгсөн'));
    expect(find.text('Би сонсож байна'), findsOneWidget);
    expect(find.byKey(const Key('tip_later')), findsNothing);
    expect(find.byKey(const Key('home_breathing_tip')), findsNothing);
  });

  testWidgets('эерэг мэдрэмж хадгалахад чат нээгдэхгүй', (tester) async {
    final ai = FakeAiService();
    await startRegistered(tester, ai: ai);

    await tapVisible(tester, find.byKey(const Key('home_add_mood')));
    await tapVisible(tester, find.text(mn('mood.happy')));
    await tapVisible(tester, find.byKey(const Key('mood_save')));

    expect(find.text(mn('chat.title')), findsNothing);
    expect(ai.chatCalls, isEmpty);
  });

  testWidgets('AI боломжгүй үед сөрөг мэдрэмж: чат ч, зөвлөмж ч гарахгүй', (tester) async {
    final ai = FakeAiService(available: false);
    final state = await startRegistered(tester, ai: ai);

    await tapVisible(tester, find.byKey(const Key('home_add_mood')));
    await tapVisible(tester, find.text(mn('mood.sad')));
    await tapVisible(tester, find.byKey(const Key('mood_save')));

    expect(state.entryFor(DateTime.now())?.mood, MoodType.sad);
    expect(find.text(mn('chat.title')), findsNothing);
    expect(find.byKey(const Key('tip_later')), findsNothing);
    expect(ai.chatCalls, isEmpty);
  });

  testWidgets('нүүрийн чат товч зөвхөн AI боломжтой үед харагдаж, чат нээнэ', (tester) async {
    await startRegistered(tester, ai: FakeAiService(available: false));
    expect(find.byKey(const Key('home_ai_chat')), findsNothing);
  });

  testWidgets('чат товч дарахад чат нээгдэж, мессеж илгээнэ', (tester) async {
    final ai = FakeAiService(reply: 'Би сонсож байна');
    await startRegistered(tester, ai: ai, voice: FakeVoiceService(available: false));
    expect(find.byKey(const Key('home_ai_chat')), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('home_ai_chat')));
    expect(find.text(mn('chat.title')), findsOneWidget);
    expect(find.byKey(const Key('chat_mic')), findsNothing);

    await tester.enterText(find.byKey(const Key('chat_input')), 'Сайн уу');
    await tapVisible(tester, find.byKey(const Key('chat_send')));
    expect(find.text('Сайн уу'), findsOneWidget);
    expect(find.text('Би сонсож байна'), findsOneWidget);
    expect(ai.chatCalls.length, 1);
  });

  testWidgets('чатад алдаа гарвал зөөлөн бөмбөлөг, дахин оролдох', (tester) async {
    final ai = FakeAiService(error: 'ai.err.network');
    await startRegistered(tester, ai: ai);
    await tapVisible(tester, find.byKey(const Key('home_ai_chat')));
    expect(find.byKey(const Key('chat_mic')), findsOneWidget);
    expect(find.byKey(const Key('chat_speaker')), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('chat_sug_1')));
    expect(find.text(mn('ai.err.network')), findsOneWidget);
    ai.error = null;
    await tapVisible(tester, find.byKey(const Key('chat_retry')));
    expect(find.text(ai.reply), findsOneWidget);
  });
}
