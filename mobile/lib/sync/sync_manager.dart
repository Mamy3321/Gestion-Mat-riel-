import '../api.dart';
import '../repositories/emprunt_repository.dart';
import '../repositories/materiel_repository.dart';
import '../repositories/notification_repository.dart';
import '../repositories/projet_repository.dart';
import 'sync_queue.dart';

class SyncManager {
  SyncManager._();

  static final SyncManager instance =
      SyncManager._();

  bool _running = false;

  bool get isRunning => _running;

  // ============================================================
  // SYNCHRONISATION COMPLÈTE
  // ============================================================

  Future<SyncResult> sync() async {
    // ==========================================================
    // OFFLINE
    // ==========================================================
    //
    // Raha offline session:
    // - tsy misy JWT
    // - tsy miantso serveur
    // - SQLite ihany no ampiasaina
    //
    // Izany no tena ilaina amin'ny login offline.
    // ==========================================================

    if (Api.isOffline) {
      return const SyncResult(
        success: true,
        materiels: 0,
        projets: 0,
        emprunts: 0,
        notifications: 0,
        uploaded: 0,
        failed: 0,
        message:
            'Mode hors ligne : synchronisation serveur ignorée.',
      );
    }

    // ==========================================================
    // SYNCHRONISATION DEJA EN COURS
    // ==========================================================

    if (_running) {
      return const SyncResult(
        success: false,
        materiels: 0,
        projets: 0,
        emprunts: 0,
        notifications: 0,
        uploaded: 0,
        failed: 0,
        message:
            'Synchronisation déjà en cours.',
      );
    }

    // ==========================================================
    // AUTHENTIFICATION
    // ==========================================================

    if (Api.token == null ||
        Api.token!.isEmpty) {
      return const SyncResult(
        success: false,
        materiels: 0,
        projets: 0,
        emprunts: 0,
        notifications: 0,
        uploaded: 0,
        failed: 0,
        message:
            'Utilisateur non authentifié.',
      );
    }

    _running = true;

    var materiels = 0;
    var projets = 0;
    var emprunts = 0;
    var notifications = 0;

    var uploaded = 0;
    var failed = 0;

    final errors = <String>[];

    try {
      // ==========================================================
      // 1. SQLITE → SERVEUR
      // ==========================================================

      final uploadResult =
          await _uploadPendingOperations();

      uploaded =
          uploadResult.uploaded;

      failed =
          uploadResult.failed;

      errors.addAll(
        uploadResult.errors,
      );

      // ==========================================================
      // 2. SERVEUR → SQLITE
      // ==========================================================

      try {
        materiels =
            await MaterielRepository
                .instance
                .syncFromServer();
      } catch (e) {
        errors.add(
          'Matériels: $e',
        );
      }

      try {
        projets =
            await ProjetRepository
                .instance
                .syncFromServer();
      } catch (e) {
        errors.add(
          'Projets: $e',
        );
      }

      try {
        emprunts =
            await EmpruntRepository
                .instance
                .syncFromServer();
      } catch (e) {
        errors.add(
          'Emprunts: $e',
        );
      }

      try {
        notifications =
            await NotificationRepository
                .instance
                .syncFromServer();
      } catch (e) {
        errors.add(
          'Notifications: $e',
        );
      }

      // ==========================================================
      // 3. NETTOYAGE
      // ==========================================================

      await SyncQueue.instance
          .clearCompleted();

      // ==========================================================
      // 4. RESULTAT
      // ==========================================================

      if (errors.isEmpty) {
        return SyncResult(
          success: true,
          materiels: materiels,
          projets: projets,
          emprunts: emprunts,
          notifications: notifications,
          uploaded: uploaded,
          failed: failed,
          message:
              'Synchronisation terminée.',
        );
      }

      return SyncResult(
        success: false,
        materiels: materiels,
        projets: projets,
        emprunts: emprunts,
        notifications: notifications,
        uploaded: uploaded,
        failed: failed,
        message:
            'Synchronisation partiellement terminée.',
        errors: errors,
      );
    } finally {
      _running = false;
    }
  }

  // ============================================================
  // ENVOI DES OPERATIONS EN ATTENTE
  // ============================================================

  Future<_UploadResult>
      _uploadPendingOperations() async {
    var uploaded = 0;
    var failed = 0;

    final errors = <String>[];

    final queue =
        await SyncQueue.instance.pending(
      limit: 50,
    );

    for (final item in queue) {
      final queueId =
          _parseInt(item['id']);

      if (queueId == null) {
        continue;
      }

      final endpoint =
          item['endpoint']?.toString();

      final method =
          item['method']?.toString();

      final operation =
          item['operation']?.toString();

      final localId =
          _parseInt(item['local_id']);

      if (endpoint == null ||
          endpoint.isEmpty ||
          method == null ||
          method.isEmpty) {
        await SyncQueue.instance
            .markFailed(
          queueId,
          'Opération de synchronisation invalide.',
        );

        if (localId != null) {
          await _markLocalOperationFailed(
            operation: operation,
            localId: localId,
          );
        }

        failed++;

        errors.add(
          'Opération #$queueId invalide.',
        );

        continue;
      }

      final payload =
          SyncQueue.instance
              .decodePayload(item);

      await SyncQueue.instance
          .markSyncing(queueId);

      try {
        final response =
            await _sendOperation(
          method: method,
          endpoint: endpoint,
          payload: payload,
        );

        // --------------------------------------------------------
        // SERVEUR OK
        // --------------------------------------------------------

        await SyncQueue.instance
            .markCompleted(queueId);

        if (localId != null) {
          await _markLocalOperationSuccess(
            operation: operation,
            localId: localId,
            response: response,
          );
        }

        uploaded++;
      } on ApiException catch (e) {
        // --------------------------------------------------------
        // ERREUR HTTP
        // --------------------------------------------------------

        await SyncQueue.instance
            .markFailed(
          queueId,
          e.message,
        );

        if (localId != null) {
          await _markLocalOperationFailed(
            operation: operation,
            localId: localId,
          );
        }

        failed++;

        errors.add(
          'Opération #$queueId: '
          '${e.message}',
        );

        break;
      } catch (_) {
        // --------------------------------------------------------
        // ERREUR RESEAU
        // --------------------------------------------------------

        // On ne détruit pas l'opération.
        // Elle pourra être resynchronisée plus tard.

        await SyncQueue.instance
            .markFailed(
          queueId,
          'Impossible de contacter le serveur.',
        );

        if (localId != null) {
          await _markLocalOperationFailed(
            operation: operation,
            localId: localId,
          );
        }

        failed++;

        errors.add(
          'Opération #$queueId: '
          'Impossible de contacter le serveur.',
        );

        break;
      }
    }

    return _UploadResult(
      uploaded: uploaded,
      failed: failed,
      errors: errors,
    );
  }

  // ============================================================
  // ENVOI HTTP
  // ============================================================

  Future<dynamic> _sendOperation({
    required String method,
    required String endpoint,
    Map<String, dynamic>? payload,
  }) async {
    final normalizedMethod =
        method.trim().toUpperCase();

    switch (normalizedMethod) {
      case 'POST':
        return Api.post(
          endpoint,
          payload ?? {},
        );

      case 'PUT':
        return Api.put(
          endpoint,
          payload ?? {},
        );

      case 'PATCH':
        return Api.patch(
          endpoint,
          payload ?? {},
        );

      case 'DELETE':
        return Api.delete(
          endpoint,
        );

      default:
        throw ApiException(
          'Méthode HTTP non supportée: '
          '$normalizedMethod',
        );
    }
  }

  // ============================================================
  // SUCCES LOCAL
  // ============================================================

  Future<void> _markLocalOperationSuccess({
    required String? operation,
    required int localId,
    dynamic response,
  }) async {
    if (operation == 'emprunt_start' ||
        operation == 'emprunt_return') {
      Map<String, dynamic>? serverData;

      if (response is Map) {
        serverData =
            Map<String, dynamic>.from(
          response,
        );

        final nested =
            response['emprunt'];

        if (nested is Map) {
          serverData =
              Map<String, dynamic>.from(
            nested,
          );
        }
      }

      await EmpruntRepository
          .instance
          .markSynced(
        localId: localId,
        serverData: serverData,
      );
    }
  }

  // ============================================================
  // ECHEC LOCAL
  // ============================================================

  Future<void> _markLocalOperationFailed({
    required String? operation,
    required int localId,
  }) async {
    if (operation == 'emprunt_start' ||
        operation == 'emprunt_return') {
      await EmpruntRepository
          .instance
          .markSyncFailed(
        localId,
      );
    }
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
}

// ===============================================================
// RESULTAT INTERNE
// ===============================================================

class _UploadResult {
  final int uploaded;
  final int failed;
  final List<String> errors;

  const _UploadResult({
    required this.uploaded,
    required this.failed,
    required this.errors,
  });
}

// ===============================================================
// RESULTAT GLOBAL
// ===============================================================

class SyncResult {
  final bool success;

  final int materiels;
  final int projets;
  final int emprunts;
  final int notifications;

  final int uploaded;
  final int failed;

  final String message;

  final List<String> errors;

  const SyncResult({
    required this.success,
    required this.materiels,
    required this.projets,
    required this.emprunts,
    required this.notifications,
    required this.uploaded,
    required this.failed,
    required this.message,
    this.errors = const [],
  });

  int get total =>
      materiels +
      projets +
      emprunts +
      notifications;

  int get totalDownloaded =>
      total;

  bool get hasErrors =>
      errors.isNotEmpty;
}