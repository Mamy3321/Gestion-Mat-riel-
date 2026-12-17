import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../api.dart';
import '../database/app_database.dart';

class ProjetRepository {
  ProjetRepository._();

  static final ProjetRepository instance =
      ProjetRepository._();

  static const String table = 'projets';

  // ============================================================
  // SYNCHRONISATION DE LA LISTE DES PROJETS
  // ============================================================

  Future<int> syncFromServer() async {
    final response = await _fetchAllFromServer(
      '/projets/',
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

          await _saveServerProject(
            data,
            serverId,
            executor: txn,
          );

          saved++;
        }

        // --------------------------------------------------------
        // TOTAL SYNC :
        // suppression des projets disparus du serveur.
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
  // SUPPRESSION DES PROJETS ABSENTS DU SERVEUR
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
  // SYNCHRONISATION DU DETAIL D'UN PROJET
  // ============================================================

  Future<Map<String, dynamic>?> syncDetail(
    int serverId,
  ) async {
    try {
      final response = await Api.get(
        '/projets/$serverId/',
        cache: false,
      );

      if (response is! Map) {
        return null;
      }

      final data =
          Map<String, dynamic>.from(response);

      await _saveServerProject(
        data,
        serverId,
      );

      return data;
    } catch (_) {
      return getLocalDetail(serverId);
    }
  }

  // ============================================================
  // ALIAS
  // ============================================================

  Future<Map<String, dynamic>?> syncDetailFromServer(
    int serverId,
  ) async {
    return syncDetail(serverId);
  }

  // ============================================================
  // SAUVEGARDE SERVEUR
  // ============================================================

  Future<void> _saveServerProject(
    Map<String, dynamic> data,
    int serverId, {
    Transaction? executor,
  }) async {
    final db =
        executor ?? await AppDatabase.instance.database;

    final existing = await db.query(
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
      'nom':
          _stringValue(data['nom']) ??
          'Projet',
      'description':
          _stringValue(data['description']),
      'client':
          _stringValue(data['client']),
      'lieu':
          _stringValue(data['lieu']),
      'date_debut':
          _stringValue(data['date_debut']),
      'date_fin':
          _stringValue(data['date_fin']),
      'statut':
          _stringValue(data['statut']),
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
  // RECUPERATION LOCALE PAR SERVER ID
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
  // DETAIL LOCAL
  // ============================================================

  Future<Map<String, dynamic>?> getLocalDetail(
    int serverId,
  ) async {
    final local =
        await getLocalByServerId(serverId);

    if (local == null) {
      return null;
    }

    final raw =
        local['donnees'];

    if (raw is String &&
        raw.trim().isNotEmpty) {
      try {
        final decoded =
            jsonDecode(raw);

        if (decoded is Map) {
          final data =
              Map<String, dynamic>.from(decoded);

          data['id'] ??=
              local['server_id'];

          data['nom'] ??=
              local['nom'];

          data['description'] ??=
              local['description'];

          data['client'] ??=
              local['client'];

          data['lieu'] ??=
              local['lieu'];

          data['date_debut'] ??=
              local['date_debut'];

          data['date_fin'] ??=
              local['date_fin'];

          data['statut'] ??=
              local['statut'];

          if (data['reservations'] is! List) {
            data['reservations'] =
                <dynamic>[];
          }

          return data;
        }
      } catch (_) {}
    }

    return <String, dynamic>{
      'id': local['server_id'],
      'nom': local['nom'],
      'description': local['description'],
      'client': local['client'],
      'lieu': local['lieu'],
      'date_debut': local['date_debut'],
      'date_fin': local['date_fin'],
      'statut': local['statut'],
      'reservations': const [],
    };
  }

  // ============================================================
  // ALIAS
  // ============================================================

  Future<Map<String, dynamic>?> getLocalDetailByServerId(
    int serverId,
  ) async {
    return getLocalDetail(serverId);
  }

  // ============================================================
  // LISTE LOCALE
  // ============================================================

  Future<List<Map<String, dynamic>>> getLocal({
    String? statut,
    String? search,
    bool includeDeleted = false,
  }) async {
    final conditions =
        <String>[];

    final args =
        <Object?>[];

    if (!includeDeleted) {
      conditions.add(
        'deleted = ?',
      );

      args.add(0);
    }

    if (statut != null &&
        statut.isNotEmpty) {
      conditions.add(
        'statut = ?',
      );

      args.add(statut);
    }

    if (search != null &&
        search.trim().isNotEmpty) {
      final q =
          '%${search.trim()}%';

      conditions.add('''
        (
          nom LIKE ?
          OR description LIKE ?
          OR client LIKE ?
          OR lieu LIKE ?
        )
      ''');

      args.addAll([
        q,
        q,
        q,
        q,
      ]);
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
          'date_debut ASC, nom COLLATE NOCASE ASC',
    );
  }

  // ============================================================
  // COMPTE LOCAL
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
  // HELPERS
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