import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../api.dart';
import '../widgets.dart';

class MaterialFormScreen extends StatefulWidget {
  final int? id;

  const MaterialFormScreen({
    super.key,
    this.id,
  });

  bool get isEdit => id != null;

  @override
  State<MaterialFormScreen> createState() =>
      _MaterialFormScreenState();
}

class _MaterialFormScreenState
    extends State<MaterialFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final ImagePicker _picker = ImagePicker();

  final _nom = TextEditingController();
  final _marque = TextEditingController();
  final _modele = TextEditingController();
  final _numeroSerie = TextEditingController();

  List<dynamic> _categories = [];
  List<dynamic> _parents = [];

  int? _categorie;
  int? _kitParentId;

  String _etat = 'bon';

  // ================================================================
  // IMPORTANT :
  // La valeur officielle est maintenant "disponible".
  // ================================================================
  String _statut = 'disponible';

  bool _loading = false;
  bool _loadingData = false;
  bool _loadingParents = true;

  Uint8List? _photoBytes;
  String? _photoName;
  String? _existingPhotoUrl;

  @override
  void initState() {
    super.initState();

    if (widget.isEdit) {
      _load();
    } else {
      _loadCategories();
      _loadParents();
    }
  }

  @override
  void dispose() {
    _nom.dispose();
    _marque.dispose();
    _modele.dispose();
    _numeroSerie.dispose();

    super.dispose();
  }

  // ================================================================
  // NORMALISATION STATUT
  // ================================================================

  String _normalizeStatut(dynamic value) {
    final statut =
        value?.toString().trim() ?? '';

    // Ancienne valeur du backend / SQLite
    if (statut == 'dispo') {
      return 'disponible';
    }

    // Valeurs valides
    if (statut == 'disponible' ||
        statut == 'maintenance' ||
        statut == 'hors_service') {
      return statut;
    }

    // Les statuts automatiques ne doivent pas être
    // sélectionnés manuellement dans ce formulaire.
    if (statut == 'tournage' ||
        statut == 'emprunte') {
      return statut;
    }

    return 'disponible';
  }

  // ================================================================
  // STATUT MODIFIABLE
  // ================================================================

  bool _isManualStatut(String statut) {
    return statut == 'disponible' ||
        statut == 'maintenance' ||
        statut == 'hors_service';
  }

  // ================================================================
  // INT
  // ================================================================

  int? _toInt(dynamic value) {
    if (value == null) {
      return null;
    }

    if (value is int) {
      return value;
    }

    return int.tryParse(
      value.toString(),
    );
  }

  // ================================================================
  // PHOTO
  // ================================================================

  Future<void> _pickPhoto() async {
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );

      if (image == null) {
        return;
      }

      final bytes = await image.readAsBytes();

      if (!mounted) {
        return;
      }

      setState(() {
        _photoBytes = bytes;
        _photoName = image.name;
        _existingPhotoUrl = null;
      });
    } catch (e) {
      if (mounted) {
        toast(
          context,
          'Impossible de sélectionner la photo : $e',
        );
      }
    }
  }

  void _removePhoto() {
    setState(() {
      _photoBytes = null;
      _photoName = null;
      _existingPhotoUrl = null;
    });
  }

  Widget _photoPreview() {
    if (_photoBytes != null) {
      return Image.memory(
        _photoBytes!,
        width: double.infinity,
        height: 220,
        fit: BoxFit.cover,
      );
    }

    if (_existingPhotoUrl != null &&
        _existingPhotoUrl!.trim().isNotEmpty) {
      final url = Api.fileUrl(
        _existingPhotoUrl,
      );

      return Image.network(
        url,
        width: double.infinity,
        height: 220,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) {
          return _emptyPhoto();
        },
      );
    }

    return _emptyPhoto();
  }

  Widget _emptyPhoto() {
    return Container(
      width: double.infinity,
      height: 220,
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_outlined,
              size: 54,
              color: Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant,
            ),
            const SizedBox(height: 8),
            Text(
              'Aucune photo',
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme
                    .onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoField() {
    final hasPhoto =
        _photoBytes != null ||
        (_existingPhotoUrl != null &&
            _existingPhotoUrl!
                .trim()
                .isNotEmpty);

    return Column(
      crossAxisAlignment:
          CrossAxisAlignment.start,
      children: [
        Text(
          'Photo',
          style: Theme.of(context)
              .textTheme
              .titleMedium,
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius:
              BorderRadius.circular(12),
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .outline,
              ),
              borderRadius:
                  BorderRadius.circular(12),
            ),
            child: _photoPreview(),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    _loading
                        ? null
                        : _pickPhoto,
                icon: const Icon(
                  Icons.photo_library_outlined,
                ),
                label: Text(
                  hasPhoto
                      ? 'Changer la photo'
                      : 'Choisir une photo',
                ),
              ),
            ),
            if (hasPhoto) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip:
                    'Supprimer la photo',
                onPressed:
                    _loading
                        ? null
                        : _removePhoto,
                icon: const Icon(
                  Icons.delete_outline,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  // ================================================================
  // CATEGORIES
  // ================================================================

  Future<void> _loadCategories() async {
    try {
      final data = await Api.get(
        '/categories/',
        cache: false,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _categories =
            data is List ? data : [];
      });
    } catch (e) {
      if (mounted) {
        toast(
          context,
          e.toString(),
        );
      }
    }
  }

  // ================================================================
  // PARENTS
  // ================================================================

  Future<void> _loadParents() async {
    try {
      final data = await Api.get(
        '/materiels/',
        cache: false,
      );

      if (!mounted) {
        return;
      }

      List<dynamic> all = [];

      if (data is List) {
        all = data;
      } else if (data is Map &&
          data['results'] is List) {
        all = data['results'];
      }

      final parents = all.where((item) {
        if (item is! Map) {
          return false;
        }

        return item['kit_parent'] == null;
      }).toList();

      final filtered = parents.where((item) {
        final id = _toInt(item['id']);

        return id != widget.id;
      }).toList();

      setState(() {
        _parents = filtered;
        _loadingParents = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _loadingParents = false;
      });

      toast(
        context,
        'Impossible de charger les kits parents : $e',
      );
    }
  }

  // ================================================================
  // LOAD
  // ================================================================

  Future<void> _load() async {
    setState(() {
      _loadingData = true;
    });

    try {
      final results = await Future.wait([
        Api.get(
          '/materiels/${widget.id}/',
          cache: false,
        ),
        Api.get(
          '/categories/',
          cache: false,
        ),
        Api.get(
          '/materiels/',
          cache: false,
        ),
      ]);

      if (!mounted) {
        return;
      }

      final m = results[0];

      final categories =
          results[1] is List
              ? List<dynamic>.from(
                  results[1],
                )
              : <dynamic>[];

      List<dynamic> all = [];

      if (results[2] is List) {
        all = List<dynamic>.from(
          results[2],
        );
      } else if (results[2] is Map &&
          results[2]['results'] is List) {
        all = List<dynamic>.from(
          results[2]['results'],
        );
      }

      final parents = all.where((item) {
        if (item is! Map) {
          return false;
        }

        final id = _toInt(item['id']);

        return item['kit_parent'] == null &&
            id != widget.id;
      }).toList();

      final loadedStatut =
          _normalizeStatut(
        m['statut'],
      );

      setState(() {
        _categories = categories;
        _parents = parents;

        _nom.text =
            m['nom']?.toString() ?? '';

        _marque.text =
            m['marque']?.toString() ?? '';

        _modele.text =
            m['modele']?.toString() ?? '';

        _numeroSerie.text =
            m['numero_serie']?.toString() ?? '';

        _etat =
            m['etat']?.toString() ?? 'bon';

        _statut = loadedStatut;

        _categorie =
            _toInt(m['categorie']);

        final kitParent =
            m['kit_parent'];

        if (kitParent is Map) {
          _kitParentId =
              _toInt(kitParent['id']);
        } else {
          _kitParentId =
              _toInt(kitParent);
        }

        final photo =
            m['photo']?.toString();

        _existingPhotoUrl =
            photo == null ||
                    photo.isEmpty
                ? null
                : photo;

        _loadingData = false;
        _loadingParents = false;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _loadingData = false;
        _loadingParents = false;
      });

      toast(
        context,
        e.toString(),
      );
    }
  }

  // ================================================================
  // SAVE
  // ================================================================

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_categorie == null) {
      toast(
        context,
        'Sélectionnez une catégorie.',
      );
      return;
    }

    // --------------------------------------------------------------
    // Si le matériel est en tournage ou emprunté,
    // on ne doit pas envoyer ces statuts comme choix manuel.
    // On conserve uniquement les statuts manuels.
    // --------------------------------------------------------------

    if (!_isManualStatut(_statut)) {
      toast(
        context,
        'Le statut « $_statut » est géré automatiquement.',
      );
      return;
    }

    setState(() {
      _loading = true;
    });

    final payload =
        <String, dynamic>{
      'nom': _nom.text.trim(),
      'categorie': _categorie,
      'marque': _marque.text.trim(),
      'modele': _modele.text.trim(),
      'numero_serie':
          _numeroSerie.text.trim(),
      'etat': _etat,

      // IMPORTANT :
      // valeur envoyée au backend = disponible
      // et non plus dispo.
      'statut': _normalizeStatut(
        _statut,
      ),

      'kit_parent': _kitParentId,
    };

    try {
      dynamic result;

      // ------------------------------------------------------------
      // AVEC PHOTO
      // ------------------------------------------------------------

      if (_photoBytes != null) {
        if (widget.isEdit) {
          result =
              await Api.patchMultipart(
            '/materiels/${widget.id}/',
            payload: payload,
            photoBytes: _photoBytes,
            photoName:
                _photoName ?? 'materiel.jpg',
          );
        } else {
          result =
              await Api.postMultipart(
            '/materiels/',
            payload: payload,
            photoBytes: _photoBytes,
            photoName:
                _photoName ?? 'materiel.jpg',
          );
        }
      }

      // ------------------------------------------------------------
      // SANS PHOTO
      // ------------------------------------------------------------

      else {
        if (widget.isEdit) {
          result = await Api.patch(
            '/materiels/${widget.id}/',
            payload,
          );
        } else {
          result = await Api.post(
            '/materiels/',
            payload,
          );
        }
      }

      if (!mounted) {
        return;
      }

      toast(
        context,
        widget.isEdit
            ? 'Matériel modifié avec succès.'
            : 'Matériel ajouté avec succès.',
      );

      Navigator.pop(
        context,
        result,
      );
    } catch (e) {
      if (mounted) {
        toast(
          context,
          e.toString(),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // ================================================================
  // DECORATION
  // ================================================================

  InputDecoration _decoration(
    String label, {
    IconData? icon,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon:
          icon == null ? null : Icon(icon),
      border:
          const OutlineInputBorder(),
    );
  }

  // ================================================================
  // KIT PARENT
  // ================================================================

  Widget _kitParentField() {
    if (_loadingParents) {
      return const Padding(
        padding: EdgeInsets.symmetric(
          vertical: 8,
        ),
        child:
            LinearProgressIndicator(),
      );
    }

    return DropdownButtonFormField<int?>(
      initialValue: _kitParentId,
      decoration: const InputDecoration(
        labelText: 'Kit Parent',
        prefixIcon: Icon(
          Icons.account_tree_outlined,
        ),
        border:
            OutlineInputBorder(),
        helperText:
            'Aucun = matériel principal',
      ),
      items: [
        const DropdownMenuItem<int?>(
          value: null,
          child: Text(
            'Aucun — matériel principal',
          ),
        ),
        ..._parents.map((parent) {
          if (parent is! Map) {
            return const DropdownMenuItem<
                int?>(
              value: null,
              child: Text(
                'Matériel',
              ),
            );
          }

          final id =
              _toInt(parent['id']);

          if (id == null) {
            return const DropdownMenuItem<
                int?>(
              value: null,
              child: Text(
                'Matériel sans ID',
              ),
            );
          }

          final nom =
              parent['nom']?.toString() ??
                  'Matériel';

          final qr =
              parent['qr_code']
                      ?.toString() ??
                  '';

          return DropdownMenuItem<int?>(
            value: id,
            child: Text(
              qr.isEmpty
                  ? nom
                  : '$nom — $qr',
              overflow:
                  TextOverflow.ellipsis,
            ),
          );
        }),
      ],
      onChanged: (value) {
        setState(() {
          _kitParentId = value;
        });
      },
    );
  }

  // ================================================================
  // BUILD
  // ================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isEdit
              ? 'Modifier le matériel'
              : 'Ajouter un matériel',
        ),
      ),
      body: _loadingData
          ? const Center(
              child:
                  CircularProgressIndicator(),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding:
                    const EdgeInsets.all(16),
                children: [
                  Text(
                    widget.isEdit
                        ? 'Modifier le matériel'
                        : 'Nouveau matériel',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge,
                  ),

                  const SizedBox(
                    height: 20,
                  ),

                  // ==================================================
                  // PHOTO
                  // ==================================================

                  _photoField(),

                  const SizedBox(
                    height: 20,
                  ),

                  // ==================================================
                  // NOM
                  // ==================================================

                  TextFormField(
                    controller: _nom,
                    decoration:
                        _decoration(
                      'Nom *',
                      icon: Icons
                          .inventory_2_outlined,
                    ),
                    validator: (v) {
                      if (v == null ||
                          v.trim().isEmpty) {
                        return 'Le nom est obligatoire.';
                      }

                      return null;
                    },
                  ),

                  const SizedBox(
                    height: 12,
                  ),

                  // ==================================================
                  // CATEGORIE
                  // ==================================================

                  DropdownButtonFormField<int>(
                    initialValue:
                        _categories.any(
                      (c) =>
                          _toInt(c['id']) ==
                          _categorie,
                    )
                            ? _categorie
                            : null,
                    decoration:
                        _decoration(
                      'Catégorie *',
                      icon: Icons
                          .category_outlined,
                    ),
                    items: _categories
                        .map<
                            DropdownMenuItem<
                                int>?>(
                          (c) {
                            final id =
                                _toInt(
                              c['id'],
                            );

                            if (id == null) {
                              return null;
                            }

                            return DropdownMenuItem<
                                int>(
                              value: id,
                              child: Text(
                                c['nom']
                                        ?.toString() ??
                                    'Catégorie',
                              ),
                            );
                          },
                        )
                        .whereType<
                            DropdownMenuItem<
                                int>>()
                        .toList(),
                    onChanged: (value) {
                      setState(() {
                        _categorie =
                            value;
                      });
                    },
                    validator: (value) {
                      if (value == null) {
                        return 'Sélectionnez une catégorie.';
                      }

                      return null;
                    },
                  ),

                  const SizedBox(
                    height: 12,
                  ),

                  // ==================================================
                  // KIT PARENT
                  // ==================================================

                  _kitParentField(),

                  const SizedBox(
                    height: 12,
                  ),

                  // ==================================================
                  // MARQUE
                  // ==================================================

                  TextFormField(
                    controller: _marque,
                    decoration:
                        _decoration(
                      'Marque',
                      icon: Icons
                          .branding_watermark_outlined,
                    ),
                  ),

                  const SizedBox(
                    height: 12,
                  ),

                  // ==================================================
                  // MODELE
                  // ==================================================

                  TextFormField(
                    controller: _modele,
                    decoration:
                        _decoration(
                      'Modèle',
                      icon: Icons
                          .devices_other_outlined,
                    ),
                  ),

                  const SizedBox(
                    height: 12,
                  ),

                  // ==================================================
                  // NUMERO DE SERIE
                  // ==================================================

                  TextFormField(
                    controller:
                        _numeroSerie,
                    decoration:
                        _decoration(
                      'N° de série',
                      icon: Icons
                          .confirmation_number_outlined,
                    ),
                  ),

                  const SizedBox(
                    height: 16,
                  ),

                  // ==================================================
                  // ETAT
                  // ==================================================

                  DropdownButtonFormField<String>(
                    initialValue: _etat,
                    decoration:
                        _decoration(
                      'État',
                      icon: Icons
                          .health_and_safety_outlined,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'neuf',
                        child:
                            Text('Neuf'),
                      ),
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
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }

                      setState(() {
                        _etat = value;
                      });
                    },
                  ),

                  const SizedBox(
                    height: 12,
                  ),

                  // ==================================================
                  // STATUT
                  // ==================================================

                  DropdownButtonFormField<String>(
                    // ------------------------------------------------
                    // Si l'ancien backend/SQLite renvoie "dispo",
                    // on l'affiche comme "disponible".
                    // ------------------------------------------------
                    initialValue:
                        _isManualStatut(
                          _statut,
                        )
                            ? _statut
                            : 'disponible',

                    decoration:
                        _decoration(
                      'Statut',
                      icon: Icons
                          .flag_outlined,
                    ),

                    // ------------------------------------------------
                    // IMPORTANT :
                    // "tournage" et "emprunte" ne sont pas
                    // modifiables manuellement.
                    // ------------------------------------------------
                    items: const [
                      DropdownMenuItem(
                        value: 'disponible',
                        child: Text(
                          'Disponible',
                        ),
                      ),
                      DropdownMenuItem(
                        value:
                            'maintenance',
                        child: Text(
                          'En maintenance',
                        ),
                      ),
                      DropdownMenuItem(
                        value:
                            'hors_service',
                        child: Text(
                          'Hors service',
                        ),
                      ),
                    ],

                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }

                      setState(() {
                        _statut = value;
                      });
                    },
                  ),

                  const SizedBox(
                    height: 24,
                  ),

                  // ==================================================
                  // SAVE
                  // ==================================================

                  SizedBox(
                    height: 50,
                    child:
                        FilledButton.icon(
                      onPressed:
                          _loading
                              ? null
                              : _save,
                      icon: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth:
                                    2,
                              ),
                            )
                          : const Icon(
                              Icons
                                  .save_outlined,
                            ),
                      label: Text(
                        _loading
                            ? 'Enregistrement...'
                            : widget.isEdit
                                ? 'Enregistrer les modifications'
                                : 'Ajouter le matériel',
                      ),
                    ),
                  ),

                  const SizedBox(
                    height: 30,
                  ),
                ],
              ),
            ),
    );
  }
}