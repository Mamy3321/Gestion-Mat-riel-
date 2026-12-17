import 'dart:convert';

import '../api.dart';
import '../database/app_database.dart';

class MaterielRepository {
  MaterielRepository._();

  static final MaterielRepository instance =
      MaterielRepository._();

  static const String table = 'materiels';

  // ============================================================
  // SYNCHRONISATION POSTGRESQL → SQLITE
  // ============================================================

  Future<int> syncFromServer() async {
    try {
      // ----------------------------------------------------------
      // ALANA DAHOLO NY DONNEES AVY AO AMIN'NY SERVEUR
      // ----------------------------------------------------------

      final items = await _fetchAllServerMaterials();

      // ----------------------------------------------------------
      // Raha tafaverina tsara ny serveur, dia manao
      // synchronisation totale.
      //
      // PostgreSQL no source de vérité.
      // ----------------------------------------------------------

      final serverIds = <int>{};

      for (final item in items) {
        if (item is! Map) {
          continue;
        }

        final data = Map<String, dynamic>.from(item);

        final serverId = _parseInt(
          data['id'],
        );

        if (serverId == null) {
          continue;
        }

        serverIds.add(serverId);
      }

      var saved = 0;

      // ----------------------------------------------------------
      // TRANSACTION
      // ----------------------------------------------------------

      await AppDatabase.instance.transaction(
        (txn) async {
          // --------------------------------------------------------
          // 1. SERVER → SQLITE
          // --------------------------------------------------------

          for (final item in items) {
            if (item is! Map) {
              continue;
            }

            final data =
                Map<String, dynamic>.from(item);

            final serverId = _parseInt(
              data['id'],
            );

            if (serverId == null) {
              continue;
            }

            await _saveServerMaterial(
              txn,
              data,
              serverId,
            );

            saved++;
          }

          // --------------------------------------------------------
          // 2. SUPPRESSION DES DONNEES ABSENTES DU SERVEUR
          //
          // Exemple :
          //
          // PostgreSQL : 1, 2, 3
          // SQLite     : 1, 2, 3, 4, 5
          //
          // Après sync :
          // SQLite     : 1, 2, 3
          //
          // Les ID 4 et 5 sont supprimés.
          // --------------------------------------------------------

          if (serverIds.isEmpty) {
            // Si le serveur retourne volontairement une liste vide,
            // toutes les données déjà synchronisées doivent disparaître.
            //
            // On conserve néanmoins les données locales ayant
            // éventuellement une synchronisation en attente.
            await txn.delete(
              table,
              where: '''
                sync_status = ?
              ''',
              whereArgs: const [
                'synced',
              ],
            );
          } else {
            // SQLite ne permet pas toujours un grand nombre
            // de paramètres dans une requête IN.
            //
            // On traite donc les IDs par lots.
            final ids = serverIds.toList();

            const batchSize = 500;

            for (
              var start = 0;
              start < ids.length;
              start += batchSize
            ) {
              final end =
                  (start + batchSize > ids.length)
                      ? ids.length
                      : start + batchSize;

              final currentIds =
                  ids.sublist(start, end);

              final placeholders =
                  List.filled(
                    currentIds.length,
                    '?',
                  ).join(',');

              // ----------------------------------------------------
              // On supprime uniquement les lignes synchronisées
              // qui n'existent plus dans PostgreSQL.
              //
              // Les opérations locales pending sont conservées.
              // ----------------------------------------------------

              await txn.delete(
                table,
                where: '''
                  sync_status = ?
                  AND server_id IS NOT NULL
                  AND server_id NOT IN ($placeholders)
                ''',
                whereArgs: [
                  'synced',
                  ...currentIds,
                ],
              );
            }
          }
        },
      );

      // ----------------------------------------------------------
      // SERVER OK
      // ----------------------------------------------------------

      return saved;
    } catch (e) {
      // ----------------------------------------------------------
      // OFFLINE / ERREUR SERVEUR
      //
      // Tsy manao suppression raha tsy nahazo snapshot
      // feno avy amin'ny serveur.
      //
      // Ny données efa ao SQLite no ampiasaina.
      // ----------------------------------------------------------

      if (e is ApiException) {
        // Tsy manao throw intsony.
      }

      return countLocal();
    }
  }

  // ============================================================
  // ALANA DAHOLO NY MATERIELS AO AMIN'NY SERVEUR
  // ============================================================

  Future<List<dynamic>> _fetchAllServerMaterials() async {
    final allItems = <dynamic>[];

    String path = '/materiels/';

    while (true) {
      final response = await Api.get(
        path,
        cache: false,
      );

      // ----------------------------------------------------------
      // RESPONSE LIST DIRECT
      // ----------------------------------------------------------

      if (response is List) {
        allItems.addAll(response);
        break;
      }

      // ----------------------------------------------------------
      // RESPONSE MAP
      // ----------------------------------------------------------

      if (response is Map) {
        final results = response['results'];

        if (results is List) {
          allItems.addAll(results);
        } else {
          // Réponse inattendue : tsy manao suppression
          // satria tsy azo antoka fa snapshot complet.
          throw ApiException(
            'Réponse invalide du serveur.',
          );
        }

        // --------------------------------------------------------
        // DRF PAGINATION
        // --------------------------------------------------------

        final next = response['next'];

        if (next == null ||
            next.toString().trim().isEmpty) {
          break;
        }

        path = _extractRelativePath(
          next.toString(),
        );

        if (path.isEmpty) {
          break;
        }

        continue;
      }

      // ----------------------------------------------------------
      // RESPONSE INVALIDE
      // ----------------------------------------------------------

      throw ApiException(
        'Réponse invalide du serveur.',
      );
    }

    return allItems;
  }

  // ============================================================
  // CONVERT NEXT URL → PATH API
  // ============================================================

  String _extractRelativePath(
    String url,
  ) {
    final value = url.trim();

    if (value.isEmpty) {
      return '';
    }

    // ----------------------------------------------------------
    // Raha efa path relative:
    //
    // /api/materiels/?page=2
    // /materiels/?page=2
    // ----------------------------------------------------------

    if (value.startsWith('/')) {
      final apiIndex = value.indexOf('/api/');

      if (apiIndex >= 0) {
        return value.substring(
          apiIndex + 4,
        );
      }

      return value;
    }

    // ----------------------------------------------------------
    // Raha URL complète:
    //
    // http://192.168.x.x:8001/api/materiels/?page=2
    // ----------------------------------------------------------

    try {
      final uri = Uri.parse(value);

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
    } catch (_) {
      return '';
    }
  }

  // ============================================================
  // ENREGISTREMENT SERVEUR → SQLITE
  // ============================================================

  Future<void> _saveServerMaterial(
    dynamic txn,
    Map<String, dynamic> data,
    int serverId,
  ) async {
    final existing = await txn.query(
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
          'Matériel',

      'categorie':
          _stringValue(
        data['categorie'],
      ),

      'categorie_nom':
          _stringValue(
        data['categorie_nom'],
      ),

      'marque':
          _stringValue(
        data['marque'],
      ),

      'modele':
          _stringValue(
        data['modele'],
      ),

      'numero_serie':
          _stringValue(
        data['numero_serie'],
      ),

      'qr_code':
          _stringValue(
        data['qr_code'],
      ),

      'statut':
          _stringValue(
        data['statut'],
      ),

      'etat':
          _stringValue(
        data['etat'],
      ),

      'loue_a_tiers':
          _boolToInt(
        data['loue_a_tiers'],
      ),

      'kit_parent':
          _parseInt(
        data['kit_parent'],
      ),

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

    // ----------------------------------------------------------
    // INSERT
    // ----------------------------------------------------------

    if (existing.isEmpty) {
      await txn.insert(
        table,
        values,
      );

      return;
    }

    // ----------------------------------------------------------
    // UPDATE
    // ----------------------------------------------------------

    await txn.update(
      table,
      values,
      where: 'server_id = ?',
      whereArgs: [serverId],
    );
  }

  // ============================================================
  // LECTURE SQLITE
  // ============================================================

  Future<List<Map<String, dynamic>>> getLocal({
    String? statut,
    String? search,
    bool includeDeleted = false,
    bool rootOnly = false,
  }) async {
    final conditions =
        <String>[];

    final args =
        <Object?>[];

    // ----------------------------------------------------------
    // SUPPRESSION LOGIQUE
    // ----------------------------------------------------------

    if (!includeDeleted) {
      conditions.add(
        'deleted = ?',
      );

      args.add(0);
    }

    // ----------------------------------------------------------
    // ROOT UNIQUEMENT
    // ----------------------------------------------------------

    if (rootOnly) {
      conditions.add(
        'kit_parent IS NULL',
      );
    }

    // ----------------------------------------------------------
    // STATUT
    // ----------------------------------------------------------

    if (statut != null &&
        statut.isNotEmpty &&
        statut != 'emprunte') {
      conditions.add(
        'statut = ?',
      );

      args.add(statut);
    }

    // ----------------------------------------------------------
    // RECHERCHE
    // ----------------------------------------------------------

    if (search != null &&
        search.trim().isNotEmpty) {
      final q =
          '%${search.trim()}%';

      conditions.add('''
        (
          nom LIKE ?
          OR marque LIKE ?
          OR modele LIKE ?
          OR numero_serie LIKE ?
          OR qr_code LIKE ?
        )
      ''');

      args.addAll([
        q,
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
          : conditions.join(
              ' AND ',
            ),
      whereArgs: args.isEmpty
          ? null
          : args,
      orderBy:
          'nom COLLATE NOCASE ASC',
    );
  }

  // ============================================================
  // MATERIEL PAR SERVER ID
  // ============================================================

  Future<Map<String, dynamic>?>
      getLocalByServerId(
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
  // ACCESSOIRES
  // ============================================================

  Future<List<Map<String, dynamic>>>
      getLocalChildren(
    int parentServerId,
  ) async {
    return AppDatabase.instance.query(
      table,
      where:
          'kit_parent = ? AND deleted = ?',
      whereArgs: [
        parentServerId,
        0,
      ],
      orderBy:
          'nom COLLATE NOCASE ASC',
    );
  }

  // ============================================================
  // QR CODE
  // ============================================================

  Future<Map<String, dynamic>?>
      getByQrCode(
    String qrCode,
  ) async {
    final cleanCode =
        qrCode.trim();

    if (cleanCode.isEmpty) {
      return null;
    }

    final result =
        await AppDatabase.instance.query(
      table,
      where:
          'qr_code = ? AND deleted = ?',
      whereArgs: [
        cleanCode,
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
  // QR CODE NORMALISE
  // ============================================================

  Future<Map<String, dynamic>?>
      findByQrCode(
    String qrCode,
  ) async {
    final cleanCode =
        qrCode.trim();

    if (cleanCode.isEmpty) {
      return null;
    }

    return getByQrCode(
      cleanCode,
    );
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
  // COUNT ROOT
  // ============================================================

  Future<int> countRootLocal() async {
    final result =
        await AppDatabase.instance.query(
      table,
      where:
          'deleted = ? AND kit_parent IS NULL',
      whereArgs: const [0],
    );

    return result.length;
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
  // STRING
  // ============================================================

  String? _stringValue(
    dynamic value,
  ) {
    if (value == null) {
      return null;
    }

    final result =
        value.toString().trim();

    if (result.isEmpty) {
      return null;
    }

    return result;
  }

  // ============================================================
  // BOOL → INT SQLITE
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
}