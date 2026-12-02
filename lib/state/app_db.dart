import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Төхөөрөмж дээрх хадгалалт. AppState зөвхөн энэ интерфэйсийг мэддэг тул
/// тестэд санах ойн (in-memory) хувилбар өгч болно.
abstract class LocalStore {
  Future<List<Map<String, dynamic>>> loadAccounts();
  Future<void> saveAccounts(List<Map<String, dynamic>> accounts);

  /// userId -> тэмдэглэлүүдийн json жагсаалт.
  Future<Map<String, List<Map<String, dynamic>>>> loadAllEntries();
  Future<void> upsertEntry(String userId, String date, Map<String, dynamic> json);
  Future<void> deleteEntry(String userId, String date);
  Future<void> deleteAllEntries(String userId);
}

/// SQLite (`mindful.db`): `accounts` ба `entries` хүснэгт.
class AppDb implements LocalStore {
  AppDb._(this._db);
  final Database _db;

  static Future<AppDb> open() async {
    final db = await openDatabase(
      p.join(await getDatabasesPath(), 'mindful.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE accounts(
            id TEXT PRIMARY KEY,
            email TEXT NOT NULL UNIQUE,
            json TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE entries(
            user_id TEXT NOT NULL,
            date TEXT NOT NULL,
            json TEXT NOT NULL,
            PRIMARY KEY (user_id, date)
          )
        ''');
      },
    );
    return AppDb._(db);
  }

  // ---- accounts
  @override
  Future<List<Map<String, dynamic>>> loadAccounts() async {
    final rows = await _db.query('accounts');
    return rows
        .map((r) => jsonDecode(r['json'] as String) as Map<String, dynamic>)
        .toList();
  }

  @override
  Future<void> saveAccounts(List<Map<String, dynamic>> accounts) async {
    final batch = _db.batch();
    for (final a in accounts) {
      batch.insert(
        'accounts',
        {'id': a['id'], 'email': a['email'], 'json': jsonEncode(a)},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  // ---- entries
  @override
  Future<Map<String, List<Map<String, dynamic>>>> loadAllEntries() async {
    final rows = await _db.query('entries');
    final out = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      out
          .putIfAbsent(r['user_id'] as String, () => [])
          .add(jsonDecode(r['json'] as String) as Map<String, dynamic>);
    }
    return out;
  }

  @override
  Future<void> upsertEntry(
      String userId, String date, Map<String, dynamic> json) {
    return _db.insert(
      'entries',
      {'user_id': userId, 'date': date, 'json': jsonEncode(json)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> deleteEntry(String userId, String date) => _db.delete(
        'entries',
        where: 'user_id = ? AND date = ?',
        whereArgs: [userId, date],
      );

  @override
  Future<void> deleteAllEntries(String userId) =>
      _db.delete('entries', where: 'user_id = ?', whereArgs: [userId]);
}
