import 'package:mood_tracker/state/app_db.dart';
import 'package:mood_tracker/state/auth_backend.dart';
import 'package:mood_tracker/state/cloud_store.dart';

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
}
