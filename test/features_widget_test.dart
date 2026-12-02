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

Future<AppState> startRegistered(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2800);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues(<String, Object>{});
  final state = (await tester.runAsync(
    () => AppState.load(
      auth: FakeAuthBackend(),
      store: MemoryStore(),
      cloud: FakeCloudStore(),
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

  testWidgets('сөрөг мэдрэмж хадгалахад амьсгалын зөвлөмж гарна', (tester) async {
    await startRegistered(tester);

    await tapVisible(tester, find.byKey(const Key('home_add_mood')));
    await tapVisible(tester, find.text(mn('mood.sad')));
    await tapVisible(tester, find.byKey(const Key('mood_save')));

    expect(find.byKey(const Key('tip_later')), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('tip_later')));
    expect(find.byKey(const Key('home_breathing_tip')), findsOneWidget);
    expect(find.byKey(const Key('home_breathing')), findsNothing);
  });
}
