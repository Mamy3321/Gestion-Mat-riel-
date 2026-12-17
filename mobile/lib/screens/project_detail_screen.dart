import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../api.dart';
import '../repositories/materiel_repository.dart';
import '../repositories/projet_repository.dart';
import '../widgets.dart';
import 'qr_scanner_screen.dart';

class ProjectDetailScreen extends StatefulWidget {
  final int id;

  const ProjectDetailScreen({
    super.key,
    required this.id,
  });

  @override
  State<ProjectDetailScreen> createState() =>
      _ProjectDetailScreenState();
}

class _ProjectDetailScreenState
    extends State<ProjectDetailScreen> {
  late Future<dynamic> _future = _fetch();

  // ============================================================
  // OFFLINE RESERVATION STATUS
  // ============================================================

  final Map<int, String> _offlineReservationStatuses =
      <int, String>{};

  // ============================================================
  // FETCH PROJECT
  // ============================================================

  Future<dynamic> _fetch() async {
    Map<String, dynamic>? project;

    // ==========================================================
    // ONLINE : SERVEUR PRIORITAIRE
    // ==========================================================

    if (!Api.isOffline) {
      // 1. Récupération directe du détail depuis le serveur.
      try {
        final Map<String, dynamic>? online =
            await ProjetRepository.instance
                .syncDetailFromServer(widget.id);

        if (online != null && online.isNotEmpty) {
          project = Map<String, dynamic>.from(
            online,
          );
        }
      } catch (_) {}

      // 2. Deuxième tentative directe API.
      if (project == null || project.isEmpty) {
        try {
          final result = await Api.get(
            '/projets/${widget.id}/',
            cache: false,
          );

          if (result is Map && result.isNotEmpty) {
            project = Map<String, dynamic>.from(
              result,
            );
          }
        } catch (_) {}
      }
    }

    // ==========================================================
    // SQLITE
    // ==========================================================

    if (project == null || project.isEmpty) {
      try {
        final Map<String, dynamic>? local =
            await ProjetRepository.instance
                .getLocalDetailByServerId(widget.id);

        if (local != null && local.isNotEmpty) {
          project = Map<String, dynamic>.from(
            local,
          );
        }
      } catch (_) {}
    }

    if (project == null || project.isEmpty) {
      if (Api.isOffline) {
        throw Exception(
          'Projet indisponible hors ligne.',
        );
      }

      throw Exception(
        'Impossible de charger le projet.',
      );
    }

    // ==========================================================
    // APPLICATION DES STATUTS OFFLINE LOCAUX
    // ==========================================================

    _applyOfflineReservationStatuses(
      project,
    );

    return project;
  }

  // ============================================================
  // APPLY OFFLINE RESERVATION STATUSES
  // ============================================================

  void _applyOfflineReservationStatuses(
    Map<String, dynamic> project,
  ) {
    if (_offlineReservationStatuses.isEmpty) {
      return;
    }

    final reservations =
        project['reservations'];

    if (reservations is! List) {
      return;
    }

    for (final raw in reservations) {
      if (raw is! Map) {
        continue;
      }

      final reservation =
          Map<String, dynamic>.from(raw);

      final id = int.tryParse(
        reservation['id']?.toString() ?? '',
      );

      if (id == null) {
        continue;
      }

      final localStatus =
          _offlineReservationStatuses[id];

      if (localStatus == null ||
          localStatus.isEmpty) {
        continue;
      }

      reservation['statut'] = localStatus;

      final index =
          reservations.indexOf(raw);

      if (index >= 0) {
        reservations[index] = reservation;
      }
    }

    project['reservations'] = reservations;
  }

  // ============================================================
  // SAVE OFFLINE RESERVATION STATUS
  // ============================================================

  void _setOfflineReservationStatus(
    int reservationId,
    String status,
  ) {
    _offlineReservationStatuses[
        reservationId] = status;
  }

  // ============================================================
  // RELOAD PROJECT
  // ============================================================

  Future<dynamic> _reload() async {
    if (!mounted) {
      return null;
    }

    final future = _fetch();

    setState(() {
      _future = future;
    });

    try {
      return await future;
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // CHECK IF ALL RETURNS ARE FINISHED
  // ============================================================

  bool _allReservationsReturned(
    dynamic data,
  ) {
    if (data is! Map) {
      return false;
    }

    final project =
        Map<String, dynamic>.from(data);

    final reservations =
        project['reservations'] is List
            ? project['reservations'] as List
            : const [];

    final activeReservations = reservations
        .whereType<Map>()
        .map(
          (raw) => Map<String, dynamic>.from(raw),
        )
        .where(
          (reservation) =>
              _reservationStatus(
                reservation['statut'],
              ) !=
              'annulee',
        )
        .toList();

    if (activeReservations.isEmpty) {
      return false;
    }

    return activeReservations.every(
      (reservation) =>
          _reservationStatus(
            reservation['statut'],
          ) ==
          'retournee',
    );
  }

  // ============================================================
  // AUTO CLOSE AFTER ALL RETURNS
  // ============================================================

  Future<void> _closeIfAllReturnsFinished() async {
    if (!mounted) {
      return;
    }

    try {
      final data = await _future;

      if (!mounted) {
        return;
      }

      if (_allReservationsReturned(data)) {
        Navigator.pop(
          context,
          true,
        );
      }
    } catch (_) {}
  }

  // ============================================================
  // DATE
  // ============================================================

  DateTime? _parseDateOnly(dynamic value) {
    if (value == null) {
      return null;
    }

    final text = value.toString().trim();

    if (text.isEmpty) {
      return null;
    }

    final datePart =
        text.length >= 10
            ? text.substring(0, 10)
            : text;

    final parsed =
        DateTime.tryParse(datePart);

    if (parsed == null) {
      return null;
    }

    return DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
    );
  }

  String _dateOnly(DateTime date) {
    final year =
        date.year.toString().padLeft(4, '0');
    final month =
        date.month.toString().padLeft(2, '0');
    final day =
        date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  String _displayDate(dynamic value) {
    final date =
        _parseDateOnly(value);

    if (date == null) {
      return '-';
    }

    final day =
        date.day.toString().padLeft(2, '0');
    final month =
        date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  // ============================================================
  // PROJECT STATUS
  // ============================================================

  String _projectStatus(dynamic value) {
    final raw =
        value?.toString().trim().toLowerCase() ?? '';

    switch (raw) {
      case 'preparation':
      case 'en_preparation':
      case 'en préparation':
        return 'preparation';

      case 'en_cours':
      case 'en cours':
        return 'en_cours';

      case 'termine':
      case 'terminé':
        return 'termine';

      case 'annule':
      case 'annulé':
        return 'annule';

      default:
        return 'preparation';
    }
  }

  String _projectStatusLabel(String status) {
    switch (status) {
      case 'preparation':
        return 'En préparation';
      case 'en_cours':
        return 'En cours';
      case 'termine':
        return 'Terminé';
      case 'annule':
        return 'Annulé';
      default:
        return 'Inconnu';
    }
  }

  Color _projectStatusColor(
    BuildContext context,
    String status,
  ) {
    final scheme =
        Theme.of(context).colorScheme;

    switch (status) {
      case 'preparation':
        return Colors.orange;
      case 'en_cours':
        return Colors.blue;
      case 'termine':
        return Colors.green;
      case 'annule':
        return scheme.error;
      default:
        return scheme.onSurfaceVariant;
    }
  }

  // ============================================================
  // RESERVATION STATUS
  // ============================================================

  String _reservationStatus(
    dynamic value,
  ) {
    final raw =
        value?.toString().trim().toLowerCase() ?? '';

    switch (raw) {
      case 'reservee':
      case 'réservée':
      case 'reserve':
        return 'reservee';

      case 'sortie':
        return 'sortie';

      case 'retournee':
      case 'retournée':
        return 'retournee';

      case 'annulee':
      case 'annulée':
        return 'annulee';

      default:
        return raw;
    }
  }

  String _reservationStatusLabel(
    String status,
  ) {
    switch (_reservationStatus(status)) {
      case 'reservee':
        return 'Réservée';
      case 'sortie':
        return 'Sortie';
      case 'retournee':
        return 'Retournée';
      case 'annulee':
        return 'Annulée';
      default:
        return status.isEmpty
            ? 'Inconnu'
            : status;
    }
  }

  Color _reservationStatusColor(
    BuildContext context,
    String status,
  ) {
    final scheme =
        Theme.of(context).colorScheme;

    switch (_reservationStatus(status)) {
      case 'reservee':
        return Colors.blue;
      case 'sortie':
        return Colors.orange;
      case 'retournee':
        return Colors.green;
      case 'annulee':
        return scheme.error;
      default:
        return scheme.onSurfaceVariant;
    }
  }

  // ============================================================
  // MATERIAL
  // ============================================================

  Map<String, dynamic> _materialFromReservation(
    Map<String, dynamic> reservation,
  ) {
    final material =
        reservation['materiel'];

    if (material is Map) {
      return Map<String, dynamic>.from(
        material,
      );
    }

    return <String, dynamic>{};
  }

  String _materialName(
    Map<String, dynamic> material,
    Map<String, dynamic> reservation,
  ) {
    final name =
        material['nom']?.toString().trim();

    if (name != null && name.isNotEmpty) {
      return name;
    }

    final fallback =
        reservation['materiel_nom']
            ?.toString()
            .trim();

    if (fallback != null &&
        fallback.isNotEmpty) {
      return fallback;
    }

    return 'Matériel';
  }

  String _materialQr(
    Map<String, dynamic> material,
    Map<String, dynamic> reservation,
  ) {
    final qr =
        material['qr_code']
            ?.toString()
            .trim();

    if (qr != null && qr.isNotEmpty) {
      return qr;
    }

    return reservation['materiel_qr_code']
            ?.toString()
            .trim() ??
        '';
  }

  int? _reservationId(
    Map<String, dynamic> reservation,
  ) {
    return int.tryParse(
      reservation['id']?.toString() ?? '',
    );
  }

  List<Map<String, dynamic>> _directAccessories(
    Map<String, dynamic> material,
  ) {
    final raw =
        material['accessoires'];

    if (raw is! List) {
      return [];
    }

    return raw
        .whereType<Map>()
        .map(
          (item) =>
              Map<String, dynamic>.from(item),
        )
        .toList();
  }

  // ============================================================
  // EQUIPMENT
  // ============================================================

  List<Map<String, dynamic>> _flattenEquipment(
    Map<String, dynamic> material,
  ) {
    final result =
        <Map<String, dynamic>>[];

    void walk(
      Map<String, dynamic> item,
    ) {
      result.add(item);

      final children =
          item['accessoires'];

      if (children is! List) {
        return;
      }

      for (final child in children) {
        if (child is Map) {
          walk(
            Map<String, dynamic>.from(
              child,
            ),
          );
        }
      }
    }

    walk(material);

    return result;
  }

  // ============================================================
  // LOAD MATERIAL DETAIL
  // ============================================================

  Future<Map<String, dynamic>?> _loadMaterialDetail(
    Map<String, dynamic> reservation,
  ) async {
    final material =
        reservation['materiel'];

    int? materialId;

    if (material is Map) {
      materialId = int.tryParse(
        material['id']?.toString() ?? '',
      );
    } else if (material != null) {
      materialId = int.tryParse(
        material.toString(),
      );
    }

    materialId ??= int.tryParse(
      reservation['materiel_id']
              ?.toString() ??
          '',
    );

    if (materialId == null) {
      return null;
    }

    // ==========================================================
    // ONLINE : SERVEUR PRIORITAIRE
    // ==========================================================

    if (!Api.isOffline) {
      try {
        final result = await Api.get(
          '/materiels/$materialId/',
          cache: false,
        );

        if (result is Map &&
            result.isNotEmpty) {
          return Map<String, dynamic>.from(
            result,
          );
        }
      } catch (_) {}
    }

    // ==========================================================
    // SQLITE
    // ==========================================================

    try {
      final localMaterial =
          await MaterielRepository.instance
              .getLocalByServerId(
        materialId,
      );

      if (localMaterial != null) {
        Map<String, dynamic> localData =
            <String, dynamic>{};

        final rawData =
            localMaterial['donnees'];

        if (rawData is String &&
            rawData.trim().isNotEmpty) {
          try {
            final decoded =
                jsonDecode(rawData);

            if (decoded is Map) {
              localData =
                  Map<String, dynamic>.from(
                decoded,
              );
            }
          } catch (_) {}
        }

        if (localData.isEmpty) {
          localData =
              <String, dynamic>{
            'id':
                localMaterial['server_id'],
            'nom':
                localMaterial['nom'],
            'categorie':
                localMaterial['categorie'],
            'categorie_nom':
                localMaterial[
                    'categorie_nom'],
            'marque':
                localMaterial['marque'],
            'modele':
                localMaterial['modele'],
            'numero_serie':
                localMaterial[
                    'numero_serie'],
            'qr_code':
                localMaterial['qr_code'],
            'statut':
                localMaterial['statut'],
            'etat':
                localMaterial['etat'],
            'loue_a_tiers':
                (localMaterial[
                            'loue_a_tiers'] ??
                        0) ==
                    1,
            'kit_parent':
                localMaterial[
                    'kit_parent'],
          };
        }

        // ========================================================
        // ACCESSOIRES SQLITE
        // ========================================================

        final children =
            await MaterielRepository.instance
                .getLocalChildren(
          materialId,
        );

        if (children.isNotEmpty) {
          localData['accessoires'] =
              children.map((child) {
            final childData =
                <String, dynamic>{
              'id':
                  child['server_id'],
              'nom':
                  child['nom'],
              'categorie':
                  child['categorie'],
              'categorie_nom':
                  child['categorie_nom'],
              'marque':
                  child['marque'],
              'modele':
                  child['modele'],
              'numero_serie':
                  child['numero_serie'],
              'qr_code':
                  child['qr_code'],
              'statut':
                  child['statut'],
              'etat':
                  child['etat'],
              'loue_a_tiers':
                  (child[
                              'loue_a_tiers'] ??
                          0) ==
                      1,
              'kit_parent':
                  child['kit_parent'],
            };

            final childRaw =
                child['donnees'];

            if (childRaw is String &&
                childRaw.trim().isNotEmpty) {
              try {
                final decoded =
                    jsonDecode(childRaw);

                if (decoded is Map) {
                  childData.addAll(
                    Map<String, dynamic>.from(
                      decoded,
                    ),
                  );

                  childData['qr_code'] =
                      child['qr_code'];
                }
              } catch (_) {}
            }

            return childData;
          }).toList();
        }

        localData['id'] ??=
            localMaterial['server_id'];

        localData['nom'] ??=
            localMaterial['nom'];

        localData['qr_code'] ??=
            localMaterial['qr_code'];

        return localData;
      }
    } catch (_) {}

    // ==========================================================
    // OFFLINE FALLBACK
    // ==========================================================

    if (Api.isOffline) {
      if (material is Map) {
        return Map<String, dynamic>.from(
          material,
        );
      }

      return null;
    }

    return null;
  }

  // ============================================================
  // QR SCANNER
  // ============================================================

  Future<String?> _scanQr({
    required String title,
  }) async {
    if (!mounted) {
      return null;
    }

    final result =
        await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            QrScannerScreen(
          title: title,
        ),
      ),
    );

    if (!mounted) {
      return null;
    }

    return result?.trim();
  }

  // ============================================================
  // CONTROLE MANUEL DES EQUIPEMENTS
  // ============================================================

  Future<bool> _verifyEquipmentList({
    required List<Map<String, dynamic>>
        equipment,
    required String operation,
  }) async {
    if (equipment.isEmpty) {
      return true;
    }

    if (!mounted) {
      return false;
    }

    final checked = <int>{};

    final result =
        await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (
            dialogContext,
            setDialogState,
          ) {
            final allChecked =
                checked.length ==
                    equipment.length;

            return AlertDialog(
              title: Row(
                children: [
                  Icon(
                    operation == 'Sortie'
                        ? Icons
                            .inventory_2_outlined
                        : Icons
                            .assignment_return_outlined,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Contrôle de $operation',
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 520,
                child:
                    SingleChildScrollView(
                  child: Column(
                    mainAxisSize:
                        MainAxisSize.min,
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      Text(
                        'Contrôlez physiquement chaque élément '
                        'du matériel, puis cochez-le.',
                        style: TextStyle(
                          color: Theme.of(
                            dialogContext,
                          )
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(
                        height: 14,
                      ),
                      Container(
                        width:
                            double.infinity,
                        padding:
                            const EdgeInsets
                                .all(12),
                        decoration:
                            BoxDecoration(
                          color: Theme.of(
                            dialogContext,
                          )
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius:
                              BorderRadius
                                  .circular(
                            12,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              allChecked
                                  ? Icons
                                      .check_circle_outline
                                  : Icons
                                      .checklist_outlined,
                              color: allChecked
                                  ? Colors
                                      .green
                                  : Theme.of(
                                      dialogContext,
                                    )
                                      .colorScheme
                                      .primary,
                            ),
                            const SizedBox(
                              width: 10,
                            ),
                            Expanded(
                              child: Text(
                                '${checked.length} / '
                                '${equipment.length} '
                                'élément(s) contrôlé(s)',
                                style:
                                    const TextStyle(
                                  fontWeight:
                                      FontWeight
                                          .w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(
                        height: 12,
                      ),
                      ...equipment
                          .asMap()
                          .entries
                          .map(
                        (entry) {
                          final index =
                              entry.key;
                          final item =
                              entry.value;

                          final rawName =
                              item['nom']
                                  ?.toString()
                                  .trim();

                          final name =
                              rawName != null &&
                                      rawName
                                          .isNotEmpty
                                  ? rawName
                                  : 'Équipement '
                                      '${index + 1}';

                          final rawQr =
                              item['qr_code']
                                  ?.toString()
                                  .trim();

                          final hasQr =
                              rawQr != null &&
                                  rawQr
                                      .isNotEmpty;

                          final isChecked =
                              checked
                                  .contains(
                            index,
                          );

                          return Container(
                            margin:
                                const EdgeInsets
                                    .only(
                              bottom: 8,
                            ),
                            decoration:
                                BoxDecoration(
                              border:
                                  Border.all(
                                color: isChecked
                                    ? Theme.of(
                                        dialogContext,
                                      )
                                        .colorScheme
                                        .primary
                                    : Theme.of(
                                        dialogContext,
                                      )
                                        .dividerColor,
                              ),
                              borderRadius:
                                  BorderRadius
                                      .circular(
                                12,
                              ),
                              color: isChecked
                                  ? Theme.of(
                                      dialogContext,
                                    )
                                      .colorScheme
                                      .primary
                                      .withValues(
                                        alpha:
                                            0.06,
                                      )
                                  : null,
                            ),
                            child:
                                CheckboxListTile(
                              value:
                                  isChecked,
                              controlAffinity:
                                  ListTileControlAffinity
                                      .leading,
                              contentPadding:
                                  const EdgeInsets
                                      .symmetric(
                                horizontal:
                                    12,
                                vertical: 4,
                              ),
                              onChanged:
                                  (value) {
                                setDialogState(
                                  () {
                                    if (value ==
                                        true) {
                                      checked.add(
                                        index,
                                      );
                                    } else {
                                      checked.remove(
                                        index,
                                      );
                                    }
                                  },
                                );
                              },
                              title: Text(
                                name,
                                style:
                                    const TextStyle(
                                  fontWeight:
                                      FontWeight
                                          .w700,
                                ),
                              ),
                              subtitle:
                                  Text(
                                hasQr
                                    ? 'QR Code disponible — '
                                      'contrôle manuel'
                                    : 'Sans QR Code — '
                                      'contrôle manuel',
                              ),
                              secondary:
                                  Icon(
                                hasQr
                                    ? Icons
                                        .qr_code_2_outlined
                                    : Icons
                                        .inventory_2_outlined,
                                color: isChecked
                                    ? Theme.of(
                                        dialogContext,
                                      )
                                        .colorScheme
                                        .primary
                                    : Theme.of(
                                        dialogContext,
                                      )
                                        .colorScheme
                                        .onSurfaceVariant,
                              ),
                            ),
                          );
                        },
                      ),
                      if (allChecked) ...[
                        const SizedBox(
                          height: 4,
                        ),
                        Container(
                          width:
                              double.infinity,
                          padding:
                              const EdgeInsets
                                  .all(12),
                          decoration:
                              BoxDecoration(
                            color: Colors
                                .green
                                .withValues(
                              alpha: 0.10,
                            ),
                            borderRadius:
                                BorderRadius
                                    .circular(
                              12,
                            ),
                          ),
                          child: const Row(
                            crossAxisAlignment:
                                CrossAxisAlignment
                                    .start,
                            children: [
                              Icon(
                                Icons
                                    .check_circle_outline,
                                color:
                                    Colors.green,
                              ),
                              SizedBox(
                                width: 10,
                              ),
                              Expanded(
                                child: Text(
                                  'Tous les équipements ont été '
                                  'contrôlés. Vous pouvez maintenant '
                                  'scanner le matériel principal.',
                                  style:
                                      TextStyle(
                                    fontWeight:
                                        FontWeight
                                            .w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      false,
                    );
                  },
                  child:
                      const Text('Annuler'),
                ),
                FilledButton.icon(
                  onPressed: allChecked
                      ? () {
                          Navigator.pop(
                            dialogContext,
                            true,
                          );
                        }
                      : null,
                  icon: const Icon(
                    Icons
                        .qr_code_scanner,
                  ),
                  label: const Text(
                    'Scanner le matériel',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    return result == true;
  }

  // ============================================================
  // VERIFICATION QR DU MATERIEL PRINCIPAL
  // ============================================================

  Future<bool> _verifyParentMaterialQr({
    required Map<String, dynamic>
        material,
    required Map<String, dynamic>
        reservation,
  }) async {
    if (!mounted) {
      return false;
    }

    final materialName =
        _materialName(
      material,
      reservation,
    );

    final expectedQr =
        _materialQr(
      material,
      reservation,
    );

    if (expectedQr.isEmpty) {
      toast(
        context,
        'QR Code du matériel principal introuvable.',
      );
      return false;
    }

    final normalizedExpected =
        expectedQr.trim().toUpperCase();

    while (mounted) {
      final scanned = await _scanQr(
        title: 'Scanner $materialName',
      );

      if (!mounted) {
        return false;
      }

      if (scanned == null ||
          scanned.isEmpty) {
        toast(
          context,
          'Contrôle annulé.',
        );
        return false;
      }

      final normalizedScanned =
          scanned.trim().toUpperCase();

      final localMaterial =
          await MaterielRepository
              .instance
              .getByQrCode(scanned);

      if (!mounted) {
        return false;
      }

      if (localMaterial == null) {
        final retry =
            await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text(
                'Matériel non disponible hors ligne',
              ),
              content: Text(
                'Le QR Code "$scanned" n’est pas présent '
                'dans les données locales.\n\n'
                'Veuillez synchroniser les données avant '
                'de contrôler ce matériel.',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      false,
                    );
                  },
                  child:
                      const Text('Annuler'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      true,
                    );
                  },
                  icon: const Icon(
                    Icons
                        .qr_code_scanner,
                  ),
                  label:
                      const Text('Rescanner'),
                ),
              ],
            );
          },
        );

        if (!mounted) {
          return false;
        }

        if (retry == true) {
          continue;
        }

        return false;
      }

      final localQr =
          localMaterial['qr_code']
              ?.toString()
              .trim();

      final normalizedLocalQr =
          localQr?.toUpperCase();

      if (normalizedScanned !=
              normalizedExpected ||
          normalizedLocalQr !=
              normalizedScanned) {
        final localName =
            localMaterial['nom']
                ?.toString()
                .trim();

        final retry =
            await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogContext) {
            return AlertDialog(
              title: const Text(
                'QR Code incorrect',
              ),
              content: Text(
                'Le QR Code scanné ne correspond pas '
                'au matériel principal.\n\n'
                'Matériel attendu : $materialName\n\n'
                'QR attendu : $expectedQr\n'
                'QR scanné : $scanned\n\n'
                'Matériel trouvé hors ligne : '
                '${localName?.isNotEmpty == true ? localName : 'Inconnu'}',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      false,
                    );
                  },
                  child:
                      const Text('Annuler'),
                ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      true,
                    );
                  },
                  icon: const Icon(
                    Icons
                        .qr_code_scanner,
                  ),
                  label:
                      const Text('Rescanner'),
                ),
              ],
            );
          },
        );

        if (!mounted) {
          return false;
        }

        if (retry == true) {
          continue;
        }

        return false;
      }

      if (!mounted) {
        return false;
      }

      toast(
        context,
        '$materialName contrôlé avec succès.',
      );

      return true;
    }

    return false;
  }

  // ============================================================
  // CONTROLE SORTIE
  // ============================================================

  Future<void> _controlSortie(
    Map<String, dynamic>
        reservation,
  ) async {
    if (!Api.canWrite) {
      toast(
        context,
        'Vous n’avez pas l’autorisation de faire une sortie.',
      );
      return;
    }

    final status =
        _reservationStatus(
      reservation['statut'],
    );

    if (status != 'reservee') {
      toast(
        context,
        'Cette réservation n’est plus en attente de sortie.',
      );
      await _reload();
      return;
    }

    final reservationId =
        _reservationId(reservation);

    if (reservationId == null) {
      toast(
        context,
        'Identifiant de réservation introuvable.',
      );
      return;
    }

    final material =
        await _loadMaterialDetail(
      reservation,
    );

    if (!mounted) {
      return;
    }

    if (material == null) {
      toast(
        context,
        'Impossible de récupérer le matériel.',
      );
      return;
    }

    final equipment =
        _flattenEquipment(material);

    if (equipment.isEmpty) {
      toast(
        context,
        'Aucun matériel à contrôler.',
      );
      return;
    }

    final checked =
        await _verifyEquipmentList(
      equipment: equipment,
      operation: 'Sortie',
    );

    if (!mounted || !checked) {
      return;
    }

    final parentVerified =
        await _verifyParentMaterialQr(
      material: material,
      reservation: reservation,
    );

    if (!mounted || !parentVerified) {
      return;
    }

    final parentQr =
        _materialQr(
      material,
      reservation,
    );

    if (parentQr.isEmpty) {
      toast(
        context,
        'QR Code du matériel principal introuvable.',
      );
      return;
    }

    // ==========================================================
    // OFFLINE : ENREGISTREMENT LOCAL + QUEUE
    // ==========================================================

    if (Api.isOffline) {
      try {
        await Api.postQueued(
          '/reservations/$reservationId/check-out/',
          {
            'qr_code': parentQr,
          },
        );

        _setOfflineReservationStatus(
          reservationId,
          'sortie',
        );

        if (!mounted) {
          return;
        }

        toast(
          context,
          'Sortie enregistrée hors ligne. '
          'Elle sera synchronisée dès le retour de la connexion.',
        );

        await _reload();
      } catch (_) {
        if (!mounted) {
          return;
        }

        toast(
          context,
          'Impossible d’enregistrer la sortie hors ligne.',
        );
      }

      return;
    }

    // ==========================================================
    // ONLINE
    // ==========================================================

    final result = await guard(
      context,
      () => Api.post(
        '/reservations/$reservationId/check-out/',
        {
          'qr_code': parentQr,
        },
      ),
    );

    if (!mounted) {
      return;
    }

    if (result != null) {
      toast(
        context,
        'Sortie enregistrée.',
      );

      await _reload();
    }
  }

  // ============================================================
  // CONTROLE RETOUR
  // ============================================================

  Future<void> _controlRetour(
    Map<String, dynamic>
        reservation,
  ) async {
    if (!Api.canWrite) {
      toast(
        context,
        'Vous n’avez pas l’autorisation de faire une entrée.',
      );
      return;
    }

    final status =
        _reservationStatus(
      reservation['statut'],
    );

    if (status != 'sortie') {
      toast(
        context,
        'Ce matériel n’est pas actuellement sorti.',
      );
      await _reload();
      return;
    }

    final reservationId =
        _reservationId(reservation);

    if (reservationId == null) {
      toast(
        context,
        'Identifiant de réservation introuvable.',
      );
      return;
    }

    final material =
        await _loadMaterialDetail(
      reservation,
    );

    if (!mounted) {
      return;
    }

    if (material == null) {
      toast(
        context,
        'Impossible de récupérer le matériel.',
      );
      return;
    }

    final equipment =
        _flattenEquipment(material);

    if (equipment.isEmpty) {
      toast(
        context,
        'Aucun matériel à contrôler.',
      );
      return;
    }

    // ==========================================================
    // 1. CHECKBOX
    // ==========================================================

    final checked =
        await _verifyEquipmentList(
      equipment: equipment,
      operation: 'Retour',
    );

    if (!mounted || !checked) {
      return;
    }

    // ==========================================================
    // 2. QR PARENT
    // ==========================================================

    final parentVerified =
        await _verifyParentMaterialQr(
      material: material,
      reservation: reservation,
    );

    if (!mounted || !parentVerified) {
      return;
    }

    // ==========================================================
    // 3. ETAT RETOUR
    // ==========================================================

    String selectedEtat = 'bon';

    final notesController =
        TextEditingController();

    final returnFormResult =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (
            dialogContext,
            setDialogState,
          ) {
            return AlertDialog(
              title: const Text(
                'État du matériel',
              ),
              content:
                  SingleChildScrollView(
                child: Column(
                  mainAxisSize:
                      MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<
                        String>(
                      initialValue:
                          selectedEtat,
                      decoration:
                          const InputDecoration(
                        labelText: 'État',
                        border:
                            OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'bon',
                          child:
                              Text('Bon'),
                        ),
                        DropdownMenuItem(
                          value: 'use',
                          child:
                              Text('Usé'),
                        ),
                        DropdownMenuItem(
                          value: 'hs',
                          child: Text(
                            'Hors service',
                          ),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }

                        setDialogState(() {
                          selectedEtat =
                              value;
                        });
                      },
                    ),
                    const SizedBox(
                      height: 14,
                    ),
                    TextField(
                      controller:
                          notesController,
                      maxLines: 4,
                      decoration:
                          const InputDecoration(
                        labelText: 'Notes',
                        hintText:
                            'Observation sur l’état du matériel...',
                        border:
                            OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      false,
                    );
                  },
                  child: const Text(
                    'Annuler',
                  ),
                ),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      true,
                    );
                  },
                  icon: const Icon(
                    Icons
                        .assignment_return_outlined,
                  ),
                  label: const Text(
                    'Enregistrer',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    final notes =
        notesController.text.trim();

    notesController.dispose();

    if (!mounted ||
        returnFormResult != true) {
      return;
    }

    final parentQr =
        _materialQr(
      material,
      reservation,
    );

    if (parentQr.isEmpty) {
      toast(
        context,
        'QR Code du matériel principal introuvable.',
      );
      return;
    }

    final payload =
        <String, dynamic>{
      'qr_code': parentQr,
      'etat': selectedEtat,
    };

    if (notes.isNotEmpty) {
      payload['notes'] = notes;
    }

    // ==========================================================
    // OFFLINE : ENREGISTREMENT LOCAL + QUEUE
    // ==========================================================

    if (Api.isOffline) {
      try {
        await Api.postQueued(
          '/reservations/$reservationId/check-in/',
          payload,
        );

        _setOfflineReservationStatus(
          reservationId,
          'retournee',
        );

        if (!mounted) {
          return;
        }

        toast(
          context,
          'Retour enregistré hors ligne. '
          'Il sera synchronisé dès le retour de la connexion.',
        );

        final data = await _reload();

        if (!mounted) {
          return;
        }

        if (_allReservationsReturned(data)) {
          Navigator.pop(
            context,
            true,
          );
        }
      } catch (_) {
        if (!mounted) {
          return;
        }

        toast(
          context,
          'Impossible d’enregistrer le retour hors ligne.',
        );
      }

      return;
    }

    // ==========================================================
    // ONLINE
    // ==========================================================

    final result = await guard(
      context,
      () => Api.post(
        '/reservations/$reservationId/check-in/',
        payload,
      ),
    );

    if (!mounted) {
      return;
    }

    if (result != null) {
      toast(
        context,
        'Retour enregistré.',
      );

      final data = await _reload();

      if (!mounted) {
        return;
      }

      if (_allReservationsReturned(data)) {
        Navigator.pop(
          context,
          true,
        );
      }
    }
  }

  // ============================================================
  // CANCEL RESERVATION
  // ============================================================

  Future<void> _cancelReservation(
    int reservationId,
  ) async {
    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Annuler la réservation ?',
          ),
          content: const Text(
            'Cette réservation sera marquée comme annulée.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  false,
                );
              },
              child: const Text(
                'Retour',
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  true,
                );
              },
              child: const Text(
                'Annuler la réservation',
              ),
            ),
          ],
        );
      },
    );

    if (!mounted ||
        confirmed != true) {
      return;
    }

    final result = await guard(
      context,
      () => Api.post(
        '/reservations/$reservationId/annuler/',
      ),
    );

    if (!mounted) {
      return;
    }

    if (result != null) {
      await _reload();
    }
  }

  // ============================================================
  // ADD MATERIAL
  // ============================================================

  Future<void> _addMaterial() async {
    if (!Api.canWrite) {
      toast(
        context,
        'Vous n’avez pas l’autorisation.',
      );
      return;
    }

    final data = await guard(
      context,
      () => Api.get(
        '/projets/${widget.id}/materiels-disponibles/',
        cache: false,
      ),
    );

    if (!mounted ||
        data == null) {
      return;
    }

    final list = data is List
        ? data
            .whereType<Map>()
            .map(
              (e) => Map<String, dynamic>.from(
                e,
              ),
            )
            .toList()
        : <Map<String, dynamic>>[];

    if (list.isEmpty) {
      toast(
        context,
        'Aucun matériel disponible pour cette période.',
      );
      return;
    }

    final selected = <int>{};

    final result =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (
            dialogContext,
            setDialogState,
          ) {
            return AlertDialog(
              title: const Text(
                'Ajouter du matériel',
              ),
              content: SizedBox(
                width: 600,
                height: 500,
                child: ListView.builder(
                  itemCount: list.length,
                  itemBuilder:
                      (context, index) {
                    final material =
                        list[index];

                    final id =
                        int.tryParse(
                      material['id']
                              ?.toString() ??
                          '',
                    );

                    final nom =
                        material['nom']
                                ?.toString() ??
                            'Matériel';

                    final categorie =
                        material[
                                    'categorie_nom']
                                ?.toString() ??
                            material[
                                    'categorie']
                                ?.toString() ??
                            '';

                    final statut =
                        material['statut']
                                ?.toString() ??
                            '';

                    final disponible =
                        material['disponible'] !=
                            false;

                    final conflits =
                        material['conflits']
                                is List
                            ? material[
                                    'conflits']
                                as List
                            : const [];

                    final disabled =
                        id == null ||
                            !disponible;

                    final materialId = id;

                    return CheckboxListTile(
                      value:
                          id != null &&
                              selected
                                  .contains(
                            id,
                          ),
                      enabled:
                          !disabled,
                      title: Text(nom),
                      subtitle: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment
                                .start,
                        children: [
                          if (categorie
                              .isNotEmpty)
                            Text(categorie),
                          if (statut
                              .isNotEmpty)
                            Padding(
                              padding:
                                  const EdgeInsets
                                      .only(
                                top: 4,
                              ),
                              child:
                                  StatutChip(
                                statut,
                              ),
                            ),
                          if (conflits
                              .isNotEmpty)
                            Padding(
                              padding:
                                  const EdgeInsets
                                      .only(
                                top: 6,
                              ),
                              child: Text(
                                _formatConflicts(
                                  conflits,
                                ),
                                style: TextStyle(
                                  color: Theme.of(
                                    context,
                                  )
                                      .colorScheme
                                      .error,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                      onChanged:
                          disabled
                              ? null
                              : (checked) {
                                  if (materialId ==
                                      null) {
                                    return;
                                  }

                                  setDialogState(
                                    () {
                                      if (checked ==
                                          true) {
                                        selected
                                            .add(
                                          materialId,
                                        );
                                      } else {
                                        selected
                                            .remove(
                                          materialId,
                                        );
                                      }
                                    },
                                  );
                                },
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(
                      dialogContext,
                      false,
                    );
                  },
                  child: const Text(
                    'Annuler',
                  ),
                ),
                FilledButton(
                  onPressed:
                      selected.isEmpty
                          ? null
                          : () {
                              Navigator.pop(
                                dialogContext,
                                true,
                              );
                            },
                  child: Text(
                    'Ajouter (${selected.length})',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted ||
        result != true) {
      return;
    }

    final resultPost =
        await guard(
      context,
      () => Api.post(
        '/projets/${widget.id}/ajouter-materiel/',
        {
          'materiel_ids':
              selected.toList(),
          'inclure_accessoires': true,
        },
      ),
    );

    if (!mounted) {
      return;
    }

    if (resultPost != null) {
      await _reload();

      if (!mounted) {
        return;
      }

      toast(
        context,
        'Matériel et accessoires ajoutés à la kit list.',
      );
    }
  }

  String _formatConflicts(
    List conflicts,
  ) {
    final messages =
        <String>[];

    for (final conflict in conflicts) {
      if (conflict is! Map) {
        continue;
      }

      final type =
          conflict['type']?.toString() ??
              '';

      final projet =
          conflict['projet']?.toString() ??
              '';

      final debut =
          conflict['date_debut']?.toString();

      final fin =
          conflict['date_fin']?.toString();

      if (projet.isNotEmpty) {
        messages.add(
          '$type : $projet'
          '${debut != null ? ' (${_displayDate(debut)}' : ''}'
          '${fin != null ? ' → ${_displayDate(fin)})' : ''}',
        );
      } else {
        messages.add(
          type.isEmpty
              ? 'Conflit de disponibilité'
              : type,
        );
      }
    }

    if (messages.isEmpty) {
      return 'Conflit de disponibilité';
    }

    return messages.join('\n');
  }

  // ============================================================
  // EDIT PROJECT
  // ============================================================

  Future<void> _edit(
    Map<String, dynamic> project,
  ) async {
    if (!Api.canWrite) {
      toast(
        context,
        'Vous n’avez pas l’autorisation.',
      );
      return;
    }

    final nom =
        TextEditingController(
      text:
          project['nom']?.toString() ??
              '',
    );

    final lieu =
        TextEditingController(
      text:
          project['lieu']?.toString() ??
              '',
    );

    DateTime? start =
        _parseDateOnly(
      project['date_debut'],
    );

    DateTime? end =
        _parseDateOnly(
      project['date_fin'],
    );

    final result =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) =>
          StatefulBuilder(
        builder: (
          dialogContext,
          setDialogState,
        ) {
          return AlertDialog(
            title: const Text(
              'Modifier le projet',
            ),
            content:
                SingleChildScrollView(
              child: Column(
                mainAxisSize:
                    MainAxisSize.min,
                children: [
                  TextField(
                    controller: nom,
                    decoration:
                        const InputDecoration(
                      labelText:
                          'Nom du projet',
                      border:
                          OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(
                    height: 12,
                  ),
                  TextField(
                    controller: lieu,
                    decoration:
                        const InputDecoration(
                      labelText: 'Lieu',
                      border:
                          OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(
                    height: 16,
                  ),
                  ListTile(
                    contentPadding:
                        EdgeInsets.zero,
                    leading:
                        const Icon(
                      Icons
                          .calendar_today_outlined,
                    ),
                    title:
                        const Text(
                      'Date de début',
                    ),
                    subtitle: Text(
                      start == null
                          ? '-'
                          : _displayDate(
                              start,
                            ),
                    ),
                    onTap: () async {
                      final picked =
                          await showDatePicker(
                        context:
                            dialogContext,
                        firstDate:
                            DateTime(2020),
                        lastDate:
                            DateTime.now()
                                .add(
                          const Duration(
                            days: 730,
                          ),
                        ),
                        initialDate:
                            start ??
                                DateTime.now(),
                      );

                      if (picked ==
                          null) {
                        return;
                      }

                      final pickedStart =
                          DateTime(
                        picked.year,
                        picked.month,
                        picked.day,
                      );

                      final currentEnd =
                          end;

                      setDialogState(() {
                        start =
                            pickedStart;

                        if (currentEnd !=
                                null &&
                            currentEnd
                                .isBefore(
                              pickedStart,
                            )) {
                          end =
                              pickedStart;
                        }
                      });
                    },
                  ),
                  ListTile(
                    contentPadding:
                        EdgeInsets.zero,
                    leading:
                        const Icon(
                      Icons
                          .event_outlined,
                    ),
                    title:
                        const Text(
                      'Date de fin',
                    ),
                    subtitle: Text(
                      end == null
                          ? '-'
                          : _displayDate(
                              end,
                            ),
                    ),
                    onTap: () async {
                      final picked =
                          await showDatePicker(
                        context:
                            dialogContext,
                        firstDate:
                            start ??
                                DateTime(2020),
                        lastDate:
                            DateTime.now()
                                .add(
                          const Duration(
                            days: 730,
                          ),
                        ),
                        initialDate:
                            end ??
                                start ??
                                DateTime.now(),
                      );

                      if (picked ==
                          null) {
                        return;
                      }

                      setDialogState(() {
                        end =
                            DateTime(
                          picked.year,
                          picked.month,
                          picked.day,
                        );
                      });
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(
                    dialogContext,
                    false,
                  );
                },
                child:
                    const Text(
                  'Annuler',
                ),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(
                    dialogContext,
                    true,
                  );
                },
                child:
                    const Text(
                  'Enregistrer',
                ),
              ),
            ],
          );
        },
      ),
    );

    final projectName =
        nom.text.trim();

    final projectLieu =
        lieu.text.trim();

    nom.dispose();
    lieu.dispose();

    if (!mounted ||
        result != true) {
      return;
    }

    if (projectName.isEmpty ||
        start == null ||
        end == null) {
      toast(
        context,
        'Veuillez renseigner le nom et les dates.',
      );
      return;
    }

    final startOnly = DateTime(
      start!.year,
      start!.month,
      start!.day,
    );

    final endOnly = DateTime(
      end!.year,
      end!.month,
      end!.day,
    );

    if (endOnly.isBefore(
      startOnly,
    )) {
      toast(
        context,
        'La date de fin ne peut pas être avant la date de début.',
      );
      return;
    }

    final updated =
        await guard(
      context,
      () => Api.patch(
        '/projets/${widget.id}/',
        {
          'nom': projectName,
          'lieu': projectLieu,
          'date_debut':
              _dateOnly(startOnly),
          'date_fin':
              _dateOnly(endOnly),
        },
      ),
    );

    if (!mounted) {
      return;
    }

    if (updated != null) {
      await _reload();

      if (!mounted) {
        return;
      }

      toast(
        context,
        'Projet modifié avec succès.',
      );
    }
  }

  // ============================================================
  // DELETE PROJECT
  // ============================================================

  Future<void> _delete(
    String nom,
  ) async {
    if (!Api.isAdmin) {
      toast(
        context,
        'Seul un administrateur peut supprimer un projet.',
      );
      return;
    }

    final ok =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) =>
          AlertDialog(
        title: const Text(
          'Supprimer le projet ?',
        ),
        content: Text(
          'Le projet "$nom" sera supprimé définitivement.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(
                dialogContext,
                false,
              );
            },
            child: const Text(
              'Annuler',
            ),
          ),
          FilledButton(
            style:
                FilledButton.styleFrom(
              backgroundColor:
                  Colors.red,
            ),
            onPressed: () {
              Navigator.pop(
                dialogContext,
                true,
              );
            },
            child: const Text(
              'Supprimer',
            ),
          ),
        ],
      ),
    );

    if (!mounted ||
        ok != true) {
      return;
    }

    final result =
        await guard(
      context,
      () => Api.delete(
        '/projets/${widget.id}/',
      ),
    );

    if (!mounted) {
      return;
    }

    if (result != null) {
      Navigator.pop(
        context,
        true,
      );
    }
  }

  // ============================================================
  // PDF
  // ============================================================

  Future<void> _pdf(
    String nom,
  ) async {
    final bytes =
        await guard(
      context,
      () => Api.getBytes(
        '/projets/${widget.id}/kit-list/',
      ),
    );

    if (!mounted ||
        bytes == null) {
      return;
    }

    await Printing.sharePdf(
      bytes: bytes,
      filename:
          'kit-list-$nom.pdf',
    );
  }

  // ============================================================
  // RESERVATION TILE
  // ============================================================

  Widget _reservationTile(
    BuildContext context,
    Map<String, dynamic>
        reservation,
  ) {
    final material =
        _materialFromReservation(
      reservation,
    );

    final name =
        _materialName(
      material,
      reservation,
    );

    final qr =
        _materialQr(
      material,
      reservation,
    );

    final status =
        _reservationStatus(
      reservation['statut'],
    );

    final reservationId =
        _reservationId(
      reservation,
    );

    final color =
        _reservationStatusColor(
      context,
      status,
    );

    final accessories =
        _directAccessories(
      material,
    );

    final isCancelled =
        status == 'annulee';

    final isFinished =
        status == 'retournee';

    final canControl =
        Api.canWrite &&
        !isCancelled &&
        !isFinished;

    return Container(
      margin:
          const EdgeInsets.only(
        bottom: 10,
      ),
      decoration:
          BoxDecoration(
        border: Border.all(
          color: Theme.of(context)
              .dividerColor,
        ),
        borderRadius:
            BorderRadius.circular(16),
      ),
      child: Padding(
        padding:
            const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              crossAxisAlignment:
                  CrossAxisAlignment
                      .start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration:
                      BoxDecoration(
                    color:
                        color.withValues(
                      alpha: .12,
                    ),
                    borderRadius:
                        BorderRadius.circular(
                      13,
                    ),
                  ),
                  child: Icon(
                    Icons
                        .videocam_outlined,
                    color: color,
                  ),
                ),
                const SizedBox(
                  width: 12,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow:
                            TextOverflow
                                .ellipsis,
                        style:
                            const TextStyle(
                          fontWeight:
                              FontWeight
                                  .w800,
                          fontSize: 15,
                        ),
                      ),
                      if (qr
                          .isNotEmpty) ...[
                        const SizedBox(
                          height: 4,
                        ),
                        Text(
                          'QR : $qr',
                          style:
                              TextStyle(
                            fontSize: 11,
                            color: Theme.of(
                              context,
                            )
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ],
                      const SizedBox(
                        height: 6,
                      ),
                      _ReservationChip(
                        label:
                            _reservationStatusLabel(
                          status,
                        ),
                        color: color,
                      ),
                    ],
                  ),
                ),
                if (reservationId !=
                        null &&
                    !isCancelled &&
                    status ==
                        'reservee')
                  PopupMenuButton<
                      String>(
                    onSelected:
                        (value) {
                      if (value ==
                          'cancel') {
                        _cancelReservation(
                          reservationId,
                        );
                      }
                    },
                    itemBuilder:
                        (context) =>
                            const [
                      PopupMenuItem(
                        value:
                            'cancel',
                        child: Row(
                          children: [
                            Icon(
                              Icons
                                  .cancel_outlined,
                            ),
                            SizedBox(
                              width: 10,
                            ),
                            Text(
                              'Annuler',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(
              height: 12,
            ),
            const Divider(
              height: 1,
            ),
            const SizedBox(
              height: 12,
            ),
            Row(
              children: [
                Icon(
                  Icons
                      .calendar_month_outlined,
                  size: 18,
                  color: Theme.of(
                    context,
                  )
                      .colorScheme
                      .onSurfaceVariant,
                ),
                const SizedBox(
                  width: 8,
                ),
                Expanded(
                  child: Text(
                    '${_displayDate(reservation['date_sortie_prevue'])}'
                    ' → '
                    '${_displayDate(reservation['date_retour_prevue'])}',
                  ),
                ),
              ],
            ),
            if (accessories
                .isNotEmpty) ...[
              const SizedBox(
                height: 12,
              ),
              _EquipmentList(
                accessories:
                    accessories,
              ),
            ],
            if (canControl &&
                reservationId !=
                    null) ...[
              const SizedBox(
                height: 14,
              ),
              _controlButton(
                context,
                reservation,
                status,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _controlButton(
    BuildContext context,
    Map<String, dynamic>
        reservation,
    String status,
  ) {
    final normalizedStatus =
        _reservationStatus(status);

    if (normalizedStatus ==
        'reservee') {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () =>
              _controlSortie(
            reservation,
          ),
          icon: const Icon(
            Icons.qr_code_scanner,
          ),
          label: const Text(
            'Contrôler la sortie',
          ),
        ),
      );
    }

    if (normalizedStatus ==
        'sortie') {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () =>
              _controlRetour(
            reservation,
          ),
          icon: const Icon(
            Icons.qr_code_scanner,
          ),
          label: const Text(
            'Contrôler le retour',
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  // ============================================================
  // PROGRESS
  // ============================================================

  Widget _progressItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required int value,
    required int total,
    required Color color,
  }) {
    return Column(
      children: [
        Icon(
          icon,
          size: 22,
          color: color,
        ),
        const SizedBox(
          height: 6,
        ),
        Text(
          '$value/$total',
          style:
              const TextStyle(
            fontSize: 17,
            fontWeight:
                FontWeight.w800,
          ),
        ),
        const SizedBox(
          height: 2,
        ),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(
              context,
            )
                .colorScheme
                .onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Détail du projet',
        ),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: _reload,
            icon: const Icon(
              Icons
                  .refresh_rounded,
            ),
          ),
        ],
      ),
      body: Loader(
        future: _future,
        onRefresh: _reload,
        builder: (data) {
          if (data is! Map) {
            return const Center(
              child: Text(
                'Données du projet invalides.',
              ),
            );
          }

          final project =
              Map<String, dynamic>.from(
            data,
          );

          final nom =
              project['nom']
                          ?.toString()
                          .trim()
                          .isNotEmpty ==
                      true
                  ? project['nom']
                      .toString()
                  : 'Projet';

          final lieu =
              project['lieu']
                      ?.toString()
                      .trim() ??
                  '';

          final statut =
              _projectStatus(
            project['statut'],
          );

          final reservations =
              project['reservations']
                      is List
                  ? project[
                          'reservations']
                      as List
                  : const [];

          final activeReservations =
              reservations
                  .where(
                    (raw) {
                      if (raw is! Map) {
                        return false;
                      }

                      return _reservationStatus(
                            raw['statut'],
                          ) !=
                          'annulee';
                    },
                  )
                  .whereType<Map>()
                  .map(
                    (raw) =>
                        Map<String,
                            dynamic>.from(
                      raw,
                    ),
                  )
                  .toList();

          final total =
              activeReservations.length;

          final sorties =
              activeReservations
                  .where(
                    (reservation) =>
                        _reservationStatus(
                          reservation[
                              'statut'],
                        ) ==
                        'sortie',
                  )
                  .length;

          final retours =
              activeReservations
                  .where(
                    (reservation) =>
                        _reservationStatus(
                          reservation[
                              'statut'],
                        ) ==
                        'retournee',
                  )
                  .length;

          final statusColor =
              _projectStatusColor(
            context,
            statut,
          );

          return ListView(
            physics:
                const AlwaysScrollableScrollPhysics(),
            padding:
                const EdgeInsets.fromLTRB(
              16,
              16,
              16,
              110,
            ),
            children: [
              Card(
                clipBehavior:
                    Clip.antiAlias,
                child: Container(
                  width:
                      double.infinity,
                  padding:
                      const EdgeInsets.all(
                    18,
                  ),
                  decoration:
                      BoxDecoration(
                    border: Border(
                      left: BorderSide(
                        color:
                            statusColor,
                        width: 5,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      Row(
                        crossAxisAlignment:
                            CrossAxisAlignment
                                .start,
                        children: [
                          Expanded(
                            child: Text(
                              nom,
                              style:
                                  Theme.of(
                                context,
                              )
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(
                                fontWeight:
                                    FontWeight
                                        .w800,
                              ),
                            ),
                          ),
                          const SizedBox(
                            width: 10,
                          ),
                          _ProjectStatusChip(
                            status:
                                statut,
                            label:
                                _projectStatusLabel(
                              statut,
                            ),
                            color:
                                statusColor,
                          ),
                        ],
                      ),
                      const SizedBox(
                        height: 18,
                      ),
                      Row(
                        children: [
                          Icon(
                            Icons
                                .calendar_month_outlined,
                            size: 19,
                            color: Theme.of(
                              context,
                            )
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          const SizedBox(
                            width: 8,
                          ),
                          Expanded(
                            child: Text(
                              '${_displayDate(project['date_debut'])}'
                              ' → '
                              '${_displayDate(project['date_fin'])}',
                              style:
                                  const TextStyle(
                                fontWeight:
                                    FontWeight
                                        .w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (lieu
                          .isNotEmpty) ...[
                        const SizedBox(
                          height: 10,
                        ),
                        Row(
                          children: [
                            Icon(
                              Icons
                                  .location_on_outlined,
                              size: 19,
                              color: Theme.of(
                                context,
                              )
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                            const SizedBox(
                              width: 8,
                            ),
                            Expanded(
                              child:
                                  Text(
                                lieu,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(
                height: 12,
              ),

              Card(
                child: Padding(
                  padding:
                      const EdgeInsets.all(
                    16,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      Text(
                        'Contrôle du matériel',
                        style:
                            Theme.of(
                          context,
                        )
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                              fontWeight:
                                  FontWeight
                                      .w800,
                            ),
                      ),
                      const SizedBox(
                        height: 6,
                      ),
                      Text(
                        total == 0
                            ? 'Aucun matériel actif.'
                            : 'Suivi des sorties et des retours du matériel.',
                        style:
                            TextStyle(
                          fontSize: 12,
                          color: Theme.of(
                            context,
                          )
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(
                        height: 16,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child:
                                _progressItem(
                              context,
                              icon: Icons
                                  .inventory_2_outlined,
                              label:
                                  'Matériel',
                              value:
                                  total,
                              total:
                                  total,
                              color: Theme.of(
                                context,
                              )
                                  .colorScheme
                                  .primary,
                            ),
                          ),
                          Expanded(
                            child:
                                _progressItem(
                              context,
                              icon: Icons
                                  .logout_outlined,
                              label:
                                  'Sorti',
                              value:
                                  sorties,
                              total:
                                  total,
                              color:
                                  Colors
                                      .orange,
                            ),
                          ),
                          Expanded(
                            child:
                                _progressItem(
                              context,
                              icon: Icons
                                  .assignment_return_outlined,
                              label:
                                  'Retourné',
                              value:
                                  retours,
                              total:
                                  total,
                              color:
                                  Colors
                                      .green,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(
                height: 12,
              ),

              Card(
                child: Padding(
                  padding:
                      const EdgeInsets.all(
                    16,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment
                            .start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child:
                                Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment
                                      .start,
                              children: [
                                Text(
                                  'Kit list',
                                  style:
                                      Theme.of(
                                    context,
                                  )
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                    fontWeight:
                                        FontWeight
                                            .w800,
                                  ),
                                ),
                                const SizedBox(
                                  height: 4,
                                ),
                                Text(
                                  '$total matériel',
                                  style:
                                      TextStyle(
                                    fontSize:
                                        13,
                                    color: Theme.of(
                                      context,
                                    )
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (Api.canWrite)
                            IconButton(
                              tooltip:
                                  'Ajouter du matériel',
                              onPressed:
                                  _addMaterial,
                              icon:
                                  const Icon(
                                Icons
                                    .add_box_outlined,
                              ),
                            ),
                          IconButton(
                            tooltip:
                                'Exporter en PDF',
                            onPressed:
                                () => _pdf(
                              nom,
                            ),
                            icon:
                                const Icon(
                              Icons
                                  .picture_as_pdf_outlined,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(
                        height: 12,
                      ),
                      if (reservations
                          .isEmpty)
                        Container(
                          width:
                              double.infinity,
                          padding:
                              const EdgeInsets
                                  .symmetric(
                            vertical: 32,
                          ),
                          child:
                              Column(
                            children: [
                              Icon(
                                Icons
                                    .inventory_2_outlined,
                                size: 46,
                                color: Theme.of(
                                  context,
                                )
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                              const SizedBox(
                                height: 10,
                              ),
                              Text(
                                'Aucun matériel dans ce projet.',
                                style:
                                    TextStyle(
                                  color: Theme.of(
                                    context,
                                  )
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ...reservations
                            .whereType<
                                Map>()
                            .map(
                              (
                                raw,
                              ) =>
                                  _reservationTile(
                                context,
                                Map<String,
                                        dynamic>.from(
                                  raw,
                                ),
                              ),
                            ),
                    ],
                  ),
                ),
              ),

              const SizedBox(
                height: 12,
              ),

              Card(
                child: Column(
                  children: [
                    if (Api.canWrite)
                      ListTile(
                        leading:
                            const Icon(
                          Icons
                              .edit_outlined,
                        ),
                        title:
                            const Text(
                          'Modifier le projet',
                        ),
                        subtitle:
                            const Text(
                          'Nom, période et lieu',
                        ),
                        trailing:
                            const Icon(
                          Icons
                              .chevron_right_rounded,
                        ),
                        onTap: () =>
                            _edit(
                          project,
                        ),
                      ),
                    if (Api.canWrite &&
                        Api.isAdmin)
                      const Divider(
                        height: 1,
                      ),
                    if (Api.isAdmin)
                      ListTile(
                        leading:
                            Icon(
                          Icons
                              .delete_outline,
                          color: Theme.of(
                            context,
                          )
                              .colorScheme
                              .error,
                        ),
                        title:
                            Text(
                          'Supprimer le projet',
                          style:
                              TextStyle(
                            color:
                                Theme.of(
                              context,
                            )
                                    .colorScheme
                                    .error,
                            fontWeight:
                                FontWeight
                                    .w600,
                          ),
                        ),
                        onTap: () =>
                            _delete(
                          nom,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ================================================================
// PROJECT STATUS CHIP
// ================================================================

class _ProjectStatusChip
    extends StatelessWidget {
  final String status;
  final String label;
  final Color color;

  const _ProjectStatusChip({
    required this.status,
    required this.label,
    required this.color,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration:
          BoxDecoration(
        color:
            color.withValues(
          alpha: .12,
        ),
        borderRadius:
            BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight:
              FontWeight.w800,
        ),
      ),
    );
  }
}

// ================================================================
// RESERVATION CHIP
// ================================================================

class _ReservationChip
    extends StatelessWidget {
  final String label;
  final Color color;

  const _ReservationChip({
    required this.label,
    required this.color,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration:
          BoxDecoration(
        color:
            color.withValues(
          alpha: .12,
        ),
        borderRadius:
            BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight:
              FontWeight.w800,
        ),
      ),
    );
  }
}

// ================================================================
// EQUIPMENT LIST
// ================================================================

class _EquipmentList
    extends StatelessWidget {
  final List<Map<String, dynamic>>
      accessories;

  const _EquipmentList({
    required this.accessories,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Container(
      width: double.infinity,
      padding:
          const EdgeInsets.all(12),
      decoration:
          BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(
          alpha: .45,
        ),
        borderRadius:
            BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons
                    .account_tree_outlined,
                size: 18,
                color: Theme.of(
                  context,
                )
                    .colorScheme
                    .primary,
              ),
              const SizedBox(
                width: 8,
              ),
              Text(
                'Équipements du kit (${accessories.length})',
                style:
                    const TextStyle(
                  fontWeight:
                      FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(
            height: 8,
          ),
          ...accessories.map(
            (item) {
              final name =
                  item['nom']
                          ?.toString() ??
                      'Équipement';

              final qr =
                  item['qr_code']
                          ?.toString() ??
                      '';

              return Padding(
                padding:
                    const EdgeInsets.only(
                  top: 6,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons
                          .subdirectory_arrow_right,
                      size: 16,
                    ),
                    const SizedBox(
                      width: 6,
                    ),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow:
                            TextOverflow
                                .ellipsis,
                        style:
                            const TextStyle(
                          fontSize: 12,
                          fontWeight:
                              FontWeight
                                  .w600,
                        ),
                      ),
                    ),
                    if (qr.isNotEmpty)
                      Text(
                        qr,
                        style:
                            TextStyle(
                          fontSize: 10,
                          color: Theme.of(
                            context,
                          )
                              .colorScheme
                              .onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}