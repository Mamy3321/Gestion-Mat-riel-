import 'dart:convert';

import '../api.dart';
import '../database/app_database.dart';

class NotificationRepository {
  NotificationRepository._();

  static final NotificationRepository instance =
      NotificationRepository._();

  static const String table = 'notifications';

  Future<int> syncFromServer() async {
    final response = await Api.get(
      '/notifications/',
      cache: false,
    );

    final items = _normalizeItems(response);

    var saved = 0;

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

      await _saveServerNotification(
        data,
        serverId,
      );

      saved++;
    }

    return saved;
  }

  Future<void> _saveServerNotification(
    Map<String, dynamic> data,
    int serverId,
  ) async {
    final existing =
        await AppDatabase.instance.query(
      table,
      where: 'server_id = ?',
      whereArgs: [serverId],
      limit: 1,
    );

    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    final values = <String, Object?>{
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
      await AppDatabase.instance.insert(
        table,
        values,
      );
      return;
    }

    await AppDatabase.instance.update(
      table,
      values,
      where: 'server_id = ?',
      whereArgs: [serverId],
    );
  }

  Future<List<Map<String, dynamic>>> getLocal({
    bool unreadOnly = false,
    bool includeDeleted = false,
  }) async {
    final conditions = <String>[];
    final args = <Object?>[];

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
      where: conditions.isEmpty
          ? null
          : conditions.join(' AND '),
      whereArgs:
          args.isEmpty ? null : args,
      orderBy:
          'created_at DESC',
    );
  }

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

  Future<int> countLocal() async {
    final result =
        await AppDatabase.instance.query(
      table,
      where: 'deleted = ?',
      whereArgs: const [0],
    );

    return result.length;
  }

  List<dynamic> _normalizeItems(
    dynamic data,
  ) {
    if (data is List) {
      return data;
    }

    if (data is Map) {
      final results = data['results'];

      if (results is List) {
        return results;
      }
    }

    return const [];
  }

  int? _parseInt(dynamic value) {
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

  int _boolToInt(dynamic value) {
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

  String? _stringValue(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is Map || value is List) {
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