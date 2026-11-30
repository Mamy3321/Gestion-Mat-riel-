import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'database_migrations.dart';

class AppDatabase {
  AppDatabase._();

  static final AppDatabase instance = AppDatabase._();
  static const String _databaseName = 'gestion_materiel.db';
  static const int _databaseVersion = 2;

  Database? _database;

  Future<Database> get database async {
    if (_database != null) { return _database!;}

    _database = await _openDatabase();

    return _database!;
  }

  Future<Database> _openDatabase() async {
    final databasesPath = await getDatabasesPath();

    final path = join( databasesPath, _databaseName);

    return openDatabase(
      path,
      version: _databaseVersion,
      onCreate: (db, version) async {
        await DatabaseMigrations.onCreate(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await DatabaseMigrations.onUpgrade(
          db,
          oldVersion,
          newVersion,
        );
      },
    );
  }

  // ============================================================
  // CLOSE DATABASE
  // ============================================================

  Future<void> close() async {
    if (_database != null) {
      await _database!.close();

      _database = null;
    }
  }

  // ============================================================
  // DELETE DATABASE
  // ============================================================

  Future<void> deleteDatabase() async {
    await close();

    final databasesPath = await getDatabasesPath();

    final path = join(
      databasesPath,
      _databaseName,
    );

    await databaseFactory.deleteDatabase(path);
  }

  // ============================================================
  // QUERY
  // ============================================================

  Future<List<Map<String, dynamic>>> query(
    String table, {
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) async {
    final db = await database;

    return db.query(
      table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
      limit: limit,
    );
  }

  // ============================================================
  // INSERT
  // ============================================================

  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final db = await database;

    return db.insert(
      table,
      values,
      conflictAlgorithm:
          conflictAlgorithm ??
          ConflictAlgorithm.abort,
    );
  }

  // ============================================================
  // UPDATE
  // ============================================================

  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    final db = await database;

    return db.update(
      table,
      values,
      where: where,
      whereArgs: whereArgs,
    );
  }

  // ============================================================
  // DELETE
  // ============================================================

  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    final db = await database;

    return db.delete(
      table,
      where: where,
      whereArgs: whereArgs,
    );
  }

  // ============================================================
  // TRANSACTION
  // ============================================================

  Future<void> transaction(
    Future<void> Function(Transaction txn) action,
  ) async {
    final db = await database;

    await db.transaction(action);
  }
}