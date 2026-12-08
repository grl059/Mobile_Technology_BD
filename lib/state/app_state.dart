import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/dates.dart';
import '../core/palette.dart';
import '../models/models.dart';
import 'achievements.dart';
import 'ai_service.dart';
import 'app_db.dart';
import 'auth_backend.dart';
import 'cloud_store.dart';
import 'voice_service.dart';

/// Аппын бүх төлөв. Бүртгэл, тэмдэглэл төхөөрөмж дээрх SQLite-д ([LocalStore]),
/// тохиргоо `shared_preferences`-д хадгалагдана. Тэмдэглэл мөн [CloudStore]
/// (Cloud Firestore, NoSQL)-д синк хийгдэнэ. Нэвтрэлт, нууц үг сэргээх нь
/// [AuthBackend] (Firebase Authentication)-ээр дамжина.
///
/// Алдааны үед `String?` буцаадаг функцууд l10n түлхүүр (жишээ нь
/// `err.emailTaken`) буцаана; амжилттай бол `null`.
class AppState extends ChangeNotifier {
  AppState._(this._prefs, this._db, this._auth, this._cloud, this._ai, this._voice);

  final SharedPreferences _prefs;
  final LocalStore _db;
  final AuthBackend _auth;
  final CloudStore _cloud;
  final AiService _ai;
  final VoiceService _voice;
  static const supportedLanguages = ['mn', 'en'];

  /// userId -> (dateKey -> MoodEntry). Эхлэхэд DB-ээс бүгдийг уншиж санах ойд хадгална.
  final Map<String, Map<String, MoodEntry>> _store = {};

  static Future<AppState> load({
    AuthBackend auth = const FirebaseAuthBackend(),
    CloudStore cloud = const FirestoreCloudStore(),
    LocalStore? store,
    AiService? ai,
    VoiceService? voice,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final db = store ?? await AppDb.open();
    final state = AppState._(prefs, db, auth, cloud, ai ?? createDefaultAiService(),
        voice ?? ElevenLabsVoiceService());

    state._accounts = (await db.loadAccounts())
        .map(UserAccount.tryParse)
        .whereType<UserAccount>()
        .toList();

    final all = await db.loadAllEntries();
    all.forEach((userId, list) {
      final map = state._store.putIfAbsent(userId, () => {});
      for (final json in list) {
        final e = MoodEntry.tryParse(json);
        if (e != null) map[dateKey(e.date)] = e;
      }
    });

    state._restore();
    if (state.user != null) unawaited(state.syncWithCloud());
    return state;
  }

  // ---------------------------------------------------------------- Төлөв

  AppThemeMode themeMode = AppThemeMode.pink;
  bool followSystem = false;
  String language = 'mn';

  List<UserAccount> _accounts = [];
  UserAccount? user;
  Map<String, MoodEntry> _entries = {};
  List<AppNotification> notifications = [];
  ReminderSettings reminder = const ReminderSettings();

  /// Хэрэглэгчийн устгасан мэдэгдлийн id-ууд. Автомат үүсгэлт дахин нэмэхээс сэргийлнэ.
  Set<String> _dismissed = {};

  /// 30 өдрийн сорилт (эхлээгүй бол null).
  Challenge? challenge;

  /// Нээгдсэн тэмдгүүд: id -> нээгдсэн өдөр (`yyyy-MM-dd`).
  Map<String, String> _unlocked = {};

  /// Сонгосон найз ба түүний харагдах хэмжээ.
  CompanionSettings companion = const CompanionSettings();

  bool get isLoggedIn => user != null;

  /// AI-тай (Claude/Gemini) харилцах үйлчилгээ (чат хуудас мөн үүнийг ашиглана).
  AiService get ai => _ai;
  VoiceService get voice => _voice;

  /// Чат нээгдэхэд Firestore-оос уншиж харуулах мессежийн дээд тоо.
  static const int chatHistoryLimit = 50;
  int _lastChatAt = 0;

  /// AI чатын хадгалсан түүх (Cloud Firestore, `users/{uid}/chat`).
  /// Нэвтрээгүй, интернэтгүй эсвэл түүх байхгүй бол хоосон жагсаалт.
  Future<List<AiMessage>> loadChatHistory() async {
    final uid = _auth.currentUid;
    if (uid == null) return const [];
    final rows = await _cloud.fetchChat(uid, limit: chatHistoryLimit);
    if (rows == null) return const [];
    return rows.map(AiMessage.fromStored).whereType<AiMessage>().toList();
  }

  /// Чатын нэг мессежийг Firestore-д нэмнэ. `createdAt` нь дарааллыг хадгалахын
  /// тулд үргэлж өснө (нэг миллисекундэд хоёр мессеж ирсэн ч).
  void saveChatMessage(AiMessage message) {
    final uid = _auth.currentUid;
    if (uid == null || message.text.trim().isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastChatAt = now > _lastChatAt ? now : _lastChatAt + 1;
    unawaited(_cloud.addChatMessage(uid, message.toStored(_lastChatAt)));
  }

  /// Чатын бүх түүхийг Firestore-оос устгана.
  Future<void> clearChatHistory() async {
    final uid = _auth.currentUid;
    if (uid != null) await _cloud.clearChat(uid);
  }

  /// AI туслахын тохиргоо (хэрэглэгч бүрийн). Анхны утга: асаалттай.
  bool aiEnabled = true;

  /// dateKey -> AI санал (хадгалагдана, ихдээ [_aiFeedbackLimit]).
  Map<String, String> _aiFeedback = {};

  /// Түр зуурын төлөв: ачаалж буй өдрүүд ба алдааны түлхүүрүүд.
  final Set<String> _aiLoading = {};
  final Map<String, String> _aiErrors = {};
  static const _aiFeedbackLimit = 60;

  // ------------------------------------------------------------ Сэргээлт

  void _restore() {
    final theme = _prefs.getString('app.theme');
    for (final m in AppThemeMode.values) {
      if (m.name == theme) themeMode = m;
    }
    followSystem = _prefs.getBool('app.followSystem') ?? false;
    final lang = _prefs.getString('app.lang');
    if (lang != null && supportedLanguages.contains(lang)) language = lang;

    final sessionId = _prefs.getString('session');
    for (final a in _accounts) {
      if (a.id == sessionId) user = a;
    }
    if (user != null) _loadUserData();
  }

  List<Map<String, dynamic>> _readList(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {
      // Эвдэрсэн өгөгдлийг алгасна.
    }
    return [];
  }

  String _k(String name) => 'u/${user!.id}/$name';

  void _loadUserData() {
    _entries = _store.putIfAbsent(user!.id, () => {});
    notifications = _readList(_k('notifs'))
        .map(AppNotification.tryParse)
        .whereType<AppNotification>()
        .toList();
    _dismissed = (_prefs.getStringList(_k('dismissed')) ?? <String>[]).toSet();
    final rawReminder = _prefs.getString(_k('reminder'));
    reminder = const ReminderSettings();
    if (rawReminder != null) {
      try {
        final decoded = jsonDecode(rawReminder);
        if (decoded is Map<String, dynamic>) {
          reminder = ReminderSettings.fromJson(decoded);
        }
      } catch (_) {
        // Анхны тохиргоо хэвээр үлдэнэ.
      }
    }
    _loadProgress();
    aiEnabled = _prefs.getBool(_k('aiEnabled')) ?? true;
    _aiFeedback = {
      for (final e in _readMap(_k('aiFeedback')).entries)
        if (e.value is String) e.key: e.value as String,
    };
    _aiLoading.clear();
    _aiErrors.clear();
    refreshNotifications(notify: false);
  }

  Map<String, dynamic> _readMap(String key) {
    final raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {
      // Эвдэрсэн өгөгдлийг алгасна.
    }
    return {};
  }

  void _resetProgress() {
    challenge = null;
    _unlocked = {};
  }

  void _loadProgress() {
    _resetProgress();
    challenge = Challenge.tryParse(_readMap(_k('challenge')));
    companion = CompanionSettings.fromJson(_readMap(_k('companion')));
    _readMap(_k('badges')).forEach((id, value) {
      if (value is String && achievementIds.contains(id)) {
        _unlocked[id] = value;
      }
    });
  }

  // ---------------------------------------------------------- Хадгалалт

  void _saveAccounts() {
    _db.saveAccounts(_accounts.map((a) => a.toJson()).toList());
  }

  void _saveNotifications() {
    _prefs.setString(
      _k('notifs'),
      jsonEncode(notifications.map((n) => n.toJson()).toList()),
    );
  }

  void _saveDismissed() {
    var list = _dismissed.toList();
    if (list.length > 300) list = list.sublist(list.length - 300);
    _dismissed = list.toSet();
    _prefs.setStringList(_k('dismissed'), list);
  }

  void _saveChallenge() {
    final c = challenge;
    if (c == null) {
      _prefs.remove(_k('challenge'));
    } else {
      _prefs.setString(_k('challenge'), jsonEncode(c.toJson()));
    }
  }

  void _saveBadges() {
    _prefs.setString(_k('badges'), jsonEncode(_unlocked));
  }

  void _saveReminder() {
    _prefs.setString(_k('reminder'), jsonEncode(reminder.toJson()));
  }

  // ------------------------------------------------- Төхөөрөмжийн тохиргоо

  void setThemeMode(AppThemeMode mode) {
    themeMode = mode;
    _prefs.setString('app.theme', mode.name);
    notifyListeners();
  }

  void setFollowSystem(bool value) {
    followSystem = value;
    _prefs.setBool('app.followSystem', value);
    notifyListeners();
  }

  void setLanguage(String code) {
    if (!supportedLanguages.contains(code)) return;
    language = code;
    _prefs.setString('app.lang', code);
    notifyListeners();
  }

  // ------------------------------------------------------------- Нэвтрэлт

  static String normalizeEmail(String email) => email.trim().toLowerCase();

  static bool isValidEmail(String email) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());

  static const minPasswordLength = 6;

  String _hash(String salt, String password) {
    return sha256.convert(utf8.encode('$salt:$password')).toString();
  }

  UserAccount? _findByEmail(String normalizedEmail) {
    for (final a in _accounts) {
      if (a.email == normalizedEmail) return a;
    }
    return null;
  }

  /// Firebase-д шинэ бүртгэл үүсгээд, төхөөрөмж дээр профайл нээнэ.
  /// Нууц үгийг Firebase хадгална; апп өөрөө нууц үг хадгалахгүй.
  Future<String?> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final mail = normalizeEmail(email);
    if (_findByEmail(mail) != null) return 'err.emailTaken';
    final result = await _auth.register(
      email: mail,
      password: password,
      displayName: name.trim(),
    );
    if (result.error != null) return result.error;
    final account = UserAccount(
      id: result.uid!,
      name: name.trim(),
      email: mail,
      salt: '',
      hash: '',
    );
    _accounts = [..._accounts, account];
    _saveAccounts();
    _signIn(account, isNew: true);
    return null;
  }

  /// Firebase-ээр нэвтэрнэ. Өөр төхөөрөмж дээр бүртгүүлсэн бол энд шинэ
  /// профайл үүсгэж, тэмдэглэлүүдийг Cloud Firestore-оос татна.
  Future<String?> login(String email, String password) async {
    final mail = normalizeEmail(email);
    final local = _findByEmail(mail);
    var result = await _auth.signIn(email: mail, password: password);

    // Firebase-ээс өмнө зөвхөн энэ төхөөрөмж дээр үүсгэсэн бүртгэл: нууц үг нь
    // таарвал ижил и-мэйл, нууц үгээр Firebase-д бүртгээд нэвтрүүлнэ.
    const notFound = {'err.noAccount', 'err.wrongPassword', 'err.invalidCredential'};
    if (notFound.contains(result.error) &&
        local != null &&
        local.hash.isNotEmpty &&
        local.hash == _hash(local.salt, password)) {
      final migrated = await _auth.register(
        email: mail,
        password: password,
        displayName: local.name,
      );
      if (migrated.error == null) result = migrated;
    }
    if (result.error != null) return result.error;

    var account = local;
    if (account == null) {
      account = UserAccount(
        id: result.uid!,
        name: result.displayName ?? mail.split('@').first,
        email: mail,
        salt: '',
        hash: '',
      );
      _accounts = [..._accounts, account];
      _saveAccounts();
    }
    _signIn(account);
    return null;
  }

  void _signIn(UserAccount account, {bool isNew = false}) {
    user = account;
    _prefs.setString('session', account.id);
    _loadUserData();
    if (isNew) {
      _addNotification(
        AppNotification(id: 'welcome', type: 'welcome', time: DateTime.now()),
      );
    }
    notifyListeners();
    unawaited(syncWithCloud());
  }

  void logout() {
    user = null;
    _entries = {};
    notifications = [];
    _dismissed = {};
    _resetProgress();
    companion = const CompanionSettings();
    reminder = const ReminderSettings();
    _aiFeedback = {};
    _aiLoading.clear();
    _aiErrors.clear();
    _prefs.remove('session');
    _auth.signOut();
    notifyListeners();
  }

  /// Нууц үг мартсан үед: шинэчлэх холбоосыг Firebase и-мэйлээр илгээнэ.
  Future<String?> resetPassword(String email) {
    return _auth.sendPasswordReset(
      normalizeEmail(email),
      languageCode: language,
    );
  }

  /// Нэвтэрсэн хэрэглэгчийн нууц үгийг солино (одоогийн нууц үгээр баталгаажуулна).
  Future<String?> changePassword(String current, String next) async {
    final u = user;
    if (u == null) return 'err.noAccount';
    return _auth.changePassword(email: u.email, current: current, next: next);
  }

  String? updateProfile({
    required String name,
    required String email,
    required int avatar,
  }) {
    final u = user;
    if (u == null) return 'err.noAccount';
    final mail = normalizeEmail(email);
    final other = _findByEmail(mail);
    if (other != null && other.id != u.id) return 'err.emailTaken';
    _replaceAccount(
      u.copyWith(
        name: name.trim(),
        email: mail,
        avatar: avatar,
      ),
    );
    notifyListeners();
    return null;
  }

  void _replaceAccount(UserAccount updated) {
    _accounts = [
      for (final a in _accounts) a.id == updated.id ? updated : a,
    ];
    if (user?.id == updated.id) user = updated;
    _saveAccounts();
  }

  // ------------------------------------------------------ Мэдрэмжийн бүртгэл

  MoodEntry? entryFor(DateTime date) => _entries[dateKey(date)];

  List<MoodEntry> get allEntries => _entries.values.toList();

  /// [start]-аас [end] хүртэлх (хоёулаа орно) бүртгэлүүд, хуучнаас шинэ рүү.
  List<MoodEntry> entriesInRange(DateTime start, DateTime end) {
    final s = dateOnly(start);
    final e = dateOnly(end);
    final list = _entries.values
        .where((x) => !x.date.isBefore(s) && !x.date.isAfter(e))
        .toList();
    list.sort((a, b) => a.date.compareTo(b.date));
    return list;
  }

  /// Бүртгэлийг хадгална. Энэ үед шинээр нээгдсэн тэмдгүүдийн id-г буцаана.
  List<String> saveEntry({
    required DateTime date,
    required MoodType mood,
    required String note,
    required List<String> tags,
  }) {
    final before = _unlocked.keys.toSet();
    final d = dateOnly(date);
    final entry = MoodEntry(
      date: d,
      mood: mood,
      note: note.trim(),
      tags: List<String>.of(tags),
      updatedAt: DateTime.now(),
    );
    _entries[dateKey(d)] = entry;
    _db.upsertEntry(user!.id, dateKey(d), entry.toJson());
    final uid = _auth.currentUid;
    if (uid != null) _cloud.upsertEntry(uid, dateKey(d), entry.toJson());
    _aiFeedback.remove(dateKey(d)); // Засагдсан бол хуучин санал хүчингүй
    _aiErrors.remove(dateKey(d));
    _aiLoading.remove(dateKey(d));
    _saveAiFeedback();
    refreshNotifications(notify: false);
    notifyListeners();
    return _unlocked.keys.where((id) => !before.contains(id)).toList();
  }

  void deleteEntry(DateTime date) {
    _entries.remove(dateKey(date));
    _db.deleteEntry(user!.id, dateKey(date));
    final uid = _auth.currentUid;
    if (uid != null) _cloud.deleteEntry(uid, dateKey(date));
    _aiFeedback.remove(dateKey(date));
    _aiErrors.remove(dateKey(date));
    _aiLoading.remove(dateKey(date));
    _saveAiFeedback();
    refreshNotifications(notify: false);
    notifyListeners();
  }

  /// Өнөөдрөөс (өнөөдөр тэмдэглээгүй бол өчигдрөөс) эхлэн дараалсан өдрийн тоо.
  int get streak {
    var day = dateOnly(DateTime.now());
    if (!_entries.containsKey(dateKey(day))) day = addDays(day, -1);
    var count = 0;
    while (_entries.containsKey(dateKey(day))) {
      count++;
      day = addDays(day, -1);
    }
    return count;
  }

  static double? averageScore(Iterable<MoodEntry> entries) {
    var total = 0;
    var count = 0;
    for (final e in entries) {
      total += e.mood.score;
      count++;
    }
    return count == 0 ? null : total / count;
  }

  void clearAllData() {
    if (user == null) return;
    _entries.clear(); // `= {}` биш, _store-той холбоо тасрахгүй
    _db.deleteAllEntries(user!.id);
    final uid = _auth.currentUid;
    if (uid != null) {
      _cloud.deleteAllEntries(uid);
      _cloud.clearChat(uid);
    }
    notifications = [];
    _dismissed = {};
    _resetProgress();
    _prefs.remove(_k('challenge'));
    _prefs.remove(_k('badges'));
    _aiFeedback = {};
    _aiErrors.clear();
    _prefs.remove(_k('aiFeedback'));
    _saveNotifications();
    _saveDismissed();
    refreshNotifications(notify: false);
    notifyListeners();
  }

  // ------------------------------------------------------ Үүлэн синк (NoSQL)

  /// Төхөөрөмж дээрх (SQLite) ба Cloud Firestore дахь тэмдэглэлийг нэгтгэнэ.
  /// Нэг өдөр хоёуланд байвал `updated` хугацаа нь шинэ нь үлдэнэ. Үүлэнд
  /// байхгүй эсвэл хуучин байгаа тэмдэглэлийг үүл рүү илгээнэ. Нэвтрэх бүрт,
  /// апп нээгдэх үед автоматаар дуудагдана. Интернэтгүй бол юу ч хийхгүй.
  Future<void> syncWithCloud() async {
    final u = user;
    final uid = _auth.currentUid;
    if (u == null || uid == null) return;
    final remote = await _cloud.fetchEntries(uid);
    if (remote == null || user?.id != u.id) return;

    final local = _store.putIfAbsent(u.id, () => {});
    var changed = false;
    remote.forEach((key, json) {
      final e = MoodEntry.tryParse(json);
      if (e == null) return;
      final mine = local[key];
      if (mine == null || e.updatedAt.isAfter(mine.updatedAt)) {
        local[key] = e;
        _db.upsertEntry(u.id, key, e.toJson());
        changed = true;
      }
    });
    for (final entry in local.entries) {
      final theirs = remote[entry.key];
      final theirTime = theirs == null ? null : MoodEntry.tryParse(theirs)?.updatedAt;
      if (theirTime == null || entry.value.updatedAt.isAfter(theirTime)) {
        _cloud.upsertEntry(uid, entry.key, entry.value.toJson());
      }
    }
    if (changed) {
      refreshNotifications(notify: false);
      notifyListeners();
    }
  }

  // ----------------------------------------------------------- Амжилт, сорилт

  /// Бүх тэмдгийн одоогийн явц.
  List<AchievementStatus> get achievements => computeAchievements(
        entries: _entries.values,
        challengeLogged: challengeLogged,
      );

  /// Нээгдсэн тэмдгийн тоо.
  int get unlockedCount => _unlocked.length;

  /// Тэмдэг нээгдсэн өдөр (нээгдээгүй бол null).
  DateTime? unlockedOn(String id) => parseDateKey(_unlocked[id]);

  /// Тэмдэг нээгдсэн эсэх. Нэг удаа нээгдвэл бүртгэл устгасан ч хэвээр үлдэнэ.
  bool isUnlocked(String id) => _unlocked.containsKey(id);

  /// Шинээр биелсэн тэмдгүүдийг нээж, мэдэгдэл үүсгэнэ. Нээсэн id-нуудыг буцаана.
  List<String> _syncAchievements() {
    if (user == null) return const [];
    final fresh = <String>[];
    final today = dateKey(DateTime.now());
    for (final a in achievements) {
      if (a.achieved && !_unlocked.containsKey(a.id)) {
        _unlocked[a.id] = today;
        fresh.add(a.id);
      }
    }
    if (fresh.isEmpty) return fresh;
    _saveBadges();
    final now = DateTime.now();
    for (final id in fresh) {
      _addNotification(
        AppNotification(
          id: 'badge-$id',
          type: 'badge',
          time: now,
          args: {'badge': id},
        ),
      );
    }
    return fresh;
  }

  /// Сорилтод тэмдэглэсэн өдрийн тоо.
  int get challengeLogged {
    final c = challenge;
    if (c == null) return 0;
    return entriesInRange(c.start, c.end).length;
  }

  ChallengeStatus get challengeStatus {
    final c = challenge;
    if (c == null) return ChallengeStatus.none;
    if (challengeLogged >= Challenge.length) return ChallengeStatus.completed;
    if (dateOnly(DateTime.now()).isAfter(c.end)) return ChallengeStatus.ended;
    return ChallengeStatus.active;
  }

  /// Сорилтын одоогийн өдөр (1-30).
  int get challengeDay {
    final c = challenge;
    if (c == null) return 0;
    final day = daysBetween(c.start, DateTime.now()) + 1;
    return day.clamp(1, Challenge.length).toInt();
  }

  /// Шинэ сорилтыг өнөөдрөөс эхлүүлнэ (өмнөхийг сольно).
  void startChallenge() {
    if (user == null) return;
    challenge = Challenge(start: dateOnly(DateTime.now()));
    _saveChallenge();
    refreshNotifications(notify: false);
    notifyListeners();
  }

  void stopChallenge() {
    if (user == null) return;
    challenge = null;
    _saveChallenge();
    notifyListeners();
  }

  /// Найзын дүр, хэмжээг хадгална.
  void setCompanion(CompanionSettings value) {
    if (user == null) return;
    companion = value;
    _prefs.setString(_k('companion'), jsonEncode(value.toJson()));
    notifyListeners();
  }

  // ---------------------------------------------------------- AI туслах

  /// AI-ийн UI харагдах эсэх: хэрэглэгч асаасан ба түлхүүр тохируулагдсан.
  bool get aiActive => aiEnabled && _ai.isAvailable;

  void setAiEnabled(bool value) {
    if (user == null) return;
    aiEnabled = value;
    _prefs.setBool(_k('aiEnabled'), value);
    notifyListeners();
  }

  String? aiFeedbackFor(DateTime date) => _aiFeedback[dateKey(date)];

  bool aiFeedbackLoading(DateTime date) => _aiLoading.contains(dateKey(date));

  /// Сүүлийн оролдлогын алдааны l10n түлхүүр (`ai.err.*`), байхгүй бол null.
  String? aiFeedbackError(DateTime date) => _aiErrors[dateKey(date)];

  void _saveAiFeedback() {
    if (user == null) return;
    if (_aiFeedback.length > _aiFeedbackLimit) {
      final keys = _aiFeedback.keys.toList()..sort();
      for (final k in keys.take(_aiFeedback.length - _aiFeedbackLimit)) {
        _aiFeedback.remove(k);
      }
    }
    _prefs.setString(_k('aiFeedback'), jsonEncode(_aiFeedback));
  }

  /// [date]-ийн бүртгэлд AI санал авна (дахин оролдох үед ч дуудна).
  /// Идэвхгүй, түлхүүргүй, бүртгэлгүй бол юу ч хийхгүй. Алдаа шидэхгүй.
  Future<void> requestMoodFeedback(DateTime date) async {
    final u = user;
    final entry = entryFor(date);
    if (u == null || entry == null || !aiActive) return;
    final key = dateKey(date);
    _aiLoading.add(key);
    _aiErrors.remove(key);
    notifyListeners();

    final recent = entriesInRange(addDays(entry.date, -7), entry.date)
        .where((e) => !sameDay(e.date, entry.date))
        .toList();
    final reply = await _ai.moodFeedback(
      entry: entry,
      recent: recent.length > 7 ? recent.sublist(recent.length - 7) : recent,
      language: language,
      userName: u.firstName,
    );
    // Хариу ирэхэд хэрэглэгч солигдсон, бүртгэл засагдсан/устсан бол хаяна
    // (засагдсан бол шинэ хүсэлт ачааллын төлөвийг өөрөө эзэмшинэ).
    if (user?.id != u.id || !identical(entryFor(date), entry)) return;
    _aiLoading.remove(key);
    if (reply.ok) {
      _aiFeedback[key] = reply.text!;
      _saveAiFeedback();
    } else {
      _aiErrors[key] = reply.error!;
    }
    notifyListeners();
  }

  // ------------------------------------------------------------- Сануулга

  void setReminder(ReminderSettings value) {
    if (user == null) return;
    reminder = value;
    _saveReminder();
    refreshNotifications(notify: false);
    notifyListeners();
  }

  // ------------------------------------------------------------- Мэдэгдэл

  int get unreadCount => notifications.where((n) => !n.read).length;

  bool _addNotification(AppNotification n) {
    if (notifications.any((x) => x.id == n.id)) return false;
    notifications = [n, ...notifications];
    _sortAndTrimNotifications();
    _saveNotifications();
    return true;
  }

  void _sortAndTrimNotifications() {
    notifications.sort((a, b) => b.time.compareTo(a.time));
    if (notifications.length > 60) {
      notifications = notifications.sublist(0, 60);
    }
  }

  /// Мэдэгдлүүдийг одоогийн төлөвт тулгуурлан шинэчилнэ: өдрийн сануулга,
  /// дараалал (streak)-ын шагнал, өмнөх долоо хоногийн дүгнэлт.
  /// Апп нээгдэх, сэргэх, бүртгэл өөрчлөгдөх бүрт дуудагдана.
  void refreshNotifications({bool notify = true}) {
    if (user == null) return;
    final now = DateTime.now();
    final today = dateOnly(now);
    final todayKey = dateKey(today);
    var changed = false;

    // 0. Шинэ тэмдэг нээгдсэн эсэх
    if (_syncAchievements().isNotEmpty) changed = true;

    void add(AppNotification n) {
      if (_dismissed.contains(n.id)) return;
      if (notifications.any((x) => x.id == n.id)) return;
      notifications = [n, ...notifications];
      changed = true;
    }

    // 1. Өдрийн сануулга
    final reminderId = 'reminder-$todayKey';
    if (_entries.containsKey(todayKey)) {
      final before = notifications.length;
      notifications.removeWhere((n) => n.id == reminderId);
      if (notifications.length != before) changed = true;
    } else if (reminder.enabled &&
        reminder.days.contains(now.weekday - 1) &&
        now.hour >= reminder.hour) {
      add(
        AppNotification(
          id: reminderId,
          type: 'reminder',
          time: DateTime(today.year, today.month, today.day, reminder.hour),
        ),
      );
    }

    // 2. Дарааллын шагнал (хамгийн өндөр хүрсэн босго)
    final current = streak;
    int? milestone;
    for (final m in const [3, 7, 14, 30, 60, 100]) {
      if (current >= m) milestone = m;
    }
    if (milestone != null) {
      final lastDay =
          _entries.containsKey(todayKey) ? today : addDays(today, -1);
      final firstDay = addDays(lastDay, -(current - 1));
      add(
        AppNotification(
          id: 'streak-$milestone-${dateKey(firstDay)}',
          type: 'streak',
          time: now,
          args: {'n': '$milestone'},
        ),
      );
    }

    // 3. Өмнөх долоо хоногийн дүгнэлт
    final thisMonday = startOfWeek(today);
    final prevMonday = addDays(thisMonday, -7);
    final prevWeek = entriesInRange(prevMonday, addDays(thisMonday, -1));
    final avg = averageScore(prevWeek);
    if (prevWeek.length >= 2 && avg != null) {
      add(
        AppNotification(
          id: 'weekly-${dateKey(thisMonday)}',
          type: 'weekly',
          time: now,
          args: {
            'n': '${prevWeek.length}',
            'mood': MoodTypeX.fromScore(avg).name,
          },
        ),
      );
    }

    if (changed) {
      _sortAndTrimNotifications();
      _saveNotifications();
      if (notify) notifyListeners();
    }
  }

  void markRead(String id) {
    var changed = false;
    for (final n in notifications) {
      if (n.id == id && !n.read) {
        n.read = true;
        changed = true;
      }
    }
    if (changed) {
      _saveNotifications();
      notifyListeners();
    }
  }

  void markAllRead() {
    for (final n in notifications) {
      n.read = true;
    }
    _saveNotifications();
    notifyListeners();
  }

  void removeNotification(String id) {
    notifications = notifications.where((n) => n.id != id).toList();
    _dismissed.add(id);
    _saveDismissed();
    _saveNotifications();
    notifyListeners();
  }

  void clearNotifications() {
    _dismissed.addAll(notifications.map((n) => n.id));
    notifications = [];
    _saveDismissed();
    _saveNotifications();
    notifyListeners();
  }

  // ----------------------------------------------------------- Санал хүсэлт

  void addFeedback(String text) {
    if (user == null) return;
    final list = _readList(_k('feedback'));
    list.add({
      'text': text.trim(),
      'time': DateTime.now().millisecondsSinceEpoch,
    });
    _prefs.setString(_k('feedback'), jsonEncode(list));
  }
}
