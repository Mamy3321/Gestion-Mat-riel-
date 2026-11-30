import 'dart:convert';

import '../database/app_database.dart';

class SyncQueue {
  SyncQueue._();

  static final SyncQueue instance =
      SyncQueue._();

  static const String table = 'sync_queue';

  // =============================================================
  // AJOUTER UNE OPÉRATION
  // =============================================================

  Future<int> add({
    required String operation,
    required String endpoint,
    required String method,
    Map<String, dynamic>? payload,
    int? localId,
    int? serverId,
  }) async {
    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    final data = <String, Object?>{
      'operation': operation,
      'endpoint': endpoint,
      'method': method.toUpperCase(),
      'payload': payload == null
          ? null
          : jsonEncode(payload),
      'local_id': localId,
      'server_id': serverId,
      'status': 'pending',
      'attempts': 0,
      'last_error': null,
      'created_at': now,
      'updated_at': now,
    };

    return AppDatabase.instance.insert(
      table,
      data,
    );
  }

  // =============================================================
  // OPÉRATIONS EN ATTENTE
  // =============================================================

  Future<List<Map<String, dynamic>>> pending({
    int limit = 50,
  }) async {
    return AppDatabase.instance.query(
      table,
      where: 'status = ?',
      whereArgs: const ['pending'],
      orderBy: 'created_at ASC',
      limit: limit,
    );
  }

  // =============================================================
  // OPÉRATIONS EN ÉCHEC
  // =============================================================

  Future<List<Map<String, dynamic>>> failed({
    int limit = 50,
  }) async {
    return AppDatabase.instance.query(
      table,
      where: 'status = ?',
      whereArgs: const ['failed'],
      orderBy: 'created_at ASC',
      limit: limit,
    );
  }

  // =============================================================
  // TOUTES LES OPÉRATIONS
  // =============================================================

  Future<List<Map<String, dynamic>>> all({
    int? limit,
  }) async {
    return AppDatabase.instance.query(
      table,
      orderBy: 'created_at ASC',
      limit: limit,
    );
  }

  // =============================================================
  // UNE OPÉRATION
  // =============================================================

  Future<Map<String, dynamic>?> findById(
    int id,
  ) async {
    final result =
        await AppDatabase.instance.query(
      table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first;
  }

  // =============================================================
  // PASSER EN "SYNCING"
  // =============================================================

  Future<void> markSyncing(
    int id,
  ) async {
    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    await AppDatabase.instance.update(
      table,
      {
        'status': 'syncing',
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // =============================================================
  // SYNCHRONISATION RÉUSSIE
  // =============================================================

  Future<void> markCompleted(
    int id,
  ) async {
    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    await AppDatabase.instance.update(
      table,
      {
        'status': 'completed',
        'last_error': null,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // =============================================================
  // SYNCHRONISATION ÉCHOUÉE
  // =============================================================

  Future<void> markFailed(
    int id,
    String error,
  ) async {
    final current =
        await findById(id);

    final attempts =
        (current?['attempts'] as int? ?? 0) + 1;

    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    await AppDatabase.instance.update(
      table,
      {
        'status': 'failed',
        'attempts': attempts,
        'last_error': error,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // =============================================================
  // REMETTRE EN ATTENTE
  // =============================================================

  Future<void> retry(
    int id,
  ) async {
    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    await AppDatabase.instance.update(
      table,
      {
        'status': 'pending',
        'last_error': null,
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // =============================================================
  // SUPPRIMER UNE OPÉRATION TERMINÉE
  // =============================================================

  Future<void> remove(
    int id,
  ) async {
    await AppDatabase.instance.delete(
      table,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // =============================================================
  // SUPPRIMER TOUTES LES OPÉRATIONS TERMINÉES
  // =============================================================

  Future<int> clearCompleted() async {
    return AppDatabase.instance.delete(
      table,
      where: 'status = ?',
      whereArgs: const ['completed'],
    );
  }

  // =============================================================
  // NOMBRE EN ATTENTE
  // =============================================================

  Future<int> countPending() async {
    final result =
        await AppDatabase.instance.query(
      table,
      where: 'status = ?',
      whereArgs: const ['pending'],
    );

    return result.length;
  }

  // =============================================================
  // NOMBRE EN ÉCHEC
  // =============================================================

  Future<int> countFailed() async {
    final result =
        await AppDatabase.instance.query(
      table,
      where: 'status = ?',
      whereArgs: const ['failed'],
    );

    return result.length;
  }

  // =============================================================
  // NOMBRE EN COURS
  // =============================================================

  Future<int> countSyncing() async {
    final result =
        await AppDatabase.instance.query(
      table,
      where: 'status = ?',
      whereArgs: const ['syncing'],
    );

    return result.length;
  }

  // =============================================================
  // NOMBRE TOTAL
  // =============================================================

  Future<int> countAll() async {
    final result =
        await AppDatabase.instance.query(
      table,
    );

    return result.length;
  }

  // =============================================================
  // DÉCODER LE PAYLOAD
  // =============================================================

  Map<String, dynamic>? decodePayload(
    Map<String, dynamic> item,
  ) {
    final raw = item['payload'];

    if (raw == null) {
      return null;
    }

    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }

    if (raw is String &&
        raw.isNotEmpty) {
      try {
        final decoded =
            jsonDecode(raw);

        if (decoded is Map) {
          return Map<String, dynamic>.from(
            decoded,
          );
        }
      } catch (_) {
        return null;
      }
    }

    return null;
  }
}