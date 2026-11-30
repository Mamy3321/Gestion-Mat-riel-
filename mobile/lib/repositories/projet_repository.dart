import 'dart:convert';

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
    try {
      final response = await Api.get(
        '/projets/',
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

        await _saveServerProject(
          data,
          serverId,
        );

        saved++;
      }

      return saved;
    } catch (_) {
      // Hors ligne :
      // on conserve les données SQLite.
      return countLocal();
    }
  }

  // ============================================================
  // SYNCHRONISATION DU DETAIL D'UN PROJET
  //
  // Récupère le projet complet depuis le serveur :
  // - projet
  // - réservations
  // - matériel
  // - accessoires
  // - autres données retournées par l'API
  //
  // Le JSON complet est sauvegardé dans "donnees".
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
      // Hors ligne :
      // récupération depuis SQLite.
      return getLocalDetail(
        serverId,
      );
    }
  }

  // ============================================================
  // ALIAS UTILISE PAR PROJECT DETAIL SCREEN
  //
  // Permet de garder le nom :
  // syncDetailFromServer()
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

    final values =
        <String, Object?>{
      'server_id': serverId,

      'nom':
          _stringValue(
            data['nom'],
          ) ??
          'Projet',

      'description':
          _stringValue(
        data['description'],
      ),

      'client':
          _stringValue(
        data['client'],
      ),

      'lieu':
          _stringValue(
        data['lieu'],
      ),

      'date_debut':
          _stringValue(
        data['date_debut'],
      ),

      'date_fin':
          _stringValue(
        data['date_fin'],
      ),

      'statut':
          _stringValue(
        data['statut'],
      ),

      // IMPORTANT :
      // On sauvegarde le JSON COMPLET.
      'donnees':
          jsonEncode(data),

      'sync_status':
          'synced',

      'created_at':
          _stringValue(
                data['created_at'],
              ) ??
              now,

      'updated_at':
          _stringValue(
                data['updated_at'],
              ) ??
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

  // ============================================================
  // RECUPERATION LOCALE D'UN PROJET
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
  // RECUPERATION DU DETAIL LOCAL
  // ============================================================

  Future<Map<String, dynamic>?> getLocalDetail(
    int serverId,
  ) async {
    final local =
        await getLocalByServerId(
      serverId,
    );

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
              Map<String, dynamic>.from(
            decoded,
          );

          // Champs de sécurité si ancien cache.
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

          // Le détail doit toujours avoir
          // une liste de réservations.
          if (data['reservations'] is! List) {
            data['reservations'] =
                <dynamic>[];
          }

          return data;
        }
      } catch (_) {
        // JSON invalide :
        // fallback vers les colonnes SQLite.
      }
    }

    return <String, dynamic>{
      'id': local['server_id'],
      'nom': local['nom'],
      'description':
          local['description'],
      'client':
          local['client'],
      'lieu':
          local['lieu'],
      'date_debut':
          local['date_debut'],
      'date_fin':
          local['date_fin'],
      'statut':
          local['statut'],
      'reservations':
          const [],
    };
  }

  // ============================================================
  // ALIAS UTILISE PAR PROJECT DETAIL SCREEN
  //
  // Permet de garder le nom :
  // getLocalDetailByServerId()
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
              : conditions.join(
                  ' AND ',
                ),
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