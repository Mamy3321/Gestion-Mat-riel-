import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../api.dart';
import '../database/app_database.dart';

class NotificationRepository {
  NotificationRepository._();

  static final NotificationRepository instance =
      NotificationRepository._();

  static const String table = 'notifications';

  // ============================================================
  // SYNCHRONISATION SERVEUR → SQLITE
  // ============================================================

  Future<int> syncFromServer() async {
    final response = await _fetchAllFromServer(
      '/notifications/',
    );

    final items = _normalizeItems(response);

    final serverIds = <int>{};
    var saved = 0;

    await AppDatabase.instance.transaction(
      (txn) async {
        for (final item in items) {
          if (item is! Map) {
            continue;
          }

          final data =
              Map<String, dynamic>.from(item);

          final serverId =
              _parseInt(data['id']);

          if (serverId == null) {
            continue;
          }

          serverIds.add(serverId);

          final existing = await txn.query(
            table,
            where: 'server_id = ?',
            whereArgs: [serverId],
            limit: 1,
          );

          if (existing.isNotEmpty) {
            final current =
                existing.first['sync_status']
                    ?.toString();

            if (current == 'pending' ||
                current == 'syncing' ||
                current == 'failed') {
              continue;
            }
          }

          await _saveServerNotification(
            data,
            serverId,
            executor: txn,
          );

          saved++;
        }

        // --------------------------------------------------------
        // TOTAL SYNC
        // --------------------------------------------------------

        await _deleteMissingServerRows(
          txn,
          serverIds,
        );
      },
    );

    return saved;
  }

  // ============================================================
  // RECUPERATION DE TOUTES LES DONNEES SERVEUR
  // ============================================================

  Future<dynamic> _fetchAllFromServer(
    String endpoint,
  ) async {
    dynamic response = await Api.get(
      endpoint,
      cache: false,
    );

    final allItems = <dynamic>[];

    while (true) {
      if (response is List) {
        allItems.addAll(response);
        break;
      }

      if (response is Map) {
        final results = response['results'];

        if (results is! List) {
          throw const FormatException(
            'Réponse serveur invalide.',
          );
        }

        allItems.addAll(results);

        final next = response['next'];

        if (next == null ||
            next.toString().trim().isEmpty) {
          break;
        }

        response = await Api.get(
          _normalizeNextUrl(next.toString()),
          cache: false,
        );

        continue;
      }

      throw const FormatException(
        'Réponse serveur invalide.',
      );
    }

    return allItems;
  }

  String _normalizeNextUrl(String url) {
    final uri = Uri.tryParse(url);

    if (uri == null) {
      return url;
    }

    var path = uri.path;

    if (path.startsWith('/api/')) {
      path = path.substring(4);
    }

    if (!path.startsWith('/')) {
      path = '/$path';
    }

    if (uri.query.isNotEmpty) {
      path = '$path?${uri.query}';
    }

    return path;
  }

  // ============================================================
  // SUPPRESSION DES NOTIFICATIONS ABSENTES DU SERVEUR
  // ============================================================

  Future<void> _deleteMissingServerRows(
    Transaction txn,
    Set<int> serverIds,
  ) async {
    final ids = serverIds.toList();

    if (ids.isEmpty) {
      await txn.delete(
        table,
        where: '''
          (sync_status IS NULL OR sync_status = 'synced')
          AND deleted = ?
        ''',
        whereArgs: [0],
      );

      return;
    }

    final placeholders =
        List.filled(ids.length, '?').join(', ');

    await txn.delete(
      table,
      where: '''
        server_id NOT IN ($placeholders)
        AND (sync_status IS NULL OR sync_status = 'synced')
        AND deleted = ?
      ''',
      whereArgs: [
        ...ids,
        0,
      ],
    );
  }

  // ============================================================
  // SAUVEGARDE SERVEUR
  // ============================================================

  Future<void> _saveServerNotification(
    Map<String, dynamic> data,
    int serverId, {
    Transaction? executor,
  }) async {
    final db =
        executor ?? await AppDatabase.instance.database;

    final existing =
        await db.query(
      table,
      where: 'server_id = ?',
      whereArgs: [serverId],
      limit: 1,
    );

    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    final values =
        <String, Object?>{
      'server_id': serverId,
      'titre':
          _stringValue(data['titre']),
      'message':
          _stringValue(data['message']),
      'type':
          _stringValue(data['type']),
      'lu':
          _boolToInt(data['lu']),
      'donnees':
          jsonEncode(data),
      'sync_status':
          'synced',
      'created_at':
          _stringValue(data['created_at']) ??
          now,
      'updated_at':
          _stringValue(data['updated_at']) ??
          now,
      'deleted': 0,
    };

    if (existing.isEmpty) {
      await db.insert(
        table,
        values,
      );

      return;
    }

    await db.update(
      table,
      values,
      where: 'server_id = ?',
      whereArgs: [serverId],
    );
  }

  // ============================================================
  // LISTE LOCALE
  // ============================================================

  Future<List<Map<String, dynamic>>> getLocal({
    bool unreadOnly = false,
    bool includeDeleted = false,
  }) async {
    final conditions =
        <String>[];

    final args =
        <Object?>[];

    if (!includeDeleted) {
      conditions.add('deleted = ?');
      args.add(0);
    }

    if (unreadOnly) {
      conditions.add('lu = ?');
      args.add(0);
    }

    return AppDatabase.instance.query(
      table,
      where:
          conditions.isEmpty
              ? null
              : conditions.join(' AND '),
      whereArgs:
          args.isEmpty
              ? null
              : args,
      orderBy:
          'created_at DESC',
    );
  }

  // ============================================================
  // COUNT NON LUES
  // ============================================================

  Future<int> countUnread() async {
    final result =
        await AppDatabase.instance.query(
      table,
      where:
          'deleted = ? AND lu = ?',
      whereArgs: const [
        0,
        0,
      ],
    );

    return result.length;
  }

  // ============================================================
  // FIND LOCAL PAR SERVER ID
  // ============================================================

  Future<Map<String, dynamic>?> getLocalByServerId(
    int serverId,
  ) async {
    final result =
        await AppDatabase.instance.query(
      table,
      where:
          'server_id = ? AND deleted = ?',
      whereArgs: [
        serverId,
        0,
      ],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return result.first;
  }

  // ============================================================
  // COUNT LOCAL
  // ============================================================

  Future<int> countLocal() async {
    final result =
        await AppDatabase.instance.query(
      table,
      where: 'deleted = ?',
      whereArgs: const [0],
    );

    return result.length;
  }

  // ============================================================
  // NORMALISATION
  // ============================================================

  List<dynamic> _normalizeItems(
    dynamic data,
  ) {
    if (data is List) {
      return data;
    }

    if (data is Map) {
      final results =
          data['results'];

      if (results is List) {
        return results;
      }
    }

    return const [];
  }

  // ============================================================
  // PARSE INT
  // ============================================================

  int? _parseInt(
    dynamic value,
  ) {
    if (value == null) {
      return null;
    }

    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(
      value.toString(),
    );
  }

  // ============================================================
  // BOOLEAN → INTEGER
  // ============================================================

  int _boolToInt(
    dynamic value,
  ) {
    if (value == true) {
      return 1;
    }

    if (value == false) {
      return 0;
    }

    if (value is num) {
      return value != 0 ? 1 : 0;
    }

    if (value is String) {
      final normalized =
          value.trim().toLowerCase();

      if (normalized == 'true' ||
          normalized == '1') {
        return 1;
      }
    }

    return 0;
  }

  // ============================================================
  // STRING VALUE
  // ============================================================

  String? _stringValue(
    dynamic value,
  ) {
    if (value == null) {
      return null;
    }

    if (value is Map ||
        value is List) {
      return null;
    }

    final result =
        value.toString().trim();

    if (result.isEmpty) {
      return null;
    }

    return result;
  }
}