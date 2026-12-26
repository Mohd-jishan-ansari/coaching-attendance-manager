import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class LocalDatabase {
  LocalDatabase._();
  static final LocalDatabase instance = LocalDatabase._();

  Database? _db;

  static String hashPassword(String password) {
    final bytes = utf8.encode('coaching_salt_v1::$password');
    return sha256.convert(bytes).toString();
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, 'coaching_manager.db');

    _db = await openDatabase(
      fullPath,
      version: 2,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchema(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _upgradeToV2(db);
        }
      },
    );
    return _db!;
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE admins (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        created_at TEXT NOT NULL DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE batches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        timing TEXT NOT NULL,
        monthly_fee REAL NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE students (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NULL,
        parent_name TEXT NOT NULL,
        parent_phone TEXT NOT NULL,
        batch_id INTEGER NOT NULL,
        custom_fee REAL NULL,
        joining_date TEXT NOT NULL,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        FOREIGN KEY (batch_id) REFERENCES batches(id)
          ON UPDATE CASCADE ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE attendance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        date TEXT NOT NULL,
        status TEXT NOT NULL CHECK(status IN ('present','absent','late')),
        FOREIGN KEY (student_id) REFERENCES students(id)
          ON UPDATE CASCADE ON DELETE CASCADE,
        UNIQUE (student_id, date)
      )
    ''');

    await db.execute('''
      CREATE TABLE fees (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        month INTEGER NOT NULL,
        year INTEGER NOT NULL,
        amount REAL NOT NULL,
        status TEXT NOT NULL DEFAULT 'unpaid' CHECK(status IN ('paid','unpaid')),
        paid_date TEXT NULL,
        payment_mode TEXT NULL,
        note TEXT NULL,
        FOREIGN KEY (student_id) REFERENCES students(id)
          ON UPDATE CASCADE ON DELETE CASCADE,
        UNIQUE (student_id, month, year)
      )
    ''');

    await db.execute('''
      CREATE TABLE holidays (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        date TEXT NOT NULL UNIQUE,
        title TEXT NOT NULL,
        description TEXT NULL,
        type TEXT NOT NULL DEFAULT 'holiday' CHECK(type IN ('holiday','exam','event'))
      )
    ''');
  }

  Future<void> _upgradeToV2(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NULL
      )
    ''');

    final cols = await db.rawQuery('PRAGMA table_info(students)');
    final hasCustomFee = cols.any((c) => c['name'] == 'custom_fee');
    if (!hasCustomFee) {
      await db.execute('ALTER TABLE students ADD COLUMN custom_fee REAL NULL');
    }
  }
}
