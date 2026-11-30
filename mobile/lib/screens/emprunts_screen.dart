import 'dart:convert';

import 'package:flutter/material.dart';

import '../api.dart';
import '../repositories/emprunt_repository.dart';
import '../repositories/materiel_repository.dart';
import '../sync/sync_manager.dart';
import 'emprunt_detail_screen.dart';

class EmpruntsScreen extends StatefulWidget {
  const EmpruntsScreen({super.key});

  @override
  State<EmpruntsScreen> createState() => _EmpruntsScreenState();
}

class _EmpruntsScreenState extends State<EmpruntsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  bool _loading = true;
  bool _saving = false;

  List<Map<String, dynamic>> _emprunts = [];
  List<Map<String, dynamic>> _materiels = [];

  final TextEditingController _searchController =
      TextEditingController();

  @override
  void initState() {
    super.initState();

    _tabController = TabController(
      length: 4,
      vsync: this,
    );

    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  // ============================================================
  // LOAD
  // ============================================================

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
      });
    }

    try {
      // ========================================================
      // 1. LECTURE SQLITE IMMÉDIATE
      // ========================================================

      final localEmprunts =
          await EmpruntRepository.instance.getLocal();

      final localMateriels =
          await MaterielRepository.instance.getLocal(
        includeDeleted: false,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _emprunts = _normalizeLocalEmprunts(
          localEmprunts,
        );

        _materiels = _normalizeLocalMateriels(
          localMateriels,
        );

        _loading = false;
      });

      // ========================================================
      // 2. SYNCHRONISATION
      // ========================================================

      try {
        await SyncManager.instance.sync();
      } catch (_) {
        // Offline ou serveur indisponible.
      }

      // ========================================================
      // 3. RELECTURE SQLITE
      // ========================================================

      final refreshedEmprunts =
          await EmpruntRepository.instance.getLocal();

      final refreshedMateriels =
          await MaterielRepository.instance.getLocal(
        includeDeleted: false,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _emprunts = _normalizeLocalEmprunts(
          refreshedEmprunts,
        );

        _materiels = _normalizeLocalMateriels(
          refreshedMateriels,
        );

        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _loading = false;
      });

      if (_emprunts.isEmpty) {
        _showError(
          'Impossible de charger les emprunts.',
        );
      }
    }
  }

  // ============================================================
  // NORMALISATION EMPRENTS LOCAUX
  // ============================================================

  List<Map<String, dynamic>> _normalizeLocalEmprunts(
    List<Map<String, dynamic>> items,
  ) {
    return items.map((item) {
      final data = <String, dynamic>{
        ...item,
      };

      Map<String, dynamic> decodedData = {};

      final raw = item['donnees'];

      if (raw is String && raw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);

          if (decoded is Map) {
            decodedData = Map<String, dynamic>.from(
              decoded,
            );
          }
        } catch (_) {
          decodedData = {};
        }
      } else if (raw is Map) {
        decodedData = Map<String, dynamic>.from(
          raw,
        );
      }

      // --------------------------------------------------------
      // ID
      // --------------------------------------------------------

      final serverId = item['server_id'];

      if (serverId != null) {
        data['id'] = serverId;
      } else if (data['id'] == null &&
          decodedData['id'] != null) {
        data['id'] = decodedData['id'];
      }

      // --------------------------------------------------------
      // MATERIEL
      // --------------------------------------------------------

      final materielId =
          item['materiel'] ??
          item['materiel_id'] ??
          decodedData['materiel_id'] ??
          decodedData['materiel'];

      if (materielId != null) {
        if (materielId is Map) {
          data['materiel_id'] =
              materielId['id'];
        } else {
          data['materiel_id'] =
              materielId;
        }
      }

      if (item['materiel'] != null) {
        data['materiel'] =
            item['materiel'];
      } else if (decodedData['materiel'] != null) {
        data['materiel'] =
            decodedData['materiel'];
      }

      data['materiel_nom'] =
          _firstNonEmptyValue([
        item['materiel_nom'],
        decodedData['materiel_nom'],
        decodedData['material_name'],
      ]);

      // --------------------------------------------------------
      // EMPRUNTEUR
      // --------------------------------------------------------

      data['nom_emprunteur'] =
          _firstNonEmptyValue([
        item['nom_emprunteur'],
        decodedData['nom_emprunteur'],
      ]);

      // --------------------------------------------------------
      // AUTRES CHAMPS
      // --------------------------------------------------------

      data['motif'] =
          _firstNonEmptyValue([
        item['motif'],
        decodedData['motif'],
      ]);

      data['date_depart_prevue'] =
          _firstNonEmptyValue([
        item['date_depart_prevue'],
        decodedData['date_depart_prevue'],
      ]);

      data['date_retour_prevue'] =
          _firstNonEmptyValue([
        item['date_retour_prevue'],
        decodedData['date_retour_prevue'],
      ]);

      // --------------------------------------------------------
      // DATE SORTIE
      // --------------------------------------------------------

      final dateSortieReelle =
          _firstNonEmptyValue([
        item['date_sortie_reelle'],
        item['date_sortie'],
        decodedData['date_sortie_reelle'],
        decodedData['date_sortie'],
      ]);

      data['date_sortie'] =
          dateSortieReelle;

      data['date_sortie_reelle'] =
          dateSortieReelle;

      // --------------------------------------------------------
      // DATE RETOUR
      // --------------------------------------------------------

      final dateRetourReelle =
          _firstNonEmptyValue([
        item['date_retour_reelle'],
        item['date_retour'],
        decodedData['date_retour_reelle'],
        decodedData['date_retour'],
      ]);

      data['date_retour'] =
          dateRetourReelle;

      data['date_retour_reelle'] =
          dateRetourReelle;

      // --------------------------------------------------------
      // MONTANT
      // --------------------------------------------------------

      data['montant'] =
          item['montant'] ??
          decodedData['montant'];

      // --------------------------------------------------------
      // NOTES
      // --------------------------------------------------------

      data['notes'] =
          _firstNonEmptyValue([
        item['notes'],
        decodedData['notes'],
      ]);

      // --------------------------------------------------------
      // STATUT
      // --------------------------------------------------------

      data['statut'] =
          _firstNonEmptyValue([
        item['statut'],
        decodedData['statut'],
      ]);

      // --------------------------------------------------------
      // ETAT RETOUR
      // --------------------------------------------------------

      data['etat_retour'] =
          _firstNonEmptyValue([
        item['etat_retour'],
        decodedData['etat_retour'],
      ]);

      // --------------------------------------------------------
      // SYNC STATUS
      // --------------------------------------------------------

      data['sync_status'] =
          item['sync_status'] ??
          decodedData['sync_status'];

      // --------------------------------------------------------
      // DONNEES FINALES
      // --------------------------------------------------------

      final merged = <String, dynamic>{
        ...decodedData,
        ...data,
      };

      merged['date_sortie'] =
          dateSortieReelle;

      merged['date_sortie_reelle'] =
          dateSortieReelle;

      merged['date_retour'] =
          dateRetourReelle;

      merged['date_retour_reelle'] =
          dateRetourReelle;

      merged['id'] =
          data['id'] ??
          decodedData['id'];

      merged['server_id'] =
          data['server_id'] ??
          decodedData['server_id'];

      merged['local_id'] =
          data['local_id'] ??
          decodedData['local_id'];

      return merged;
    }).toList();
  }

  // ============================================================
  // FIRST NON EMPTY
  // ============================================================

  dynamic _firstNonEmptyValue(
    List<dynamic> values,
  ) {
    for (final value in values) {
      if (value == null) {
        continue;
      }

      if (value is String) {
        if (value.trim().isNotEmpty) {
          return value;
        }

        continue;
      }

      return value;
    }

    return null;
  }

  // ============================================================
  // NORMALISATION MATERIELS
  // ============================================================

  List<Map<String, dynamic>> _normalizeLocalMateriels(
    List<Map<String, dynamic>> items,
  ) {
    return items.map((item) {
      final data = <String, dynamic>{
        ...item,
      };

      final serverId = item['server_id'];

      if (serverId != null) {
        data['id'] = serverId;
      }

      data['kit_parent'] =
          item['kit_parent'];

      data['statut'] =
          item['statut'];

      data['qr_code'] =
          item['qr_code'];

      return data;
    }).toList();
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _stringValue(
    dynamic value,
  ) {
    return value?.toString().trim() ?? '';
  }

  String _borrowerName(
    Map<String, dynamic> emprunt,
  ) {
    final direct = _stringValue(
      emprunt['nom_emprunteur'],
    );

    if (direct.isNotEmpty) {
      return direct;
    }

    final emprunteur =
        emprunt['emprunteur'];

    if (emprunteur is Map) {
      final nom = _stringValue(
        emprunteur['nom'],
      );

      if (nom.isNotEmpty) {
        return nom;
      }

      final name = _stringValue(
        emprunteur['name'],
      );

      if (name.isNotEmpty) {
        return name;
      }

      final username = _stringValue(
        emprunteur['username'],
      );

      if (username.isNotEmpty) {
        return username;
      }

      final fullName = _stringValue(
        emprunteur['full_name'],
      );

      if (fullName.isNotEmpty) {
        return fullName;
      }
    }

    return 'Emprunteur inconnu';
  }

  String _materialName(
    Map<String, dynamic> emprunt,
  ) {
    final materiel =
        emprunt['materiel'];

    if (materiel is Map) {
      final nom = _stringValue(
        materiel['nom'],
      );

      if (nom.isNotEmpty) {
        return nom;
      }

      final name = _stringValue(
        materiel['name'],
      );

      if (name.isNotEmpty) {
        return name;
      }
    }

    final direct = _stringValue(
      emprunt['materiel_nom'],
    );

    if (direct.isNotEmpty) {
      return direct;
    }

    final materialName = _stringValue(
      emprunt['material_name'],
    );

    if (materialName.isNotEmpty) {
      return materialName;
    }

    return 'Matériel inconnu';
  }

  String _statut(
    Map<String, dynamic> emprunt,
  ) {
    return _stringValue(
      emprunt['statut'],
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
    BuildContext context,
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

  // ============================================================
  // DATE
  // ============================================================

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
  // FILTER
  // ============================================================

  List<Map<String, dynamic>>
      _filteredEmprunts() {
    final tab =
        _tabController.index;

    final search =
        _searchController.text
            .trim()
            .toLowerCase();

    return _emprunts.where((emprunt) {
      final statut =
          _statut(emprunt);

      bool statusMatch;

      switch (tab) {
        case 0:
          statusMatch =
              statut == 'planifie' ||
                  statut == 'planifiee' ||
                  statut == 'planifiée';
          break;

        case 1:
          statusMatch =
              statut == 'en_cours' ||
                  statut == 'encours';
          break;

        case 2:
          statusMatch =
              statut == 'en_retard' ||
                  statut == 'retard';
          break;

        case 3:
          statusMatch =
              statut == 'retourne' ||
                  statut == 'retournee' ||
                  statut == 'retourné' ||
                  statut == 'retournée' ||
                  statut == 'annule' ||
                  statut == 'annulee' ||
                  statut == 'annulée';
          break;

        default:
          statusMatch = true;
      }

      if (!statusMatch) {
        return false;
      }

      if (search.isEmpty) {
        return true;
      }

      final borrower =
          _borrowerName(emprunt)
              .toLowerCase();

      final material =
          _materialName(emprunt)
              .toLowerCase();

      return borrower.contains(search) ||
          material.contains(search);
    }).toList();
  }

  // ============================================================
  // DETAIL SCREEN
  // ============================================================

  Future<void> _openDetail(
    Map<String, dynamic> emprunt,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EmpruntDetailScreen(
          emprunt: emprunt,
          onChanged: _load,
        ),
      ),
    );

    if (!mounted) {
      return;
    }

    await _load();
  }

  // ============================================================
  // CREATE
  // ============================================================

  Future<void> _showCreateDialog() async {
    if (!Api.canWrite) {
      _showError(
        'Vous n’avez pas les droits nécessaires.',
      );
      return;
    }

    final borrowerController =
        TextEditingController();

    final motifController =
        TextEditingController();

    final montantController =
        TextEditingController();

    final notesController =
        TextEditingController();

    DateTime? dateDepart;
    DateTime? dateRetour;

    String? selectedMaterialId;

    final availableMaterials =
        _materiels.where(
      (material) {
        final kitParent =
            material['kit_parent'];

        final statut =
            _stringValue(
          material['statut'],
        ).toLowerCase();

        return kitParent == null &&
            statut == 'dispo';
      },
    ).toList();

    final result =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        bool showValidationErrors =
            false;

        return StatefulBuilder(
          builder: (
            _,
            setDialogState,
          ) {
            final borrowerEmpty =
                borrowerController.text
                    .trim()
                    .isEmpty;

            final materialEmpty =
                selectedMaterialId == null;

            final motifEmpty =
                motifController.text
                    .trim()
                    .isEmpty;

            final dateDepartEmpty =
                dateDepart == null;

            final dateRetourEmpty =
                dateRetour == null;

            return AlertDialog(
              title: const Text(
                'Nouvel emprunt',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SizedBox(
                width: 500,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller:
                            borrowerController,
                        onChanged: (_) {
                          setDialogState(() {});
                        },
                        decoration: InputDecoration(
                          labelText:
                              'Nom de l’emprunteur *',
                          border:
                              const OutlineInputBorder(),
                          errorText:
                              showValidationErrors &&
                                      borrowerEmpty
                                  ? 'Le nom de l’emprunteur est obligatoire.'
                                  : null,
                        ),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        initialValue:
                            selectedMaterialId,
                        decoration: InputDecoration(
                          labelText: 'Matériel *',
                          border:
                              const OutlineInputBorder(),
                          errorText:
                              showValidationErrors &&
                                      materialEmpty
                                  ? 'Le matériel est obligatoire.'
                                  : null,
                        ),
                        items: availableMaterials
                            .map(
                          (material) {
                            final id =
                                material['id']
                                    ?.toString();

                            return DropdownMenuItem<String>(
                              value: id,
                              child: Text(
                                _equipmentName(
                                  material,
                                ),
                                overflow:
                                    TextOverflow.ellipsis,
                              ),
                            );
                          },
                        ).toList(),
                        onChanged: (value) {
                          setDialogState(() {
                            selectedMaterialId =
                                value;
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller:
                            motifController,
                        onChanged: (_) {
                          setDialogState(() {});
                        },
                        decoration: InputDecoration(
                          labelText: 'Motif *',
                          border:
                              const OutlineInputBorder(),
                          errorText:
                              showValidationErrors &&
                                      motifEmpty
                                  ? 'Le motif est obligatoire.'
                                  : null,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _dateField(
                        label: 'Date de départ *',
                        value: dateDepart,
                        errorText:
                            showValidationErrors &&
                                    dateDepartEmpty
                                ? 'La date de départ est obligatoire.'
                                : null,
                        onTap: () async {
                          final picked =
                              await _pickDateTime(
                            initial:
                                dateDepart ??
                                    DateTime.now(),
                          );

                          if (picked == null) {
                            return;
                          }

                          setDialogState(() {
                            dateDepart = picked;

                            if (dateRetour != null &&
                                dateRetour!.isBefore(
                                  picked,
                                )) {
                              dateRetour = picked;
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                      _dateField(
                        label: 'Date de retour *',
                        value: dateRetour,
                        errorText:
                            showValidationErrors &&
                                    dateRetourEmpty
                                ? 'La date de retour est obligatoire.'
                                : null,
                        onTap: () async {
                          final picked =
                              await _pickDateTime(
                            initial:
                                dateRetour ??
                                    dateDepart ??
                                    DateTime.now(),
                            firstDate: dateDepart,
                          );

                          if (picked == null) {
                            return;
                          }

                          setDialogState(() {
                            dateRetour = picked;
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller:
                            montantController,
                        keyboardType:
                            TextInputType.number,
                        decoration:
                            const InputDecoration(
                          labelText: 'Montant',
                          border:
                              OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller:
                            notesController,
                        maxLines: 3,
                        decoration:
                            const InputDecoration(
                          labelText: 'Notes',
                          border:
                              OutlineInputBorder(),
                        ),
                      ),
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
                FilledButton(
                  onPressed: () {
                    final borrowerIsEmpty =
                        borrowerController
                            .text
                            .trim()
                            .isEmpty;

                    final materialIsEmpty =
                        selectedMaterialId == null;

                    final motifIsEmpty =
                        motifController
                            .text
                            .trim()
                            .isEmpty;

                    final departIsEmpty =
                        dateDepart == null;

                    final retourIsEmpty =
                        dateRetour == null;

                    if (borrowerIsEmpty ||
                        materialIsEmpty ||
                        motifIsEmpty ||
                        departIsEmpty ||
                        retourIsEmpty) {
                      setDialogState(() {
                        showValidationErrors =
                            true;
                      });

                      return;
                    }

                    Navigator.of(
                      dialogContext,
                    ).pop(true);
                  },
                  child:
                      const Text('Créer'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != true || !mounted) {
      borrowerController.dispose();
      motifController.dispose();
      montantController.dispose();
      notesController.dispose();
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      final body = <String, dynamic>{
        'nom_emprunteur':
            borrowerController.text.trim(),
        'materiel':
            selectedMaterialId,
        'motif':
            motifController.text.trim(),
        'date_depart_prevue':
            dateDepart!
                .toUtc()
                .toIso8601String(),
        'date_retour_prevue':
            dateRetour!
                .toUtc()
                .toIso8601String(),
        'notes':
            notesController.text.trim(),
      };

      final montant =
          montantController.text.trim();

      if (montant.isNotEmpty) {
        body['montant'] = montant;
      }

      await Api.post(
        '/emprunts/',
        body,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Emprunt créé avec succès.',
          ),
        ),
      );

      await _load();
    } catch (_) {
      if (mounted) {
        _showError(
          'Impossible de créer l’emprunt.',
        );
      }
    } finally {
      borrowerController.dispose();
      motifController.dispose();
      montantController.dispose();
      notesController.dispose();

      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // ============================================================
  // DATE PICKER
  // ============================================================

  Future<DateTime?> _pickDateTime({
    required DateTime initial,
    DateTime? firstDate,
  }) async {
    final now = DateTime.now();

    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate ?? now,
      lastDate: DateTime(
        now.year + 10,
      ),
    );

    if (!mounted || date == null) {
      return null;
    }

    final time = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay.fromDateTime(initial),
    );

    if (!mounted || time == null) {
      return null;
    }

    return DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
  }

  Widget _dateField({
    required String label,
    required DateTime? value,
    required VoidCallback onTap,
    String? errorText,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius:
          BorderRadius.circular(4),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border:
              const OutlineInputBorder(),
          errorText: errorText,
          suffixIcon:
              const Icon(
            Icons.calendar_month_outlined,
          ),
        ),
        child: Text(
          value == null
              ? 'Sélectionner'
              : _formatApiDate(
                  value.toIso8601String(),
                ),
        ),
      ),
    );
  }

  // ============================================================
  // MATERIAL NAME
  // ============================================================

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

  // ============================================================
  // ERROR
  // ============================================================

  void _showError(
    String message,
  ) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior:
            SnackBarBehavior.floating,
        backgroundColor:
            Theme.of(context)
                .colorScheme
                .error,
        content: Text(message),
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
    final filtered =
        _filteredEmprunts();

    return Scaffold(
      appBar: AppBar(
        title:
            const Text('Emprunts'),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed:
                _loading ? null : _load,
            icon:
                const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton:
          Api.canWrite
              ? FloatingActionButton.extended(
                  onPressed:
                      _saving
                          ? null
                          : _showCreateDialog,
                  icon:
                      const Icon(Icons.add),
                  label:
                      const Text('Emprunt'),
                )
              : null,
      body: Column(
        children: [
          Material(
            color:
                Theme.of(context)
                    .colorScheme
                    .surface,
            child: SizedBox(
              width: double.infinity,
              child: TabBar(
                controller:
                    _tabController,
                onTap: (_) {
                  setState(() {});
                },
                isScrollable: false,
                tabs: const [
                  Tab(
                    icon:
                        Icon(Icons.schedule),
                    text: 'Planifié',
                  ),
                  Tab(
                    icon: Icon(
                      Icons.play_circle_outline,
                    ),
                    text: 'En cours',
                  ),
                  Tab(
                    icon: Icon(
                      Icons.warning_amber_outlined,
                    ),
                    text: 'En retard',
                  ),
                  Tab(
                    icon: Icon(Icons.history),
                    text: 'Historique',
                  ),
                ],
              ),
            ),
          ),

          // ======================================================
          // SEARCH
          // ======================================================

          Padding(
            padding:
                const EdgeInsets.fromLTRB(
              16,
              16,
              16,
              8,
            ),
            child: TextField(
              controller:
                  _searchController,
              onChanged: (_) {
                setState(() {});
              },
              decoration:
                  InputDecoration(
                hintText:
                    'Rechercher un emprunteur ou un matériel...',
                prefixIcon:
                    const Icon(Icons.search),
                suffixIcon:
                    _searchController
                            .text
                            .isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController
                                  .clear();

                              setState(() {});
                            },
                            icon:
                                const Icon(
                              Icons.clear,
                            ),
                          )
                        : null,
                border:
                    const OutlineInputBorder(),
              ),
            ),
          ),

          // ======================================================
          // LIST
          // ======================================================

          Expanded(
            child: _loading
                ? const Center(
                    child:
                        CircularProgressIndicator(),
                  )
                : RefreshIndicator(
                    onRefresh: _load,
                    child: filtered.isEmpty
                        ? ListView(
                            physics:
                                const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height:
                                    MediaQuery.of(
                                          context,
                                        ).size.height *
                                    0.25,
                              ),
                              Center(
                                child:
                                    Column(
                                  mainAxisSize:
                                      MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons
                                          .inventory_2_outlined,
                                      size: 52,
                                      color:
                                          Theme.of(
                                        context,
                                      )
                                              .colorScheme
                                              .outline,
                                    ),
                                    const SizedBox(
                                      height: 12,
                                    ),
                                    Text(
                                      'Aucun emprunt',
                                      style:
                                          TextStyle(
                                        fontSize:
                                            16,
                                        color:
                                            Theme.of(
                                          context,
                                        )
                                                .colorScheme
                                                .onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics:
                                const AlwaysScrollableScrollPhysics(),
                            padding:
                                const EdgeInsets.fromLTRB(
                              16,
                              8,
                              16,
                              100,
                            ),
                            itemCount:
                                filtered.length,
                            itemBuilder:
                                (
                              context,
                              index,
                            ) {
                              return _buildEmpruntCard(
                                filtered[index],
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // CARD
  // ============================================================

  Widget _buildEmpruntCard(
    Map<String, dynamic> emprunt,
  ) {
    final statut =
        _statut(emprunt);

    final materialName =
        _materialName(emprunt);

    final borrowerName =
        _borrowerName(emprunt);

    return Card(
      margin:
          const EdgeInsets.only(
        bottom: 10,
      ),
      child: InkWell(
        borderRadius:
            BorderRadius.circular(12),
        onTap: () {
          _openDetail(emprunt);
        },
        child: Padding(
          padding:
              const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                child: Icon(
                  Icons.inventory_2_outlined,
                  color:
                      _statutColor(
                    statut,
                    context,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Text(
                      borrowerName,
                      maxLines: 1,
                      overflow:
                          TextOverflow.ellipsis,
                      style:
                          const TextStyle(
                        fontSize: 15,
                        fontWeight:
                            FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      materialName,
                      maxLines: 2,
                      overflow:
                          TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color:
                            Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _statusChip(
                statut,
                context,
              ),
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusChip(
    String statut,
    BuildContext context,
  ) {
    final color =
        _statutColor(
      statut,
      context,
    );

    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration:
          BoxDecoration(
        color:
            color.withValues(alpha: 0.12),
        borderRadius:
            BorderRadius.circular(20),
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
}