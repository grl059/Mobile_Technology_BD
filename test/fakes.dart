import 'dart:typed_data';

import 'package:mood_tracker/models/models.dart';
import 'package:mood_tracker/state/ai_service.dart';
import 'package:mood_tracker/state/app_db.dart';
import 'package:mood_tracker/state/auth_backend.dart';
import 'package:mood_tracker/state/cloud_store.dart';
import 'package:mood_tracker/state/voice_service.dart';

/// Firebase Authentication-ийн оронд санах ойд ажиллах хуурамч хувилбар.
class FakeAuthBackend extends AuthBackend {
  FakeAuthBackend();

  final Map<String, String> _passwords = {};
  final Map<String, String> _uids = {};
  final Map<String, String> _names = {};
  String? _current;
  int _next = 0;

  @override
  String? get currentUid => _current;

  @override
  Future<AuthResult> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    if (_passwords.containsKey(email)) {
      return const AuthResult.fail('err.emailTaken');
    }
    if (password.length < 6) return const AuthResult.fail('err.passwordShort');
    final uid = 'uid${_next++}';
    _passwords[email] = password;
    _uids[email] = uid;
    _names[email] = displayName;
    _current = uid;
    return AuthResult.ok(uid, displayName: displayName);
  }

  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
  }) async {
    final saved = _passwords[email];
    if (saved == null) return const AuthResult.fail('err.noAccount');
    if (saved != password) return const AuthResult.fail('err.wrongPassword');
    _current = _uids[email];
    return AuthResult.ok(_uids[email]!, displayName: _names[email]);
  }

  @override
  Future<String?> sendPasswordReset(String email, {String? languageCode}) async {
    return _passwords.containsKey(email) ? null : 'err.noAccount';
  }

  @override
  Future<String?> changePassword({
    required String email,
    required String current,
    required String next,
  }) async {
    if (_passwords[email] != current) return 'err.wrongPassword';
    _passwords[email] = next;
    return null;
  }

  @override
  Future<void> signOut() async {
    _current = null;
  }
}

/// SQLite-ийн оронд санах ойд хадгалах хувилбар (тестэд төхөөрөмж хэрэггүй).
class MemoryStore implements LocalStore {
  final Map<String, Map<String, dynamic>> accounts = {};

  /// userId -> огноо -> json
  final Map<String, Map<String, Map<String, dynamic>>> entries = {};

  @override
  Future<List<Map<String, dynamic>>> loadAccounts() async =>
      [for (final a in accounts.values) Map<String, dynamic>.of(a)];

  @override
  Future<void> saveAccounts(List<Map<String, dynamic>> list) async {
    for (final a in list) {
      accounts[a['id'] as String] = Map<String, dynamic>.of(a);
    }
  }

  @override
  Future<Map<String, List<Map<String, dynamic>>>> loadAllEntries() async => {
        for (final user in entries.entries)
          user.key: [
            for (final json in user.value.values) Map<String, dynamic>.of(json),
          ],
      };

  @override
  Future<void> upsertEntry(
    String userId,
    String date,
    Map<String, dynamic> json,
  ) async {
    entries.putIfAbsent(userId, () => {})[date] = Map<String, dynamic>.of(json);
  }

  @override
  Future<void> deleteEntry(String userId, String date) async {
    entries[userId]?.remove(date);
  }

  @override
  Future<void> deleteAllEntries(String userId) async {
    entries.remove(userId);
  }
}

/// Cloud Firestore-ийн оронд санах ойд хадгалах хувилбар.
class FakeCloudStore extends CloudStore {
  FakeCloudStore();

  /// uid -> огноо -> json (Firestore дахь `users/{uid}/entries/{date}`).
  final Map<String, Map<String, Map<String, dynamic>>> data = {};

  @override
  Future<Map<String, Map<String, dynamic>>?> fetchEntries(String uid) async => {
        for (final e in (data[uid] ?? const <String, Map<String, dynamic>>{}).entries)
          e.key: Map<String, dynamic>.of(e.value),
      };

  @override
  Future<void> upsertEntry(
    String uid,
    String date,
    Map<String, dynamic> json,
  ) async {
    data.putIfAbsent(uid, () => {})[date] = Map<String, dynamic>.of(json);
  }

  @override
  Future<void> deleteEntry(String uid, String date) async {
    data[uid]?.remove(date);
  }

  @override
  Future<void> deleteAllEntries(String uid) async {
    data.remove(uid);
  }

  /// uid -> чатын мессежүүд (Firestore дахь `users/{uid}/chat`).
  final Map<String, List<Map<String, dynamic>>> chats = {};

  @override
  Future<List<Map<String, dynamic>>?> fetchChat(String uid, {required int limit}) async {
    final all = [...(chats[uid] ?? const <Map<String, dynamic>>[])]
      ..sort((a, b) => (a['createdAt'] as int).compareTo(b['createdAt'] as int));
    final from = all.length > limit ? all.length - limit : 0;
    return [for (final m in all.sublist(from)) Map<String, dynamic>.of(m)];
  }

  @override
  Future<void> addChatMessage(String uid, Map<String, dynamic> json) async {
    chats.putIfAbsent(uid, () => []).add(Map<String, dynamic>.of(json));
  }

  @override
  Future<void> clearChat(String uid) async {
    chats.remove(uid);
  }
}

/// AI (Claude, Gemini)-ийн оронд тогтмол хариу өгөх хуурамч хувилбар (дуудлагыг тэмдэглэнэ).
class FakeAiService extends AiService {
  FakeAiService({this.available = true, this.reply = 'Сайхан байна!', this.error});

  bool available;
  String reply;

  /// Тохируулбал алдаатай хариу өгнө (жишээ нь `ai.err.network`).
  String? error;

  final List<MoodEntry> feedbackCalls = [];
  final List<List<AiMessage>> chatCalls = [];

  @override
  bool get isAvailable => available;

  @override
  Future<AiReply> moodFeedback({
    required MoodEntry entry,
    required List<MoodEntry> recent,
    required String language,
    String? userName,
  }) async {
    feedbackCalls.add(entry);
    if (error != null) return AiReply.fail(error);
    return AiReply.ok(reply, [
      {'type': 'text', 'text': reply},
    ]);
  }

  @override
  Future<AiReply> chat({
    required List<AiMessage> history,
    required String context,
    required String language,
  }) async {
    chatCalls.add(List.of(history));
    if (error != null) return AiReply.fail(error);
    return AiReply.ok(reply, [
      {'type': 'text', 'text': reply},
    ]);
  }
}

/// ElevenLabs-ийн оронд тогтмол хариу өгөх хуурамч хувилбар (дуудлагыг тэмдэглэнэ).
class FakeVoiceService extends VoiceService {
  FakeVoiceService({
    this.available = true,
    this.transcript = 'Өнөөдөр хэцүү байлаа',
    this.transcribeError,
    this.synthError,
  });

  bool available;
  String transcript;
  String? transcribeError;
  String? synthError;

  final List<String> transcribeCalls = [];
  final List<String> synthCalls = [];

  @override
  bool get isAvailable => available;

  @override
  Future<VoiceResult<String>> transcribe(
    String audioFilePath, {
    required String language,
  }) async {
    transcribeCalls.add(audioFilePath);
    if (transcribeError != null) return VoiceResult.fail(transcribeError);
    return VoiceResult.ok(transcript);
  }

  @override
  Future<VoiceResult<Uint8List>> synthesize(
    String text, {
    required String language,
  }) async {
    synthCalls.add(text);
    if (synthError != null) return VoiceResult.fail(synthError);
    return VoiceResult.ok(Uint8List.fromList([1, 2, 3]));
  }
}
