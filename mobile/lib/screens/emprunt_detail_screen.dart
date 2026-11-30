import 'dart:convert';

import 'package:flutter/material.dart';

import '../api.dart';
import '../repositories/emprunt_repository.dart';
import '../repositories/materiel_repository.dart';
import 'qr_scanner_screen.dart';

class EmpruntDetailScreen extends StatefulWidget {
  final Map<String, dynamic> emprunt;
  final Future<void> Function()? onChanged;

  const EmpruntDetailScreen({
    super.key,
    required this.emprunt,
    this.onChanged,
  });

  @override
  State<EmpruntDetailScreen> createState() =>
      _EmpruntDetailScreenState();
}

class _EmpruntDetailScreenState
    extends State<EmpruntDetailScreen> {
  bool _loading = false;
  bool _saving = false;

  Map<String, dynamic> _emprunt = {};

  @override
  void initState() {
    super.initState();

    _emprunt = <String, dynamic>{
      ...widget.emprunt,
    };
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _stringValue(
    dynamic value,
  ) {
    return value?.toString().trim() ?? '';
  }

  String _borrowerName() {
    final direct =
        _stringValue(
      _emprunt['nom_emprunteur'],
    );

    if (direct.isNotEmpty) {
      return direct;
    }

    final emprunteur =
        _emprunt['emprunteur'];

    if (emprunteur is Map) {
      final nom =
          _stringValue(
        emprunteur['nom'],
      );

      if (nom.isNotEmpty) {
        return nom;
      }

      final name =
          _stringValue(
        emprunteur['name'],
      );

      if (name.isNotEmpty) {
        return name;
      }

      final username =
          _stringValue(
        emprunteur['username'],
      );

      if (username.isNotEmpty) {
        return username;
      }

      final fullName =
          _stringValue(
        emprunteur['full_name'],
      );

      if (fullName.isNotEmpty) {
        return fullName;
      }
    }

    return 'Emprunteur inconnu';
  }

  String _materialName() {
    final materiel =
        _emprunt['materiel'];

    if (materiel is Map) {
      final nom =
          _stringValue(
        materiel['nom'],
      );

      if (nom.isNotEmpty) {
        return nom;
      }

      final name =
          _stringValue(
        materiel['name'],
      );

      if (name.isNotEmpty) {
        return name;
      }
    }

    final direct =
        _stringValue(
      _emprunt['materiel_nom'],
    );

    if (direct.isNotEmpty) {
      return direct;
    }

    final materialName =
        _stringValue(
      _emprunt['material_name'],
    );

    if (materialName.isNotEmpty) {
      return materialName;
    }

    return 'Matériel inconnu';
  }

  String _statut() {
    return _stringValue(
      _emprunt['statut'],
    ).toLowerCase();
  }

  String _statutLabel(
    String statut,
  ) {
    switch (statut) {
      case 'planifie':
      case 'planifiee':
      case 'planifiée':
        return 'Planifié';

      case 'en_cours':
      case 'encours':
        return 'En cours';

      case 'en_retard':
      case 'retard':
        return 'En retard';

      case 'retourne':
      case 'retournee':
      case 'retourné':
      case 'retournée':
        return 'Retourné';

      case 'annule':
      case 'annulee':
      case 'annulée':
        return 'Annulé';

      default:
        return statut.isEmpty
            ? 'Inconnu'
            : statut;
    }
  }

  Color _statutColor(
    String statut,
  ) {
    final scheme =
        Theme.of(context).colorScheme;

    switch (statut) {
      case 'planifie':
      case 'planifiee':
      case 'planifiée':
        return scheme.primary;

      case 'en_cours':
      case 'encours':
        return Colors.orange;

      case 'en_retard':
      case 'retard':
        return Colors.red;

      case 'retourne':
      case 'retournee':
      case 'retourné':
      case 'retournée':
        return Colors.green;

      case 'annule':
      case 'annulee':
      case 'annulée':
        return Colors.grey;

      default:
        return scheme.outline;
    }
  }

  bool _isPlanned() {
    final statut = _statut();

    return statut == 'planifie' ||
        statut == 'planifiee' ||
        statut == 'planifiée';
  }

  bool _isInProgress() {
    final statut = _statut();

    return statut == 'en_cours' ||
        statut == 'encours';
  }

  bool _isLate() {
    final statut = _statut();

    return statut == 'en_retard' ||
        statut == 'retard';
  }

  String _formatApiDate(
    dynamic value,
  ) {
    if (value == null) {
      return '—';
    }

    final raw =
        value.toString().trim();

    if (raw.isEmpty ||
        raw == 'null') {
      return '—';
    }

    try {
      final date =
          DateTime.parse(raw).toLocal();

      String two(int value) {
        return value
            .toString()
            .padLeft(2, '0');
      }

      return '${two(date.day)}/${two(date.month)}/${date.year}'
          ' à ${two(date.hour)}:${two(date.minute)}';
    } catch (_) {
      return raw;
    }
  }

  // ============================================================
  // SERVER ID
  // ============================================================

  int? _empruntServerId() {
    final id =
        _emprunt['server_id'] ??
            _emprunt['id'];

    if (id == null) {
      return null;
    }

    if (id is int) {
      return id;
    }

    if (id is num) {
      return id.toInt();
    }

    return int.tryParse(
      id.toString(),
    );
  }

  // ============================================================
  // MATERIAL ID
  // ============================================================

  int? _materialId() {
    final material =
        _emprunt['materiel'];

    if (material is Map) {
      final id =
          int.tryParse(
        material['id']?.toString() ?? '',
      );

      if (id != null) {
        return id;
      }
    } else if (material != null) {
      final id =
          int.tryParse(
        material.toString(),
      );

      if (id != null) {
        return id;
      }
    }

    return int.tryParse(
      _emprunt['materiel_id']
              ?.toString() ??
          '',
    );
  }

  // ============================================================
  // LOAD MATERIAL DETAIL
  // ============================================================

  Future<Map<String, dynamic>?>
      _loadMaterialDetail() async {
    final materialId =
        _materialId();

    if (materialId == null) {
      return null;
    }

    // ========================================================
    // SQLITE
    // ========================================================

    try {
      final localMaterial =
          await MaterielRepository
              .instance
              .getLocalByServerId(
        materialId,
      );

      if (localMaterial != null) {
        Map<String, dynamic> localData = {};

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
          } catch (_) {
            localData = {};
          }
        } else if (rawData is Map) {
          localData =
              Map<String, dynamic>.from(
            rawData,
          );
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
                localMaterial['categorie_nom'],
            'marque':
                localMaterial['marque'],
            'modele':
                localMaterial['modele'],
            'numero_serie':
                localMaterial['numero_serie'],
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
                localMaterial['kit_parent'],
          };
        }

        // ======================================================
        // ACCESSOIRES SQLITE
        // ======================================================

        final children =
            await MaterielRepository
                .instance
                .getLocalChildren(
          materialId,
        );

        if (children.isNotEmpty) {
          localData['accessoires'] =
              children.map(
            (child) {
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
                  childRaw
                      .trim()
                      .isNotEmpty) {
                try {
                  final decoded =
                      jsonDecode(childRaw);

                  if (decoded is Map) {
                    childData.addAll(
                      Map<String, dynamic>.from(
                        decoded,
                      ),
                    );

                    // Important :
                    // on conserve le QR venant
                    // directement de SQLite.
                    childData['qr_code'] =
                        child['qr_code'];
                  }
                } catch (_) {}
              }

              return childData;
            },
          ).toList();
        }

        localData['id'] ??=
            localMaterial['server_id'];

        localData['nom'] ??=
            localMaterial['nom'];

        localData['qr_code'] ??=
            localMaterial['qr_code'];

        return localData;
      }
    } catch (_) {
      // Continue avec le serveur.
    }

    // ========================================================
    // SERVEUR
    // ========================================================

    try {
      final result =
          await Api.get(
        '/materiels/$materialId/',
        cache: false,
      );

      if (result is Map) {
        return Map<String, dynamic>.from(
          result,
        );
      }
    } catch (_) {}

    // ========================================================
    // FALLBACK EMPRUNT
    // ========================================================

    final material =
        _emprunt['materiel'];

    if (material is Map) {
      return Map<String, dynamic>.from(
        material,
      );
    }

    return null;
  }

  // ============================================================
  // FLATTEN EQUIPMENT
  // ============================================================

  List<Map<String, dynamic>>
      _flattenEquipment(
    Map<String, dynamic> material,
  ) {
    final result =
        <Map<String, dynamic>>[];

    void addMaterial(
      Map<String, dynamic> item,
    ) {
      result.add(item);

      final accessoires =
          item['accessoires'];

      if (accessoires is List) {
        for (final accessoire
            in accessoires) {
          if (accessoire is Map) {
            addMaterial(
              Map<String, dynamic>.from(
                accessoire,
              ),
            );
          }
        }
      }
    }

    addMaterial(material);

    return result;
  }

  String _equipmentName(
    Map<String, dynamic> material,
  ) {
    final nom =
        _stringValue(
      material['nom'],
    );

    if (nom.isEmpty) {
      return 'Équipement';
    }

    final marque =
        _stringValue(
      material['marque'],
    );

    final modele =
        _stringValue(
      material['modele'],
    );

    String result = nom;

    if (marque.isNotEmpty) {
      result += ' — $marque';
    }

    if (modele.isNotEmpty &&
        modele != marque) {
      result += ' $modele';
    }

    return result;
  }

  String _equipmentQr(
    Map<String, dynamic> material,
  ) {
    return _stringValue(
      material['qr_code'],
    );
  }

  // ============================================================
  // SCAN QR
  // ============================================================

  Future<String?> _scanQr() async {
    if (!mounted) {
      return null;
    }

    final result =
        await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const QrScannerScreen(),
      ),
    );

    if (!mounted ||
        result == null) {
      return null;
    }

    final qr =
        result.trim();

    if (qr.isEmpty) {
      return null;
    }

    return qr;
  }

  // ============================================================
  // CHECKLIST MANUELLE
  // ============================================================

  Future<bool> _controleManuelEquipements(
    List<Map<String, dynamic>> equipments,
  ) async {
    if (equipments.isEmpty ||
        !mounted) {
      return false;
    }

    final checked =
        <int>{};

    final result =
        await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (
            _,
            setDialogState,
          ) {
            final allChecked =
                checked.length ==
                    equipments.length;

            return AlertDialog(
              title: Row(
                children: [
                  Icon(
                    Icons.fact_check_outlined,
                    color:
                        Theme.of(
                      dialogContext,
                    )
                            .colorScheme
                            .primary,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Contrôle du matériel',
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize:
                        MainAxisSize.min,
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Vérifiez physiquement chaque élément '
                        'du matériel puis cochez-le.',
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Le QR Code des équipements/accessoires '
                        'n’est pas obligatoire pour ce contrôle. '
                        'Le QR du matériel principal sera scanné '
                        'à la fin.',
                        style: TextStyle(
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        width:
                            double.infinity,
                        padding:
                            const EdgeInsets.all(
                          12,
                        ),
                        decoration:
                            BoxDecoration(
                          color:
                              allChecked
                                  ? Colors.green
                                      .withValues(
                                      alpha: 0.10,
                                    )
                                  : Colors.orange
                                      .withValues(
                                      alpha: 0.10,
                                    ),
                          borderRadius:
                              BorderRadius.circular(
                            10,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              allChecked
                                  ? Icons
                                      .check_circle
                                  : Icons
                                      .pending_actions,
                              color:
                                  allChecked
                                      ? Colors.green
                                      : Colors.orange,
                            ),
                            const SizedBox(
                              width: 10,
                            ),
                            Expanded(
                              child: Text(
                                '${checked.length} / '
                                '${equipments.length} '
                                'élément(s) contrôlé(s)',
                                style:
                                    const TextStyle(
                                  fontWeight:
                                      FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      ...equipments
                          .asMap()
                          .entries
                          .map(
                        (entry) {
                          final index =
                              entry.key;

                          final equipment =
                              entry.value;

                          final name =
                              _equipmentName(
                            equipment,
                          );

                          final qr =
                              _equipmentQr(
                            equipment,
                          );

                          final isParent =
                              index == 0;

                          final isChecked =
                              checked.contains(
                            index,
                          );

                          return Container(
                            margin:
                                const EdgeInsets.only(
                              bottom: 8,
                            ),
                            decoration:
                                BoxDecoration(
                              border:
                                  Border.all(
                                color:
                                    isChecked
                                        ? Colors.green
                                        : Theme.of(
                                            dialogContext,
                                          )
                                            .colorScheme
                                            .outline,
                              ),
                              borderRadius:
                                  BorderRadius.circular(
                                10,
                              ),
                            ),
                            child:
                                CheckboxListTile(
                              value:
                                  isChecked,
                              controlAffinity:
                                  ListTileControlAffinity
                                      .leading,
                              onChanged:
                                  (value) {
                                setDialogState(
                                  () {
                                    if (value ==
                                        true) {
                                      checked
                                          .add(
                                        index,
                                      );
                                    } else {
                                      checked
                                          .remove(
                                        index,
                                      );
                                    }
                                  },
                                );
                              },
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      name,
                                      style:
                                          const TextStyle(
                                        fontWeight:
                                            FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (isParent)
                                    Container(
                                      padding:
                                          const EdgeInsets
                                              .symmetric(
                                        horizontal:
                                            8,
                                        vertical:
                                            4,
                                      ),
                                      decoration:
                                          BoxDecoration(
                                        color:
                                            Theme.of(
                                          dialogContext,
                                        )
                                                .colorScheme
                                                .primaryContainer,
                                        borderRadius:
                                            BorderRadius.circular(
                                          12,
                                        ),
                                      ),
                                      child:
                                          const Text(
                                        'Principal',
                                        style:
                                            TextStyle(
                                          fontSize:
                                              11,
                                          fontWeight:
                                              FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              subtitle:
                                  Text(
                                qr.isEmpty
                                    ? 'Sans QR — contrôle manuel'
                                    : 'QR disponible — contrôle manuel',
                              ),
                              secondary:
                                  Icon(
                                isParent
                                    ? Icons
                                        .inventory_2_outlined
                                    : Icons
                                        .extension_outlined,
                                color:
                                    isChecked
                                        ? Colors.green
                                        : null,
                              ),
                            ),
                          );
                        },
                      ),

                      if (allChecked) ...[
                        const SizedBox(height: 8),
                        Container(
                          width:
                              double.infinity,
                          padding:
                              const EdgeInsets.all(
                            12,
                          ),
                          decoration:
                              BoxDecoration(
                            color: Colors.green
                                .withValues(
                              alpha: 0.10,
                            ),
                            borderRadius:
                                BorderRadius.circular(
                              10,
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.check_circle,
                                color:
                                    Colors.green,
                              ),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Tous les éléments sont contrôlés. '
                                  'Vous pouvez maintenant scanner '
                                  'le matériel principal.',
                                  style:
                                      TextStyle(
                                    fontWeight:
                                        FontWeight.w600,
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
                    Navigator.of(
                      dialogContext,
                    ).pop(false);
                  },
                  child:
                      const Text('Annuler'),
                ),
                FilledButton.icon(
                  onPressed: allChecked
                      ? () {
                          Navigator.of(
                            dialogContext,
                          ).pop(true);
                        }
                      : null,
                  icon: const Icon(
                    Icons.qr_code_scanner,
                  ),
                  label:
                      const Text(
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
  // VERIFY PARENT QR
  // ============================================================

  Future<bool> _verifyParentQr(
    Map<String, dynamic> material,
  ) async {
    final expectedQr =
        _equipmentQr(material);

    final materialName =
        _equipmentName(material);

    if (expectedQr.isEmpty) {
      _showError(
        'QR Code du matériel principal introuvable.',
      );
      return false;
    }

    if (!mounted) {
      return false;
    }

    final scannedQr =
        await _scanQr();

    if (!mounted) {
      return false;
    }

    if (scannedQr == null ||
        scannedQr.isEmpty) {
      _showError(
        'Contrôle annulé.',
      );
      return false;
    }

    final normalizedScanned =
        scannedQr
            .trim()
            .toUpperCase();

    final normalizedExpected =
        expectedQr
            .trim()
            .toUpperCase();

    // ========================================================
    // SQLITE
    // ========================================================

    final localMaterial =
        await MaterielRepository
            .instance
            .getByQrCode(
      scannedQr,
    );

    if (!mounted) {
      return false;
    }

    if (localMaterial == null) {
      final retry =
          await _showQrNotFoundDialog(
        scannedQr,
        materialName,
      );

      if (!mounted) {
        return false;
      }

      if (retry == true) {
        return _verifyParentQr(
          material,
        );
      }

      return false;
    }

    final localQr =
        _stringValue(
      localMaterial['qr_code'],
    ).toUpperCase();

    final localName =
        _stringValue(
      localMaterial['nom'],
    );

    // ========================================================
    // QR INCORRECT
    // ========================================================

    if (normalizedScanned !=
            normalizedExpected ||
        localQr !=
            normalizedScanned) {
      final retry =
          await _showWrongQrDialog(
        scannedQr: scannedQr,
        expectedQr: expectedQr,
        materialName: materialName,
        localName: localName,
      );

      if (!mounted) {
        return false;
      }

      if (retry == true) {
        return _verifyParentQr(
          material,
        );
      }

      return false;
    }

    if (!mounted) {
      return false;
    }

    ScaffoldMessenger.of(context)
        .showSnackBar(
      SnackBar(
        behavior:
            SnackBarBehavior.floating,
        content: Text(
          'Matériel principal contrôlé : '
          '$materialName',
        ),
      ),
    );

    return true;
  }

  // ============================================================
  // QR NOT FOUND
  // ============================================================

  Future<bool?> _showQrNotFoundDialog(
    String scannedQr,
    String materialName,
  ) async {
    if (!mounted) {
      return false;
    }

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(
                Icons.cloud_off_outlined,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Matériel non disponible hors ligne',
                ),
              ),
            ],
          ),
          content: Text(
            'Le QR Code scanné n’est pas présent '
            'dans les données locales.\n\n'
            'Matériel attendu :\n'
            '$materialName\n\n'
            'QR scanné :\n'
            '$scannedQr\n\n'
            'Veuillez synchroniser les données '
            'avant de contrôler ce matériel hors ligne.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(
                  dialogContext,
                ).pop(false);
              },
              child:
                  const Text('Annuler'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(
                  dialogContext,
                ).pop(true);
              },
              icon:
                  const Icon(
                Icons.qr_code_scanner,
              ),
              label:
                  const Text('Rescanner'),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // WRONG QR
  // ============================================================

  Future<bool?> _showWrongQrDialog({
    required String scannedQr,
    required String expectedQr,
    required String materialName,
    required String localName,
  }) async {
    if (!mounted) {
      return false;
    }

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(
                Icons.error_outline,
                color: Colors.red,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'QR Code incorrect',
                ),
              ),
            ],
          ),
          content: Text(
            'Le QR Code scanné ne correspond '
            'pas au matériel principal attendu.\n\n'
            'Matériel attendu :\n'
            '$materialName\n\n'
            'QR attendu :\n'
            '$expectedQr\n\n'
            'QR scanné :\n'
            '$scannedQr\n\n'
            'Matériel trouvé dans SQLite :\n'
            '${localName.isEmpty ? 'Inconnu' : localName}',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(
                  dialogContext,
                ).pop(false);
              },
              child:
                  const Text('Annuler'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.of(
                  dialogContext,
                ).pop(true);
              },
              icon:
                  const Icon(
                Icons.qr_code_scanner,
              ),
              label:
                  const Text('Rescanner'),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // SORTIE
  // ============================================================

  Future<void> _controleSortie() async {
    if (_saving ||
        !Api.canWrite) {
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      final material =
          await _loadMaterialDetail();

      if (!mounted) {
        return;
      }

      if (material == null) {
        _showError(
          'Impossible de récupérer le matériel.',
        );
        return;
      }

      final equipments =
          _flattenEquipment(material);

      if (equipments.isEmpty) {
        _showError(
          'Aucun équipement à contrôler.',
        );
        return;
      }

      final checked =
          await _controleManuelEquipements(
        equipments,
      );

      if (!mounted ||
          !checked) {
        return;
      }

      final parentQr =
          _equipmentQr(
        equipments.first,
      );

      if (parentQr.isEmpty) {
        _showError(
          'QR Code du matériel principal introuvable.',
        );
        return;
      }

      final qrValid =
          await _verifyParentQr(
        equipments.first,
      );

      if (!mounted ||
          !qrValid) {
        return;
      }

      final serverId =
          _empruntServerId();

      if (serverId == null) {
        _showError(
          'Identifiant de l’emprunt introuvable.',
        );
        return;
      }

      setState(() {
        _saving = true;
      });

      final updated =
          await EmpruntRepository
              .instance
              .registerLocalStart(
        serverId: serverId,
        qrCode: parentQr,
      );

      if (!mounted) {
        return;
      }

      if (updated == null) {
        _showError(
          'Impossible d’enregistrer la sortie localement.',
        );
        return;
      }

      setState(() {
        _emprunt =
            <String, dynamic>{
          ..._emprunt,
          ...updated,
        };
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          behavior:
              SnackBarBehavior.floating,
          content: Text(
            'Sortie enregistrée localement. '
            'Elle sera synchronisée avec le serveur.',
          ),
        ),
      );

      if (widget.onChanged != null) {
        await widget.onChanged!();
      }
    } catch (_) {
      if (!mounted) {
        return;
      }

      _showError(
        'Impossible d’enregistrer la sortie localement.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _saving = false;
        });
      }
    }
  }

  // ============================================================
  // RETOUR
  // ============================================================

  Future<void> _controleRetour() async {
    if (_saving ||
        !Api.canWrite) {
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      final material =
          await _loadMaterialDetail();

      if (!mounted) {
        return;
      }

      if (material == null) {
        _showError(
          'Impossible de récupérer le matériel.',
        );
        return;
      }

      final equipments =
          _flattenEquipment(material);

      if (equipments.isEmpty) {
        _showError(
          'Aucun équipement à contrôler.',
        );
        return;
      }

      final checked =
          await _controleManuelEquipements(
        equipments,
      );

      if (!mounted ||
          !checked) {
        return;
      }

      final parentQr =
          _equipmentQr(
        equipments.first,
      );

      if (parentQr.isEmpty) {
        _showError(
          'QR Code du matériel principal introuvable.',
        );
        return;
      }

      final qrValid =
          await _verifyParentQr(
        equipments.first,
      );

      if (!mounted ||
          !qrValid) {
        return;
      }

      final result =
          await _showReturnDialog();

      if (!mounted ||
          result == null) {
        return;
      }

      final etat =
          result['etat']?.toString();

      if (etat == null ||
          etat.isEmpty) {
        return;
      }

      final notes =
          result['notes']
                  ?.toString()
                  .trim() ??
              '';

      final serverId =
          _empruntServerId();

      if (serverId == null) {
        _showError(
          'Identifiant de l’emprunt introuvable.',
        );
        return;
      }

      setState(() {
        _saving = true;
      });

      final updated =
          await EmpruntRepository
              .instance
              .registerLocalReturn(
        serverId: serverId,
        qrCode: parentQr,
        etat: etat,
        notes: notes.isEmpty
            ? null
            : notes,
      );

      if (!mounted) {
        return;
      }

      if (updated == null) {
        _showError(
          'Impossible d’enregistrer le retour localement.',
        );
        return;
      }

      setState(() {
        _emprunt =
            <String, dynamic>{
          ..._emprunt,
          ...updated,
        };
      });

      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          behavior:
              SnackBarBehavior.floating,
          content: Text(
            'Retour enregistré localement. '
            'Il sera synchronisé avec le serveur.',
          ),
        ),
      );

      if (widget.onChanged != null) {
        await widget.onChanged!();
      }
    } catch (_) {
      if (!mounted) {
        return;
      }

      _showError(
        'Impossible d’enregistrer le retour localement.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _saving = false;
        });
      }
    }
  }

  // ============================================================
  // RETURN DIALOG
  // ============================================================

  Future<Map<String, dynamic>?>
      _showReturnDialog() async {
    String selectedEtat = 'bon';
    String notes = '';

    return showDialog<
        Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (
            _,
            setDialogState,
          ) {
            return AlertDialog(
              title: const Text(
                'État au retour',
                style: TextStyle(
                  fontWeight:
                      FontWeight.w700,
                ),
              ),
              content:
                  SingleChildScrollView(
                child: Column(
                  mainAxisSize:
                      MainAxisSize.min,
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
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
                          child:
                              Text('HS'),
                        ),
                      ],
                      onChanged:
                          (value) {
                        if (value == null) {
                          return;
                        }

                        setDialogState(() {
                          selectedEtat =
                              value;
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      maxLines: 3,
                      onChanged:
                          (value) {
                        notes = value;
                      },
                      decoration:
                          const InputDecoration(
                        labelText: 'Notes',
                        hintText:
                            'Observation éventuelle...',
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
                    Navigator.of(
                      dialogContext,
                    ).pop();
                  },
                  child:
                      const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.of(
                      dialogContext,
                    ).pop({
                      'etat':
                          selectedEtat,
                      'notes':
                          notes.trim(),
                    });
                  },
                  child:
                      const Text(
                    'Confirmer le retour',
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ============================================================
  // DETAIL SECTION
  // ============================================================

  Widget _detailSection(
    String label,
    String value,
  ) {
    return Padding(
      padding:
          const EdgeInsets.only(
        bottom: 14,
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color:
                  Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant,
              fontWeight:
                  FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style:
                const TextStyle(
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    final statut =
        _statut();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Détail de l’emprunt',
        ),
        actions: [
          if (_loading)
            const Padding(
              padding:
                  EdgeInsets.symmetric(
                horizontal: 16,
              ),
              child:
                  Center(
                child:
                    SizedBox(
                  width: 20,
                  height: 20,
                  child:
                      CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          final material =
              await _loadMaterialDetail();

          if (!mounted) {
            return;
          }

          if (material == null) {
            _showError(
              'Impossible de charger le matériel.',
            );
          }
        },
        child: ListView(
          physics:
              const AlwaysScrollableScrollPhysics(),
          padding:
              const EdgeInsets.fromLTRB(
            16,
            16,
            16,
            32,
          ),
          children: [
            // ==================================================
            // HEADER
            // ==================================================

            Card(
              child: Padding(
                padding:
                    const EdgeInsets.all(
                  18,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      child: Icon(
                        Icons.inventory_2_outlined,
                        color:
                            _statutColor(
                          statut,
                        ),
                      ),
                    ),
                    const SizedBox(
                      width: 14,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            _materialName(),
                            style:
                                const TextStyle(
                              fontSize: 18,
                              fontWeight:
                                  FontWeight.w700,
                            ),
                          ),
                          const SizedBox(
                            height: 4,
                          ),
                          Text(
                            _borrowerName(),
                            style:
                                TextStyle(
                              color:
                                  Theme.of(
                                context,
                              )
                                      .colorScheme
                                      .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(
                            height: 8,
                          ),
                          Align(
                            alignment:
                                Alignment.centerLeft,
                            child:
                                _statusChip(
                              statut,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // ==================================================
            // INFORMATIONS
            // ==================================================

            Card(
              child: Padding(
                padding:
                    const EdgeInsets.all(
                  18,
                ),
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Informations',
                      style:
                          TextStyle(
                        fontSize: 16,
                        fontWeight:
                            FontWeight.w700,
                      ),
                    ),
                    const SizedBox(
                      height: 16,
                    ),
                    _detailSection(
                      'Emprunteur',
                      _borrowerName(),
                    ),
                    _detailSection(
                      'Motif',
                      _stringValue(
                        _emprunt['motif'],
                      ).isEmpty
                          ? '—'
                          : _stringValue(
                              _emprunt['motif'],
                            ),
                    ),
                    _detailSection(
                      'Date de départ prévue',
                      _formatApiDate(
                        _emprunt[
                            'date_depart_prevue'],
                      ),
                    ),
                    _detailSection(
                      'Date de retour prévue',
                      _formatApiDate(
                        _emprunt[
                            'date_retour_prevue'],
                      ),
                    ),
                    _detailSection(
                      'Date de sortie réelle',
                      _formatApiDate(
                        _emprunt[
                            'date_sortie_reelle'],
                      ),
                    ),
                    _detailSection(
                      'Date de retour réelle',
                      _formatApiDate(
                        _emprunt[
                            'date_retour_reelle'],
                      ),
                    ),
                    if (_emprunt[
                            'montant'] !=
                        null)
                      _detailSection(
                        'Montant',
                        _stringValue(
                          _emprunt[
                              'montant'],
                        ).isEmpty
                            ? '—'
                            : _stringValue(
                                _emprunt[
                                    'montant'],
                              ),
                      ),
                    _detailSection(
                      'Notes',
                      _stringValue(
                        _emprunt['notes'],
                      ).isEmpty
                          ? '—'
                          : _stringValue(
                              _emprunt['notes'],
                            ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // ==================================================
            // CONTROL
            // ==================================================

            if (Api.canWrite &&
                (_isPlanned() ||
                    _isInProgress() ||
                    _isLate()))
              Card(
                child: Padding(
                  padding:
                      const EdgeInsets.all(
                    18,
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Contrôle du matériel',
                        style:
                            TextStyle(
                          fontSize: 16,
                          fontWeight:
                              FontWeight.w700,
                        ),
                      ),
                      const SizedBox(
                        height: 8,
                      ),
                      Text(
                        'Les équipements et accessoires '
                        'sont contrôlés manuellement. '
                        'Après validation de toute la liste, '
                        'seul le QR du matériel principal '
                        'sera scanné.',
                        style: TextStyle(
                          color:
                              Theme.of(
                            context,
                          )
                                  .colorScheme
                                  .onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(
                        height: 16,
                      ),
                      if (_isPlanned())
                        SizedBox(
                          width:
                              double.infinity,
                          child:
                              FilledButton.icon(
                            onPressed:
                                _saving ||
                                        _loading
                                    ? null
                                    : _controleSortie,
                            icon:
                                const Icon(
                              Icons
                                  .qr_code_scanner,
                            ),
                            label:
                                const Text(
                              'Contrôle sortie',
                            ),
                          ),
                        )
                      else if (_isInProgress() ||
                          _isLate())
                        SizedBox(
                          width:
                              double.infinity,
                          child:
                              FilledButton.icon(
                            onPressed:
                                _saving ||
                                        _loading
                                    ? null
                                    : _controleRetour,
                            icon:
                                const Icon(
                              Icons
                                  .qr_code_scanner,
                            ),
                            label:
                                const Text(
                              'Contrôle retour',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // STATUS CHIP
  // ============================================================

  Widget _statusChip(
    String statut,
  ) {
    final color =
        _statutColor(statut);

    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration:
          BoxDecoration(
        color:
            color.withValues(
          alpha: 0.12,
        ),
        borderRadius:
            BorderRadius.circular(
          20,
        ),
      ),
      child: Text(
        _statutLabel(statut),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight:
              FontWeight.w700,
        ),
      ),
    );
  }

  // ============================================================
  // ERROR
  // ============================================================

  void _showError(
    String message,
  ) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
        .showSnackBar(
      SnackBar(
        behavior:
            SnackBarBehavior.floating,
        backgroundColor:
            Theme.of(context)
                .colorScheme
                .error,
        content:
            Text(message),
      ),
    );
  }
}