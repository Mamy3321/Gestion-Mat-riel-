import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../api.dart';
import '../database/app_database.dart';

class UtilisateurRepository {
  UtilisateurRepository._();

  static final UtilisateurRepository instance =
      UtilisateurRepository._();

  static const String table = 'utilisateurs';

  // ============================================================
  // LOGIN ONLINE
  // ============================================================

  Future<Map<String, dynamic>?> loginOnline({
    required String email,
    required String password,
  }) async {
    await Api.login(
      email,
      password,
    );

    final user = Api.user;

    if (user == null) {
      return null;
    }

    await saveUser(
      user: user,
      password: password,
    );

    return Map<String, dynamic>.from(
      user,
    );
  }

  // ============================================================
  // LOGIN OFFLINE
  // ============================================================

  Future<Map<String, dynamic>?> loginOffline({
    required String email,
    required String password,
  }) async {
    final identifier = email.trim().toLowerCase();

    if (identifier.isEmpty ||
        password.isEmpty) {
      return null;
    }

    final users =
        await AppDatabase.instance.query(
      table,
      where: '''
        deleted = ?
        AND LOWER(email) = ?
      ''',
      whereArgs: [
        0,
        identifier,
      ],
      limit: 1,
    );

    if (users.isEmpty) {
      return null;
    }

    final localUser =
        Map<String, dynamic>.from(
      users.first,
    );

    final storedHash =
        localUser['password_hash']
            ?.toString();

    if (storedHash == null ||
        storedHash.isEmpty) {
      return null;
    }

    final passwordHash =
        _hashPassword(password);

    if (passwordHash != storedHash) {
      return null;
    }

    return localUser;
  }

  // ============================================================
  // SAVE USER
  // ============================================================

  Future<void> saveUser({
    required Map<String, dynamic> user,
    required String password,
  }) async {
    final serverId = _parseInt(
      user['id'] ??
          user['server_id'],
    );

    if (serverId == null) {
      return;
    }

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

      'username': _stringValue(
        user['username'],
      ),

      'email': _stringValue(
        user['email'],
      ),

      'first_name': _stringValue(
        user['first_name'],
      ),

      'last_name': _stringValue(
        user['last_name'],
      ),

      'role': _stringValue(
        user['role'],
      ),

      'is_active': _parseBool(
        user['is_active'],
      ),

      'password_hash':
          _hashPassword(password),

      'donnees': jsonEncode(user),

      'sync_status': 'synced',

      'updated_at': now,

      'deleted': 0,
    };

    if (existing.isEmpty) {
      values['created_at'] = now;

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
  // GET USER BY SERVER ID
  // ============================================================

  Future<Map<String, dynamic>?>
      getLocalByServerId(
    int serverId,
  ) async {
    final result =
        await AppDatabase.instance.query(
      table,
      where: '''
        server_id = ?
        AND deleted = ?
      ''',
      whereArgs: [
        serverId,
        0,
      ],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return Map<String, dynamic>.from(
      result.first,
    );
  }

  // ============================================================
  // GET USER BY EMAIL
  // ============================================================

  Future<Map<String, dynamic>?>
      getLocalByEmail(
    String email,
  ) async {
    final identifier =
        email.trim().toLowerCase();

    if (identifier.isEmpty) {
      return null;
    }

    final result =
        await AppDatabase.instance.query(
      table,
      where: '''
        deleted = ?
        AND LOWER(email) = ?
      ''',
      whereArgs: [
        0,
        identifier,
      ],
      limit: 1,
    );

    if (result.isEmpty) {
      return null;
    }

    return Map<String, dynamic>.from(
      result.first,
    );
  }

  // ============================================================
  // GET ALL USERS
  // ============================================================

  Future<List<Map<String, dynamic>>>
      getLocal({
    bool includeDeleted = false,
  }) async {
    return AppDatabase.instance.query(
      table,
      where: includeDeleted
          ? null
          : 'deleted = ?',
      whereArgs: includeDeleted
          ? null
          : const [0],
      orderBy: 'username ASC',
    );
  }

  // ============================================================
  // DELETE LOCAL USER
  // ============================================================

  Future<void> deleteLocalByServerId(
    int serverId,
  ) async {
    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    await AppDatabase.instance.update(
      table,
      {
        'deleted': 1,
        'updated_at': now,
      },
      where: 'server_id = ?',
      whereArgs: [serverId],
    );
  }

  // ============================================================
  // CHANGE OFFLINE PASSWORD
  // ============================================================

  Future<bool> changeOfflinePassword({
    required int serverId,
    required String oldPassword,
    required String newPassword,
  }) async {
    final user =
        await getLocalByServerId(
      serverId,
    );

    if (user == null) {
      return false;
    }

    final storedHash =
        user['password_hash']
            ?.toString();

    if (storedHash == null ||
        storedHash.isEmpty) {
      return false;
    }

    if (_hashPassword(oldPassword) !=
        storedHash) {
      return false;
    }

    final now = DateTime.now()
        .toUtc()
        .toIso8601String();

    await AppDatabase.instance.update(
      table,
      {
        'password_hash':
            _hashPassword(newPassword),
        'updated_at': now,
      },
      where: 'server_id = ?',
      whereArgs: [serverId],
    );

    return true;
  }

  // ============================================================
  // PASSWORD HASH
  // ============================================================

  String _hashPassword(
    String password,
  ) {
    final bytes =
        utf8.encode(password);

    return sha256
        .convert(bytes)
        .toString();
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

    if (value is Map) {
      return _parseInt(
        value['id'],
      );
    }

    return int.tryParse(
      value.toString(),
    );
  }

  int _parseBool(
    dynamic value,
  ) {
    if (value == true ||
        value == 1 ||
        value == '1' ||
        value == 'true') {
      return 1;
    }

    return 0;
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