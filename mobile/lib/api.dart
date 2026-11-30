import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? code;

  ApiException(
    this.message, [
    this.code,
  ]);

  @override
  String toString() => message;
}

class Api {
  // ============================================================
  // API URL
  // ============================================================

  static const String _custom = String.fromEnvironment('API_URL');

  static String get base => _custom.isNotEmpty
      ? _custom
      : (kIsWeb
          ? 'http://localhost:8001/api'
          : 'http://192.168.43.122:8001/api');

  // ============================================================
  // STORAGE
  // ============================================================

  static late SharedPreferences _p;

  // ============================================================
  // PROFILE PHOTO CACHE
  // ============================================================

  static const String _profilePhotoKey =
      'profile_photo_bytes';

  static const String _profilePhotoPendingKey =
      'profile_photo_pending_bytes';

  static const String _profilePhotoPendingNameKey =
      'profile_photo_pending_name';

  // ============================================================
  // AUTHENTICATION
  // ============================================================

  static String? token;

  static Map<String, dynamic>? user;

  // ============================================================
  // OFFLINE STATE
  // ============================================================

  static bool isOffline = false;

  // ============================================================
  // AUTHENTICATED
  // ============================================================

  static bool get isAuthenticated {
    if (token != null && token!.isNotEmpty) {
      return true;
    }

    if (isOffline && user != null) {
      return true;
    }

    return false;
  }

  // ============================================================
  // INITIALISATION
  // ============================================================

  static Future<void> init() async {
    _p = await SharedPreferences.getInstance();

    // ----------------------------------------------------------
    // TOKEN
    // ----------------------------------------------------------

    token = _p.getString('token');

    // ----------------------------------------------------------
    // USER
    // ----------------------------------------------------------

    final savedUser = _p.getString('user');

    if (savedUser != null && savedUser.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedUser);

        if (decoded is Map) {
          user = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        user = null;
      }
    }

    // ----------------------------------------------------------
    // OFFLINE SESSION
    // ----------------------------------------------------------

    isOffline = _p.getBool('offline_session') ?? false;

    // ----------------------------------------------------------
    // SESSION OFFLINE
    // ----------------------------------------------------------

    if (isOffline) {
      token = null;
    }

    // ----------------------------------------------------------
    // DEBUG
    // ----------------------------------------------------------

    debugPrint('================================================');
    debugPrint('API INIT');

    debugPrint(
      'TOKEN EXISTS: '
      '${token != null && token!.isNotEmpty}',
    );

    debugPrint(
      'USER EXISTS: '
      '$user != null',
    );

    debugPrint(
      'OFFLINE SESSION: '
      '$isOffline',
    );

    debugPrint(
      'OFFLINE CREDENTIALS: '
      '$hasOfflineCredentials',
    );

    debugPrint(
      'PROFILE PHOTO CACHE: '
      '$hasCachedProfilePhoto',
    );

    debugPrint(
      'PENDING PROFILE PHOTO: '
      '$hasPendingProfilePhoto',
    );

    debugPrint(
      'AUTHENTICATED: '
      '$isAuthenticated',
    );

    debugPrint('================================================');
  }

  // ============================================================
  // OFFLINE CREDENTIALS
  // ============================================================

  static bool get hasOfflineCredentials {
    final enabled =
        _p.getBool('offline_login_enabled') ?? false;

    final email = _p.getString('offline_email');

    final passwordHash =
        _p.getString('offline_password_hash');

    return enabled &&
        email != null &&
        email.isNotEmpty &&
        passwordHash != null &&
        passwordHash.isNotEmpty;
  }

  // ============================================================
  // USER / ROLE
  // ============================================================

  static String get role {
    return user?['role']?.toString() ?? '';
  }

  static bool get isAdmin {
    return role == 'admin';
  }

  static bool get isTechnicien {
    return role == 'technicien' || role == 'equipe';
  }

  static bool get canWrite {
    return isAdmin || isTechnicien;
  }

  // ============================================================
  // SAVE USER
  // ============================================================

  static Future<void> saveUser() async {
    if (user == null) {
      return;
    }

    await _p.setString(
      'user',
      jsonEncode(user),
    );

    debugPrint('USER SAVED LOCALLY');
  }

  // ============================================================
  // PROFILE PHOTO CACHE
  // ============================================================

  static Future<void> cacheProfilePhoto(
    Uint8List bytes,
  ) async {
    if (bytes.isEmpty) {
      return;
    }

    try {
      final encoded = base64Encode(bytes);

      await _p.setString(
        _profilePhotoKey,
        encoded,
      );

      debugPrint('PROFILE PHOTO CACHE SAVED');

      debugPrint(
        'PROFILE PHOTO BYTES: '
        '${bytes.length}',
      );
    } catch (e) {
      debugPrint('PROFILE PHOTO CACHE ERROR');
      debugPrint('$e');
    }
  }

  // ============================================================
  // GET CACHED PROFILE PHOTO
  // ============================================================

  static Uint8List? getCachedProfilePhoto() {
    final encoded =
        _p.getString(_profilePhotoKey);

    if (encoded == null || encoded.isEmpty) {
      return null;
    }

    try {
      final bytes = base64Decode(encoded);

      return Uint8List.fromList(bytes);
    } catch (e) {
      debugPrint('PROFILE PHOTO CACHE INVALID');
      debugPrint('$e');

      return null;
    }
  }

  // ============================================================
  // HAS CACHED PROFILE PHOTO
  // ============================================================

  static bool get hasCachedProfilePhoto {
    final value =
        _p.getString(_profilePhotoKey);

    return value != null && value.isNotEmpty;
  }

  // ============================================================
  // CLEAR PROFILE PHOTO CACHE
  // ============================================================

  static Future<void> clearCachedProfilePhoto() async {
    await _p.remove(_profilePhotoKey);

    debugPrint('PROFILE PHOTO CACHE CLEARED');
  }

  // ============================================================
  // SAVE PENDING PROFILE PHOTO
  // ============================================================

  static Future<void> savePendingProfilePhoto({
    required Uint8List bytes,
    required String fileName,
  }) async {
    if (bytes.isEmpty) {
      return;
    }

    final safeName =
        fileName.trim().isNotEmpty
            ? fileName.trim()
            : 'profile.jpg';

    await _p.setString(
      _profilePhotoPendingKey,
      base64Encode(bytes),
    );

    await _p.setString(
      _profilePhotoPendingNameKey,
      safeName,
    );

    // Asehoy avy hatrany koa ilay sary offline.
    await cacheProfilePhoto(bytes);

    debugPrint('PENDING PROFILE PHOTO SAVED');

    debugPrint(
      'PENDING PHOTO NAME: '
      '$safeName',
    );

    debugPrint(
      'PENDING PHOTO BYTES: '
      '${bytes.length}',
    );
  }

  // ============================================================
  // HAS PENDING PROFILE PHOTO
  // ============================================================

  static bool get hasPendingProfilePhoto {
    final value =
        _p.getString(_profilePhotoPendingKey);

    return value != null && value.isNotEmpty;
  }

  // ============================================================
  // GET PENDING PROFILE PHOTO
  // ============================================================

  static Uint8List? getPendingProfilePhoto() {
    final encoded =
        _p.getString(_profilePhotoPendingKey);

    if (encoded == null || encoded.isEmpty) {
      return null;
    }

    try {
      return Uint8List.fromList(
        base64Decode(encoded),
      );
    } catch (e) {
      debugPrint('PENDING PROFILE PHOTO INVALID');
      debugPrint('$e');

      return null;
    }
  }

  // ============================================================
  // GET PENDING PROFILE PHOTO NAME
  // ============================================================

  static String getPendingProfilePhotoName() {
    final name =
        _p.getString(_profilePhotoPendingNameKey);

    if (name == null || name.trim().isEmpty) {
      return 'profile.jpg';
    }

    return name.trim();
  }

  // ============================================================
  // CLEAR PENDING PROFILE PHOTO
  // ============================================================

  static Future<void> clearPendingProfilePhoto() async {
    await _p.remove(_profilePhotoPendingKey);

    await _p.remove(
      _profilePhotoPendingNameKey,
    );

    debugPrint('PENDING PROFILE PHOTO CLEARED');
  }

  // ============================================================
  // HASH PASSWORD
  // ============================================================

  static String _hashPassword(String password) {
    final bytes = utf8.encode(password);

    final digest = sha256.convert(bytes);

    return digest.toString();
  }

  // ============================================================
  // SAVE OFFLINE CREDENTIALS
  // ============================================================

  static Future<void> _saveOfflineCredentials({
    required String email,
    required String password,
  }) async {
    final cleanEmail =
        email.trim().toLowerCase();

    final passwordHash =
        _hashPassword(password);

    await _p.setString(
      'offline_email',
      cleanEmail,
    );

    await _p.setString(
      'offline_password_hash',
      passwordHash,
    );

    await _p.setBool(
      'offline_login_enabled',
      true,
    );

    debugPrint('OFFLINE CREDENTIALS SAVED');

    debugPrint(
      'OFFLINE EMAIL: '
      '$cleanEmail',
    );
  }

  // ============================================================
  // SAVE OFFLINE SESSION
  // ============================================================

  static Future<void> _saveOfflineSession() async {
    token = null;

    await _p.remove('token');

    isOffline = true;

    await _p.setBool(
      'offline_session',
      true,
    );

    debugPrint('OFFLINE SESSION SAVED');

    debugPrint(
      'API.isOffline: '
      '$isOffline',
    );

    debugPrint(
      'API.isAuthenticated: '
      '$isAuthenticated',
    );
  }

  // ============================================================
  // LOGIN OFFLINE
  // ============================================================

  static Future<void> _loginOffline(
    String email,
    String password,
  ) async {
    final cleanEmail =
        email.trim().toLowerCase();

    final savedEmail =
        _p.getString('offline_email');

    final savedHash =
        _p.getString(
      'offline_password_hash',
    );

    final offlineEnabled =
        _p.getBool('offline_login_enabled') ??
            false;

    final savedUser =
        _p.getString('user');

    debugPrint('================================================');
    debugPrint('LOGIN OFFLINE START');

    debugPrint(
      'EMAIL ENTERED: '
      '$cleanEmail',
    );

    debugPrint(
      'EMAIL SAVED: '
      '$savedEmail',
    );

    debugPrint(
      'OFFLINE ENABLED: '
      '$offlineEnabled',
    );

    debugPrint(
      'HASH EXISTS: '
      '${savedHash != null && savedHash.isNotEmpty}',
    );

    debugPrint(
      'USER EXISTS: '
      '${savedUser != null && savedUser.isNotEmpty}',
    );

    debugPrint('================================================');

    if (!offlineEnabled ||
        savedEmail == null ||
        savedEmail.isEmpty ||
        savedHash == null ||
        savedHash.isEmpty) {
      throw ApiException(
        'Aucune connexion hors ligne '
        'n’est disponible pour ce compte.',
      );
    }

    if (cleanEmail !=
        savedEmail.trim().toLowerCase()) {
      throw ApiException(
        'Adresse email ou mot de passe incorrect.',
        401,
      );
    }

    final enteredHash =
        _hashPassword(password);

    if (enteredHash != savedHash) {
      throw ApiException(
        'Adresse email ou mot de passe incorrect.',
        401,
      );
    }

    if (savedUser == null ||
        savedUser.isEmpty) {
      throw ApiException(
        'Les informations du compte '
        'ne sont pas disponibles hors ligne.',
      );
    }

    try {
      final decoded =
          jsonDecode(savedUser);

      if (decoded is! Map) {
        throw ApiException(
          'Les informations du compte '
          'sont invalides.',
        );
      }

      user = Map<String, dynamic>.from(
        decoded,
      );
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      throw ApiException(
        'Les informations du compte '
        'sont invalides.',
      );
    }

    await saveUser();

    await _saveOfflineSession();

    debugPrint('================================================');

    debugPrint('LOGIN OFFLINE SUCCESS');

    debugPrint(
      'USER: '
      '${user?['email'] ?? cleanEmail}',
    );

    debugPrint(
      'ROLE: '
      '${user?['role']}',
    );

    debugPrint(
      'IS OFFLINE: '
      '$isOffline',
    );

    debugPrint(
      'IS AUTHENTICATED: '
      '$isAuthenticated',
    );

    debugPrint(
      'PROFILE PHOTO CACHE: '
      '$hasCachedProfilePhoto',
    );

    debugPrint('================================================');
  }

  // ============================================================
  // HEADERS
  // ============================================================

  static Map<String, String> get headers => {
        'Content-Type': 'application/json',
        if (token != null && token!.isNotEmpty)
          'Authorization': 'Bearer $token',
      };

  static Map<String, String> get authHeaders => {
        if (token != null && token!.isNotEmpty)
          'Authorization': 'Bearer $token',
      };

  // ============================================================
  // RESPONSE DECODE
  // ============================================================

  static dynamic _decode(
    http.Response response,
  ) {
    dynamic body;

    if (response.bodyBytes.isNotEmpty) {
      try {
        body = jsonDecode(
          utf8.decode(response.bodyBytes),
        );
      } catch (_) {
        body = null;
      }
    }

    // ----------------------------------------------------------
    // ERROR HTTP
    // ----------------------------------------------------------

    if (response.statusCode >= 400) {
      var message =
          'Erreur ${response.statusCode}';

      if (body is Map) {
        final messages = <String>[];

        body.forEach(
          (key, value) {
            if (value is List) {
              messages.add(
                '$key : ${value.join(', ')}',
              );
            } else if (value is Map) {
              messages.add(
                '$key : ${value.toString()}',
              );
            } else {
              messages.add(
                '$key : ${value.toString()}',
              );
            }
          },
        );

        if (messages.isNotEmpty) {
          message = messages.join('\n');
        }
      } else if (body is String && body.isNotEmpty) {
        message = body;
      }

      throw ApiException(
        message,
        response.statusCode,
      );
    }

    return body;
  }

  // ============================================================
  // LOGIN
  // ============================================================

  static Future<void> login(
    String email,
    String password,
  ) async {
    final cleanEmail = email.trim();

    debugPrint('================================================');
    debugPrint('LOGIN START');

    debugPrint(
      'EMAIL: '
      '$cleanEmail',
    );

    debugPrint(
      'CURRENT OFFLINE: '
      '$isOffline',
    );

    debugPrint(
      'OFFLINE CREDENTIALS: '
      '$hasOfflineCredentials',
    );

    debugPrint('================================================');

    // ----------------------------------------------------------
    // OFFLINE SESSION
    // ----------------------------------------------------------

    if (isOffline) {
      debugPrint(
        'LOGIN => OFFLINE SESSION ACTIVE',
      );

      await _loginOffline(
        cleanEmail,
        password,
      );

      return;
    }

    // ----------------------------------------------------------
    // LOGIN ONLINE
    // ----------------------------------------------------------

    try {
      final response = await http
          .post(
            Uri.parse(
              '$base/auth/login/',
            ),
            headers: {
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'email': cleanEmail,
              'password': password,
            }),
          )
          .timeout(
            const Duration(seconds: 8),
          );

      final body = _decode(response);

      if (body is! Map) {
        throw ApiException(
          'Réponse invalide du serveur.',
        );
      }

      final access =
          body['access']?.toString();

      if (access == null || access.isEmpty) {
        throw ApiException(
          'Token d’authentification absent.',
        );
      }

      token = access;

      if (body['user'] is Map) {
        user = Map<String, dynamic>.from(
          body['user'],
        );
      } else {
        user = {
          'email': cleanEmail,
        };
      }

      // --------------------------------------------------------
      // ONLINE SESSION
      // --------------------------------------------------------

      isOffline = false;

      await _p.setBool(
        'offline_session',
        false,
      );

      await _p.setString(
        'token',
        token!,
      );

      await saveUser();

      // --------------------------------------------------------
      // SAVE OFFLINE LOGIN
      // --------------------------------------------------------

      await _saveOfflineCredentials(
        email: cleanEmail,
        password: password,
      );

      debugPrint('================================================');

      debugPrint('LOGIN ONLINE SUCCESS');

      debugPrint(
        'USER: '
        '${user?['email']}',
      );

      debugPrint(
        'ROLE: '
        '${user?['role']}',
      );

      debugPrint(
        'OFFLINE CREDENTIALS: '
        '$hasOfflineCredentials',
      );

      debugPrint('================================================');
    } on ApiException catch (e) {
      debugPrint(
        'LOGIN API ERROR: '
        '${e.message}',
      );

      debugPrint(
        'LOGIN API CODE: '
        '${e.code}',
      );

      // --------------------------------------------------------
      // Mauvais identifiants :
      // ne jamais basculer automatiquement en offline.
      // --------------------------------------------------------

      if (e.code == 400 ||
          e.code == 401 ||
          e.code == 403) {
        rethrow;
      }

      // --------------------------------------------------------
      // Autre erreur :
      // tentative offline.
      // --------------------------------------------------------

      debugPrint(
        'LOGIN => FALLBACK OFFLINE',
      );

      await _loginOffline(
        cleanEmail,
        password,
      );
    } catch (e, stack) {
      debugPrint(
        'LOGIN NETWORK ERROR: '
        '$e',
      );

      debugPrintStack(
        stackTrace: stack,
      );

      debugPrint(
        'LOGIN => FALLBACK OFFLINE',
      );

      await _loginOffline(
        cleanEmail,
        password,
      );
    }
  }

  // ============================================================
  // LOGOUT
  // ============================================================

  static Future<void> logout() async {
    token = null;

    isOffline = false;

    await _p.remove('token');

    await _p.setBool(
      'offline_session',
      false,
    );

    debugPrint(
      'LOGOUT: session supprimée.',
    );

    debugPrint(
      'USER CONSERVED: '
      '${_p.getString('user') != null}',
    );

    debugPrint(
      'OFFLINE CREDENTIALS CONSERVED: '
      '$hasOfflineCredentials',
    );

    debugPrint(
      'PROFILE PHOTO CACHE CONSERVED: '
      '$hasCachedProfilePhoto',
    );

    debugPrint(
      'PENDING PROFILE PHOTO CONSERVED: '
      '$hasPendingProfilePhoto',
    );
  }

  // ============================================================
  // CACHE KEY
  // ============================================================

  static String _cacheKey(
    String path,
  ) {
    return 'cache:$path';
  }

  // ============================================================
  // SAVE CACHE
  // ============================================================

  static Future<void> _saveCache(
    String path,
    dynamic body,
  ) async {
    try {
      final encoded = jsonEncode(body);

      await _p.setString(
        _cacheKey(path),
        encoded,
      );

      debugPrint(
        'API CACHE SAVED: '
        '$path',
      );

      debugPrint(
        'CACHE LENGTH: '
        '${encoded.length}',
      );
    } catch (e) {
      debugPrint(
        'API CACHE SAVE ERROR: '
        '$path',
      );

      debugPrint('$e');
    }
  }

  // ============================================================
  // READ CACHE
  // ============================================================

  static dynamic _readCache(
    String path,
  ) {
    final cached =
        _p.getString(_cacheKey(path));

    if (cached == null || cached.isEmpty) {
      return null;
    }

    try {
      return jsonDecode(cached);
    } catch (e) {
      debugPrint(
        'API CACHE INVALID: '
        '$path',
      );

      debugPrint('$e');

      return null;
    }
  }

  // ============================================================
  // GET
  // ============================================================

  static Future<dynamic> get(
    String path, {
    bool cache = true,
  }) async {
    final shouldCache =
        cache || path == '/projets/';

    // ----------------------------------------------------------
    // OFFLINE
    // ----------------------------------------------------------

    if (isOffline) {
      debugPrint('================================================');
      debugPrint('API GET OFFLINE');

      debugPrint(
        'PATH: '
        '$path',
      );

      debugPrint(
        'CACHE ENABLED: '
        '$shouldCache',
      );

      if (shouldCache) {
        final cached =
            _readCache(path);

        if (cached != null) {
          debugPrint(
            'API GET OFFLINE CACHE SUCCESS',
          );

          debugPrint(
            'PATH: '
            '$path',
          );

          debugPrint('================================================');

          return cached;
        }
      }

      debugPrint(
        'API GET OFFLINE CACHE NOT FOUND',
      );

      debugPrint('================================================');

      throw ApiException(
        'Données non disponibles hors ligne.',
      );
    }

    // ----------------------------------------------------------
    // ONLINE
    // ----------------------------------------------------------

    try {
      debugPrint(
        'API GET ONLINE: '
        '$path',
      );

      final response = await http
          .get(
            Uri.parse('$base$path'),
            headers: headers,
          )
          .timeout(
            const Duration(seconds: 15),
          );

      final body = _decode(response);

      if (shouldCache) {
        await _saveCache(
          path,
          body,
        );
      }

      return body;
    } on ApiException {
      rethrow;
    } catch (e) {
      debugPrint(
        'API GET NETWORK ERROR: '
        '$path',
      );

      debugPrint('$e');

      if (shouldCache) {
        final cached =
            _readCache(path);

        if (cached != null) {
          debugPrint(
            'API GET FALLBACK CACHE: '
            '$path',
          );

          return cached;
        }
      }

      throw ApiException(
        'Impossible de contacter le serveur.',
      );
    }
  }

  // ============================================================
  // POST
  // ============================================================

  static Future<dynamic> post(
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    if (isOffline) {
      throw ApiException(
        'Cette opération nécessite une connexion internet.',
      );
    }

    try {
      final response = await http
          .post(
            Uri.parse('$base$path'),
            headers: headers,
            body: jsonEncode(body ?? {}),
          )
          .timeout(
            const Duration(seconds: 15),
          );

      return _decode(response);
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      throw ApiException(
        'Impossible de contacter le serveur.',
      );
    }
  }

  // ============================================================
  // PUT
  // ============================================================

  static Future<dynamic> put(
    String path,
    Map<String, dynamic> body,
  ) async {
    if (isOffline) {
      throw ApiException(
        'Cette opération nécessite une connexion internet.',
      );
    }

    try {
      final response = await http
          .put(
            Uri.parse('$base$path'),
            headers: headers,
            body: jsonEncode(body),
          )
          .timeout(
            const Duration(seconds: 15),
          );

      return _decode(response);
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      throw ApiException(
        'Impossible de contacter le serveur.',
      );
    }
  }

  // ============================================================
  // PATCH
  // ============================================================

  static Future<dynamic> patch(
    String path,
    Map<String, dynamic> body,
  ) async {
    if (isOffline) {
      throw ApiException(
        'Cette opération nécessite une connexion internet.',
      );
    }

    try {
      final response = await http
          .patch(
            Uri.parse('$base$path'),
            headers: headers,
            body: jsonEncode(body),
          )
          .timeout(
            const Duration(seconds: 15),
          );

      final result = _decode(response);

      if (path == '/auth/profile/' &&
          result is Map) {
        user = Map<String, dynamic>.from(
          result,
        );

        await saveUser();
      }

      return result;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      throw ApiException(
        'Impossible de contacter le serveur.',
      );
    }
  }

  // ============================================================
  // DELETE
  // ============================================================

  static Future<dynamic> delete(
    String path,
  ) async {
    if (isOffline) {
      throw ApiException(
        'Cette opération nécessite une connexion internet.',
      );
    }

    try {
      final response = await http
          .delete(
            Uri.parse('$base$path'),
            headers: headers,
          )
          .timeout(
            const Duration(seconds: 15),
          );

      final result = _decode(response);

      return result ?? true;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      throw ApiException(
        'Impossible de contacter le serveur.',
      );
    }
  }

  // ============================================================
  // GET BYTES API
  // ============================================================

  static Future<Uint8List> getBytes(
    String path,
  ) async {
    if (isOffline) {
      throw ApiException(
        'Cette opération nécessite une connexion internet.',
      );
    }

    try {
      final response = await http
          .get(
            Uri.parse('$base$path'),
            headers: authHeaders,
          )
          .timeout(
            const Duration(seconds: 15),
          );

      if (response.statusCode >= 400) {
        throw ApiException(
          'Erreur ${response.statusCode}',
          response.statusCode,
        );
      }

      return response.bodyBytes;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      throw ApiException(
        'Impossible de contacter le serveur.',
      );
    }
  }

  // ============================================================
  // GET FILE BYTES
  //
  // Supporte :
  //   /media/profile.jpg
  //   media/profile.jpg
  //   http://...
  //   https://...
  // ============================================================

  static Future<Uint8List> getFileBytes(
    String value,
  ) async {
    if (isOffline) {
      throw ApiException(
        'Cette opération nécessite une connexion internet.',
      );
    }

    final url = fileUrl(value);

    if (url.isEmpty) {
      throw ApiException(
        'Adresse du fichier invalide.',
      );
    }

    try {
      debugPrint('GET FILE BYTES');

      debugPrint(
        'URL: '
        '$url',
      );

      final response = await http
          .get(
            Uri.parse(url),
            headers: authHeaders,
          )
          .timeout(
            const Duration(seconds: 20),
          );

      if (response.statusCode >= 400) {
        throw ApiException(
          'Erreur ${response.statusCode}',
          response.statusCode,
        );
      }

      if (response.bodyBytes.isEmpty) {
        throw ApiException(
          'Le fichier téléchargé est vide.',
        );
      }

      debugPrint('GET FILE BYTES SUCCESS');

      debugPrint(
        'BYTES: '
        '${response.bodyBytes.length}',
      );

      return response.bodyBytes;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      debugPrint('GET FILE BYTES ERROR');
      debugPrint('$e');

      throw ApiException(
        'Impossible de télécharger le fichier.',
      );
    }
  }

  // ============================================================
  // GET FILE BY URL
  //
  // Compatibilité avec ProfileScreen :
  // Api.getFileByUrl(photo)
  //
  // Miasa amin'ny URL relative na absolute.
  // ============================================================

  static Future<Uint8List> getFileByUrl(
    String value,
  ) async {
    return getFileBytes(value);
  }

  // ============================================================
  // POST MULTIPART
  // ============================================================

  static Future<dynamic> postMultipart(
    String path, {
    required Map<String, dynamic> payload,
    Uint8List? photoBytes,
    String? photoName,
  }) async {
    if (isOffline) {
      throw ApiException(
        'Cette opération nécessite une connexion internet.',
      );
    }

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$base$path'),
      );

      if (token != null && token!.isNotEmpty) {
        request.headers['Authorization'] =
            'Bearer $token';
      }

      payload.forEach(
        (key, value) {
          if (value != null) {
            request.fields[key] =
                value.toString();
          }
        },
      );

      if (photoBytes != null &&
          photoBytes.isNotEmpty) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'photo',
            photoBytes,
            filename:
                photoName ?? 'profile.jpg',
          ),
        );
      }

      final streamedResponse =
          await request.send().timeout(
                const Duration(seconds: 30),
              );

      final response =
          await http.Response.fromStream(
        streamedResponse,
      );

      return _decode(response);
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      throw ApiException(
        'Impossible de contacter le serveur.',
      );
    }
  }

  // ============================================================
  // PATCH MULTIPART
  // ============================================================

  static Future<dynamic> patchMultipart(
    String path, {
    required Map<String, dynamic> payload,
    Uint8List? photoBytes,
    String? photoName,
  }) async {
    if (isOffline) {
      throw ApiException(
        'Cette opération nécessite une connexion internet.',
      );
    }

    try {
      final request = http.MultipartRequest(
        'PATCH',
        Uri.parse('$base$path'),
      );

      if (token != null && token!.isNotEmpty) {
        request.headers['Authorization'] =
            'Bearer $token';
      }

      payload.forEach(
        (key, value) {
          if (value != null) {
            request.fields[key] =
                value.toString();
          }
        },
      );

      if (photoBytes != null &&
          photoBytes.isNotEmpty) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'photo',
            photoBytes,
            filename:
                photoName ?? 'profile.jpg',
          ),
        );
      }

      final streamedResponse =
          await request.send().timeout(
                const Duration(seconds: 30),
              );

      final response =
          await http.Response.fromStream(
        streamedResponse,
      );

      final result = _decode(response);

      if (path == '/auth/profile/' &&
          result is Map) {
        user = Map<String, dynamic>.from(
          result,
        );

        await saveUser();
      }

      return result;
    } catch (e) {
      if (e is ApiException) {
        rethrow;
      }

      throw ApiException(
        'Impossible de contacter le serveur.',
      );
    }
  }

  // ============================================================
  // FILE URL
  // ============================================================

  static String fileUrl(
    String? value,
  ) {
    if (value == null || value.isEmpty) {
      return '';
    }

    final uri = Uri.tryParse(value);

    if (uri != null && uri.hasScheme) {
      return value;
    }

    final baseUri = Uri.parse(base);

    final root =
        '${baseUri.scheme}://${baseUri.authority}';

    if (value.startsWith('/')) {
      return '$root$value';
    }

    return '$root/$value';
  }

  // ============================================================
  // QUEUE COUNT
  // ============================================================

  static int get pending {
    return (_p.getStringList('queue') ?? []).length;
  }

  // ============================================================
  // POST QUEUED
  // ============================================================

  static Future<dynamic> postQueued(
    String path,
    Map<String, dynamic> body,
  ) async {
    // ----------------------------------------------------------
    // OFFLINE
    // ----------------------------------------------------------

    if (isOffline) {
      await _addToQueue(
        path,
        body,
      );

      return null;
    }

    // ----------------------------------------------------------
    // ONLINE
    // ----------------------------------------------------------

    try {
      return await post(
        path,
        body,
      );
    } on ApiException catch (e) {
      if (e.code != null) {
        rethrow;
      }

      await _addToQueue(
        path,
        body,
      );

      return null;
    } catch (_) {
      await _addToQueue(
        path,
        body,
      );

      return null;
    }
  }

  // ============================================================
  // ADD TO QUEUE
  // ============================================================

  static Future<void> _addToQueue(
    String path,
    Map<String, dynamic> body,
  ) async {
    final queue =
        _p.getStringList('queue') ?? [];

    queue.add(
      jsonEncode({
        'path': path,
        'body': body,
      }),
    );

    await _p.setStringList(
      'queue',
      queue,
    );

    debugPrint('QUEUE ADD');

    debugPrint(
      'PATH: '
      '$path',
    );

    debugPrint(
      'PENDING: '
      '${queue.length}',
    );
  }

  // ============================================================
  // SYNC QUEUE
  // ============================================================

  static Future<int> sync() async {
    if (isOffline) {
      debugPrint(
        'SYNC QUEUE SKIPPED: OFFLINE',
      );

      return 0;
    }

    final queue =
        _p.getStringList('queue') ?? [];

    if (queue.isEmpty) {
      return 0;
    }

    final remaining = <String>[];

    var done = 0;

    debugPrint('================================================');
    debugPrint('SYNC QUEUE START');

    debugPrint(
      'PENDING: '
      '${queue.length}',
    );

    debugPrint('================================================');

    for (final item in queue) {
      try {
        final data = jsonDecode(item);

        if (data is! Map) {
          continue;
        }

        final path =
            data['path']?.toString();

        final rawBody =
            data['body'];

        if (path == null ||
            path.isEmpty ||
            rawBody is! Map) {
          continue;
        }

        await post(
          path,
          Map<String, dynamic>.from(
            rawBody,
          ),
        );

        done++;

        debugPrint(
          'QUEUE SYNC SUCCESS: '
          '$path',
        );
      } on ApiException catch (e) {
        remaining.add(item);

        debugPrint('QUEUE SYNC ERROR');
        debugPrint(e.message);
      } catch (e) {
        remaining.add(item);

        debugPrint(
          'QUEUE SYNC NETWORK ERROR',
        );

        debugPrint('$e');
      }
    }

    await _p.setStringList(
      'queue',
      remaining,
    );

    debugPrint('================================================');
    debugPrint('SYNC QUEUE FINISHED');

    debugPrint(
      'DONE: '
      '$done',
    );

    debugPrint(
      'REMAINING: '
      '${remaining.length}',
    );

    debugPrint('================================================');

    return done;
  }
}