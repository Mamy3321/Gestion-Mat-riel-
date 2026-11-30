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
      final response = await Api.get(
        '/materiels/',
        cache: false,
      );

      final items =
          _normalizeItems(response);

      var saved = 0;

      for (final item in items) {
        if (item is! Map) {
          continue;
        }

        final data =
            Map<String, dynamic>.from(
          item,
        );

        final serverId =
            _parseInt(
          data['id'],
        );

        if (serverId == null) {
          continue;
        }

        await _saveServerMaterial(
          data,
          serverId,
        );

        saved++;
      }

      // --------------------------------------------------------
      // SERVER OK
      // --------------------------------------------------------

      return saved;
    } catch (e) {
      // --------------------------------------------------------
      // OFFLINE
      //
      // Tsy tokony hanakana ny application ny sync.
      //
      // Ny données efa ao SQLite no ampiasaina.
      // --------------------------------------------------------

      if (e is ApiException) {
        // Tsy manao throw intsony.
      }

      return countLocal();
    }
  }

  // ============================================================
  // ENREGISTREMENT SERVEUR → SQLITE
  // ============================================================

  Future<void> _saveServerMaterial(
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
  // NORMALISATION API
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