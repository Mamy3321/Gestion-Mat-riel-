import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../api.dart';
import '../database/app_database.dart';
import '../sync/sync_queue.dart';

class EmpruntRepository {
  EmpruntRepository._();

  static final EmpruntRepository instance =
      EmpruntRepository._();

  static const String table = 'emprunts';

  // ============================================================
  // SYNCHRONISATION SERVEUR → SQLITE
  // ============================================================

  Future<int> syncFromServer() async {
    final response = await _fetchAllFromServer(
      '/emprunts/',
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

          final data = Map<String, dynamic>.from(item);
          final serverId = _parseInt(data['id']);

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

          // ------------------------------------------------------
          // Modification locale encore non synchronisée :
          // on ne l'écrase pas avec la version serveur.
          // ------------------------------------------------------

          if (existing.isNotEmpty) {
            final current =
                existing.first['sync_status']?.toString();

            if (current == 'pending' ||
                current == 'syncing' ||
                current == 'failed') {
              continue;
            }
          }

          await _saveServerLoan(
            data,
            serverId,
            executor: txn,
          );

          saved++;
        }

        // --------------------------------------------------------
        // SYNCHRONISATION TOTALE
        //
        // Tout emprunt synchronisé localement qui n'existe plus
        // sur le serveur est supprimé de SQLite.
        //
        // Les opérations locales non synchronisées sont conservées.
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
  // SUPPRESSION DES EMPRUNTS ABSENTS DU SERVEUR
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
  // SAUVEGARDE D'UN EMPRUNT SERVEUR
  // ============================================================

  Future<void> _saveServerLoan(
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

    final old = existing.isNotEmpty
        ? existing.first
        : <String, dynamic>{};

    final materielValue = data['materiel'];

    final materielId =
        _parseInt(materielValue) ??
        _parseInt(old['materiel']);

    String? materielNom = _firstString([
      data['materiel_nom'],
      if (materielValue is Map)
        materielValue['nom'],
      old['materiel_nom'],
    ]);

    final dateSortie = _firstString([
      data['date_sortie'],
      data['date_sortie_reelle'],
      data['date_sortie_effective'],
      old['date_sortie'],
    ]);

    final dateRetour = _firstString([
      data['date_retour'],
      data['date_retour_reelle'],
      data['date_retour_effective'],
      old['date_retour'],
    ]);

    final decodedData = _decodeDonnees(
      data['donnees'],
    );

    final dateSortieFinale = _firstString([
      dateSortie,
      decodedData['date_sortie'],
      decodedData['date_sortie_reelle'],
      decodedData['date_sortie_effective'],
    ]);

    final dateRetourFinale = _firstString([
      dateRetour,
      decodedData['date_retour'],
      decodedData['date_retour_reelle'],
      decodedData['date_retour_effective'],
    ]);

    final mergedData = <String, dynamic>{
      ...decodedData,
      ...data,
      if (dateSortieFinale != null)
        'date_sortie': dateSortieFinale,
      if (dateSortieFinale != null)
        'date_sortie_reelle': dateSortieFinale,
      if (dateRetourFinale != null)
        'date_retour': dateRetourFinale,
      if (dateRetourFinale != null)
        'date_retour_reelle': dateRetourFinale,
    };

    final values = <String, Object?>{
      'server_id': serverId,
      'nom_emprunteur': _firstString([
        data['nom_emprunteur'],
        old['nom_emprunteur'],
      ]),
      'materiel': materielId,
      'materiel_nom': materielNom,
      'motif': _firstString([
        data['motif'],
        old['motif'],
      ]),
      'date_depart_prevue': _firstString([
        data['date_depart_prevue'],
        old['date_depart_prevue'],
      ]),
      'date_retour_prevue': _firstString([
        data['date_retour_prevue'],
        old['date_retour_prevue'],
      ]),
      'date_sortie': dateSortieFinale,
      'date_retour': dateRetourFinale,
      'montant':
          _parseDouble(data['montant']) ??
          _parseDouble(old['montant']),
      'notes': _firstString([
        data['notes'],
        old['notes'],
      ]),
      'statut': _firstString([
        data['statut'],
        old['statut'],
      ]),
      'etat_retour': _firstString([
        data['etat_retour'],
        old['etat_retour'],
      ]),
      'donnees': jsonEncode(mergedData),
      'sync_status': 'synced',
      'created_at': _firstString([
            data['created_at'],
            old['created_at'],
          ]) ??
          now,
      'updated_at': _firstString([
            data['updated_at'],
            now,
          ]) ??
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
    String? statut,
    String? search,
    bool includeDeleted = false,
  }) async {
    final conditions = <String>[];
    final args = <Object?>[];

    if (!includeDeleted) {
      conditions.add('deleted = ?');
      args.add(0);
    }

    if (statut != null &&
        statut.isNotEmpty) {
      conditions.add('statut = ?');
      args.add(statut);
    }

    if (search != null &&
        search.trim().isNotEmpty) {
      final q = '%${search.trim()}%';

      conditions.add('''
        (
          nom_emprunteur LIKE ?
          OR materiel_nom LIKE ?
          OR motif LIKE ?
          OR notes LIKE ?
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
      where: conditions.isEmpty
          ? null
          : conditions.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'date_depart_prevue ASC',
    );
  }

  // ============================================================
  // FIND LOCAL PAR SERVER ID
  // ============================================================

  Future<Map<String, dynamic>?> getLocalByServerId(
    int serverId,
  ) async {
    final result = await AppDatabase.instance.query(
      table,
      where: 'server_id = ? AND deleted = ?',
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
  // FIND LOCAL PAR LOCAL ID
  // ============================================================

  Future<Map<String, dynamic>?> getLocalById(
    int localId,
  ) async {
    final result = await AppDatabase.instance.query(
      table,
      where: 'local_id = ? AND deleted = ?',
      whereArgs: [
        localId,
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
  // SORTIE LOCALE OFFLINE
  // ============================================================

  Future<Map<String, dynamic>?> registerLocalStart({
    required int serverId,
    required String qrCode,
  }) async {
    final local = await getLocalByServerId(serverId);

    if (local == null) {
      return null;
    }

    final localId = _parseInt(local['local_id']);

    if (localId == null) {
      return null;
    }

    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    final oldData = _decodeDonnees(
      local['donnees'],
    );

    final updatedData = <String, dynamic>{
      ...oldData,
      'id': serverId,
      'date_sortie': now,
      'date_sortie_reelle': now,
      'statut': 'en_cours',
    };

    await AppDatabase.instance.update(
      table,
      {
        'date_sortie': now,
        'statut': 'en_cours',
        'donnees': jsonEncode(updatedData),
        'sync_status': 'pending',
        'updated_at': now,
      },
      where: 'local_id = ?',
      whereArgs: [localId],
    );

    await SyncQueue.instance.add(
      operation: 'emprunt_start',
      endpoint: '/emprunts/$serverId/start/',
      method: 'POST',
      payload: {
        'qr_code': qrCode,
      },
      localId: localId,
      serverId: serverId,
    );

    return getLocalById(localId);
  }

  // ============================================================
  // RETOUR LOCAL OFFLINE
  // ============================================================

  Future<Map<String, dynamic>?> registerLocalReturn({
    required int serverId,
    required String qrCode,
    required String etat,
    String? notes,
  }) async {
    final local = await getLocalByServerId(serverId);

    if (local == null) {
      return null;
    }

    final localId = _parseInt(local['local_id']);

    if (localId == null) {
      return null;
    }

    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    final oldData = _decodeDonnees(
      local['donnees'],
    );

    final existingDateSortie = _firstString([
      local['date_sortie'],
      oldData['date_sortie'],
      oldData['date_sortie_reelle'],
      oldData['date_sortie_effective'],
    ]);

    final updatedData = <String, dynamic>{
      ...oldData,
      'id': serverId,
      if (existingDateSortie != null)
        'date_sortie': existingDateSortie,
      if (existingDateSortie != null)
        'date_sortie_reelle': existingDateSortie,
      'date_retour': now,
      'date_retour_reelle': now,
      'etat_retour': etat,
      'statut': 'retourne',
      if (notes != null &&
          notes.trim().isNotEmpty)
        'notes': notes.trim(),
    };

    await AppDatabase.instance.update(
      table,
      {
        'date_retour': now,
        'etat_retour': etat,
        'statut': 'retourne',
        if (notes != null &&
            notes.trim().isNotEmpty)
          'notes': notes.trim(),
        'donnees': jsonEncode(updatedData),
        'sync_status': 'pending',
        'updated_at': now,
      },
      where: 'local_id = ?',
      whereArgs: [localId],
    );

    final payload = <String, dynamic>{
      'qr_code': qrCode,
      'etat': etat,
    };

    if (notes != null &&
        notes.trim().isNotEmpty) {
      payload['notes'] = notes.trim();
    }

    await SyncQueue.instance.add(
      operation: 'emprunt_return',
      endpoint: '/emprunts/$serverId/retourner/',
      method: 'POST',
      payload: payload,
      localId: localId,
      serverId: serverId,
    );

    return getLocalById(localId);
  }

  // ============================================================
  // MARQUER SYNCHRONISÉ
  // ============================================================

  Future<void> markSynced({
    required int localId,
    Map<String, dynamic>? serverData,
  }) async {
    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    final hasFullLoanData =
        serverData != null &&
        serverData['id'] != null &&
        (
          serverData.containsKey('statut') ||
          serverData.containsKey('materiel') ||
          serverData.containsKey('nom_emprunteur')
        );

    if (hasFullLoanData) {
      final serverId = _parseInt(serverData['id']);
      final old = await getLocalById(localId);

      if (old != null) {
        final values = _buildServerValues(
          serverData,
          serverId ??
              _parseInt(old['server_id']) ??
              0,
          now,
          fallback: old,
        );

        await AppDatabase.instance.update(
          table,
          values,
          where: 'local_id = ?',
          whereArgs: [localId],
        );

        return;
      }
    }

    await AppDatabase.instance.update(
      table,
      {
        'sync_status': 'synced',
        'updated_at': now,
      },
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  // ============================================================
  // MARQUER EN ERREUR
  // ============================================================

  Future<void> markSyncFailed(
    int localId,
  ) async {
    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    await AppDatabase.instance.update(
      table,
      {
        'sync_status': 'failed',
        'updated_at': now,
      },
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  // ============================================================
  // REMETTRE EN ATTENTE
  // ============================================================

  Future<void> markPending(
    int localId,
  ) async {
    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    await AppDatabase.instance.update(
      table,
      {
        'sync_status': 'pending',
        'updated_at': now,
      },
      where: 'local_id = ?',
      whereArgs: [localId],
    );
  }

  // ============================================================
  // COUNT
  // ============================================================

  Future<int> countLocal() async {
    final result = await AppDatabase.instance.query(
      table,
      where: 'deleted = ?',
      whereArgs: const [0],
    );

    return result.length;
  }

  // ============================================================
  // HELPERS
  // ============================================================

  List<dynamic> _normalizeItems(dynamic data) {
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

  Map<String, dynamic> _decodeDonnees(
    dynamic value,
  ) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    if (value is String &&
        value.isNotEmpty) {
      try {
        final decoded = jsonDecode(value);

        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }

    return {};
  }

  Map<String, Object?> _buildServerValues(
    Map<String, dynamic> data,
    int serverId,
    String now, {
    Map<String, dynamic>? fallback,
  }) {
    final old = fallback ?? <String, dynamic>{};

    final materielValue = data['materiel'];

    final materielId =
        _parseInt(materielValue) ??
        _parseInt(old['materiel']);

    String? materielNom;

    if (data['materiel_nom'] != null) {
      materielNom = _stringValue(
        data['materiel_nom'],
      );
    }

    if (materielNom == null &&
        materielValue is Map) {
      materielNom = _stringValue(
        materielValue['nom'],
      );
    }

    materielNom ??=
        _stringValue(old['materiel_nom']);

    final oldDonnees = _decodeDonnees(
      old['donnees'],
    );

    final serverDateSortie = _firstString([
      data['date_sortie'],
      data['date_sortie_reelle'],
      data['date_sortie_effective'],
    ]);

    final serverDateRetour = _firstString([
      data['date_retour'],
      data['date_retour_reelle'],
      data['date_retour_effective'],
    ]);

    final dateSortie = _firstString([
      serverDateSortie,
      old['date_sortie'],
      oldDonnees['date_sortie'],
      oldDonnees['date_sortie_reelle'],
      oldDonnees['date_sortie_effective'],
    ]);

    final dateRetour = _firstString([
      serverDateRetour,
      old['date_retour'],
      oldDonnees['date_retour'],
      oldDonnees['date_retour_reelle'],
      oldDonnees['date_retour_effective'],
    ]);

    final oldJson = _decodeDonnees(
      old['donnees'],
    );

    final newJson = _decodeDonnees(
      data['donnees'],
    );

    final mergedData = <String, dynamic>{
      ...oldJson,
      ...newJson,
      ...data,
      'id': serverId,
      if (dateSortie != null)
        'date_sortie': dateSortie,
      if (dateSortie != null)
        'date_sortie_reelle': dateSortie,
      if (dateRetour != null)
        'date_retour': dateRetour,
      if (dateRetour != null)
        'date_retour_reelle': dateRetour,
    };

    return {
      'server_id': serverId,
      'nom_emprunteur': _firstString([
        data['nom_emprunteur'],
        old['nom_emprunteur'],
      ]),
      'materiel': materielId,
      'materiel_nom': materielNom,
      'motif': _firstString([
        data['motif'],
        old['motif'],
      ]),
      'date_depart_prevue': _firstString([
        data['date_depart_prevue'],
        old['date_depart_prevue'],
      ]),
      'date_retour_prevue': _firstString([
        data['date_retour_prevue'],
        old['date_retour_prevue'],
      ]),
      'date_sortie': dateSortie,
      'date_retour': dateRetour,
      'montant':
          _parseDouble(data['montant']) ??
          _parseDouble(old['montant']),
      'notes': _firstString([
        data['notes'],
        old['notes'],
      ]),
      'statut': _firstString([
        data['statut'],
        old['statut'],
      ]),
      'etat_retour': _firstString([
        data['etat_retour'],
        old['etat_retour'],
      ]),
      'donnees': jsonEncode(mergedData),
      'sync_status': 'synced',
      'created_at': _firstString([
            data['created_at'],
            old['created_at'],
          ]) ??
          now,
      'updated_at': _firstString([
            data['updated_at'],
            now,
          ]) ??
          now,
      'deleted': 0,
    };
  }

  String? _firstString(List<dynamic> values) {
    for (final value in values) {
      final result = _stringValue(value);

      if (result != null &&
          result.isNotEmpty) {
        return result;
      }
    }

    return null;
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

    if (value is Map) {
      return _parseInt(value['id']);
    }

    return int.tryParse(value.toString());
  }

  double? _parseDouble(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value.toString());
  }

  String? _stringValue(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is Map ||
        value is List) {
      return null;
    }

    final result = value.toString().trim();

    if (result.isEmpty) {
      return null;
    }

    return result;
  }
}