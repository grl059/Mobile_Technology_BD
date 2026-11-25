import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DbHelper {
  static Database? _db;

  static Future<Database> get db async {
    if (_db != null) return _db!;
    final path = join(await getDatabasesPath(), 'registration.db');
    _db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE users(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            email TEXT NOT NULL,
            password TEXT NOT NULL
          )
        ''');
      },
    );
    return _db!;
  }

  static Future<int> insertUser(Map<String, dynamic> user) async {
    final d = await db;
    return d.insert('users', user);
  }

  static Future<List<Map<String, dynamic>>> getUsers() async {
    final d = await db;
    return d.query('users', orderBy: 'id DESC');
  }

  static Future<int> deleteUser(int id) async {
    final d = await db;
    return d.delete('users', where: 'id = ?', whereArgs: [id]);
  }
}
