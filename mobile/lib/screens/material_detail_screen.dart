import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api.dart';
import '../repositories/materiel_repository.dart';
import '../widgets.dart';
import 'equipement_detail_screen.dart';
import 'material_form_screen.dart';

class MaterialDetailScreen extends StatefulWidget {
  final int id;

  const MaterialDetailScreen({
    super.key,
    required this.id,
  });

  @override
  State<MaterialDetailScreen> createState() =>
      _MaterialDetailScreenState();
}

class _MaterialDetailScreenState
    extends State<MaterialDetailScreen> {
  late Future<Map<String, dynamic>> _f = _fetch();

  Uint8List? _photoBytes;
  Uint8List? _qrBytes;

  bool _loadingImages = false;

  // ============================================================
  // REPOSITORY SQLITE
  // ============================================================

  MaterielRepository get _repository =>
      MaterielRepository.instance;

  // ============================================================
  // CACHE KEYS
  // ============================================================

  String get _photoCacheKey =>
      'materiel_photo_${widget.id}';

  String get _qrCacheKey =>
      'materiel_qr_${widget.id}';

  // ============================================================
  // JSON HELPERS
  // ============================================================

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return <String, dynamic>{};
  }

  List<dynamic> _asList(dynamic value) {
    if (value is List) {
      return List<dynamic>.from(value);
    }

    return <dynamic>[];
  }

  Map<String, dynamic> _decodeJsonMap(dynamic value) {
    if (value is Map<String, dynamic>) {
      return value;
    }

    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    if (value is String) {
      final text = value.trim();

      if (text.isEmpty) {
        return <String, dynamic>{};
      }

      try {
        final decoded = jsonDecode(text);

        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        // JSON invalide : on retourne simplement une map vide.
      }
    }

    return <String, dynamic>{};
  }

  // ============================================================
  // NORMALISATION SQLITE
  // ============================================================

  Map<String, dynamic> _normalizeLocalMaterial(
    dynamic local,
  ) {
    final raw = _asMap(local);

    final result = <String, dynamic>{
      ...raw,
    };

    // ----------------------------------------------------------
    // DONNEES JSON
    // ----------------------------------------------------------

    final donnees = _decodeJsonMap(
      raw['donnees'],
    );

    if (donnees.isNotEmpty) {
      result.addAll(donnees);
    }

    // ----------------------------------------------------------
    // ID SERVEUR
    // ----------------------------------------------------------

    final serverId = raw['server_id'];

    if (serverId != null) {
      result['id'] = serverId;
    }

    // ----------------------------------------------------------
    // COLONNES SQLITE PRIORITAIRES
    // ----------------------------------------------------------

    const fields = [
      'nom',
      'categorie',
      'categorie_nom',
      'marque',
      'modele',
      'numero_serie',
      'qr_code',
      'statut',
      'etat',
      'loue_a_tiers',
      'kit_parent',
      'photo',
    ];

    for (final field in fields) {
      final value = raw[field];

      if (value != null) {
        result[field] = value;
      }
    }

    return result;
  }

  // ============================================================
  // CACHE BYTES
  // ============================================================

  Future<void> _saveCachedBytes(
    String key,
    Uint8List bytes,
  ) async {
    if (bytes.isEmpty) {
      return;
    }

    try {
      final prefs =
          await SharedPreferences.getInstance();

      await prefs.setString(
        key,
        base64Encode(bytes),
      );
    } catch (_) {
      // Le cache ne doit jamais bloquer l'application.
    }
  }

  Future<Uint8List?> _getCachedBytes(
    String key,
  ) async {
    try {
      final prefs =
          await SharedPreferences.getInstance();

      final value = prefs.getString(key);

      if (value == null || value.trim().isEmpty) {
        return null;
      }

      final bytes = base64Decode(value);

      if (bytes.isEmpty) {
        return null;
      }

      return Uint8List.fromList(bytes);
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // CHARGEMENT CACHE IMAGES
  // ============================================================

  Future<void> _loadCachedImages() async {
    final photo = await _getCachedBytes(
      _photoCacheKey,
    );

    final qr = await _getCachedBytes(
      _qrCacheKey,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _photoBytes = photo;
      _qrBytes = qr;
    });
  }

  // ============================================================
  // CACHE IMAGES ONLINE
  // ============================================================

  Future<void> _cacheOnlineImages(
    Map<String, dynamic> material,
  ) async {
    if (Api.isOffline || _loadingImages) {
      return;
    }

    _loadingImages = true;

    try {
      // --------------------------------------------------------
      // PHOTO
      // --------------------------------------------------------

      final photo =
          material['photo']
                  ?.toString()
                  .trim() ??
              '';

      if (photo.isNotEmpty) {
        try {
          final Uint8List bytes =
              await Api.getFileByUrl(photo);

          if (bytes.isNotEmpty) {
            await _saveCachedBytes(
              _photoCacheKey,
              bytes,
            );

            if (mounted) {
              setState(() {
                _photoBytes = bytes;
              });
            }
          }
        } catch (_) {
          // On garde éventuellement le cache existant.
        }
      }

      // --------------------------------------------------------
      // QR CODE
      // --------------------------------------------------------

      final rawId =
          material['id'] ?? widget.id;

      final materialId =
          int.tryParse(
                rawId.toString(),
              ) ??
              widget.id;

      try {
        final qrUrl =
            '${Api.base}/materiels/$materialId/qr/';

        final Uint8List bytes =
            await Api.getFileByUrl(qrUrl);

        if (bytes.isNotEmpty) {
          await _saveCachedBytes(
            _qrCacheKey,
            bytes,
          );

          if (mounted) {
            setState(() {
              _qrBytes = bytes;
            });
          }
        }
      } catch (_) {
        // On garde éventuellement le cache existant.
      }
    } finally {
      _loadingImages = false;
    }
  }

  // ============================================================
  // CHARGEMENT ACCESSOIRES SQLITE
  // ============================================================

  Future<List<Map<String, dynamic>>> _loadLocalChildren(
    int parentId,
  ) async {
    final children =
        await _repository.getLocalChildren(
      parentId,
    );

    return children
        .map(_normalizeLocalMaterial)
        .toList();
  }

  // ============================================================
  // CHARGEMENT MATERIEL SQLITE
  // ============================================================

  Future<Map<String, dynamic>?> _loadLocalMaterial() async {
    final local =
        await _repository.getLocalByServerId(
      widget.id,
    );

    if (local == null) {
      return null;
    }

    final material =
        _normalizeLocalMaterial(local);

    material['id'] = widget.id;

    // ----------------------------------------------------------
    // ACCESSOIRES
    // ----------------------------------------------------------

    final accessoires =
        await _loadLocalChildren(
      widget.id,
    );

    material['accessoires'] = accessoires;

    // ----------------------------------------------------------
    // PARENT DU KIT
    // ----------------------------------------------------------

    final kitParent =
        material['kit_parent'];

    if (kitParent != null) {
      final parentId =
          int.tryParse(
        kitParent.toString(),
      );

      if (parentId != null) {
        final parent =
            await _repository.getLocalByServerId(
          parentId,
        );

        if (parent != null) {
          final parentMaterial =
              _normalizeLocalMaterial(
            parent,
          );

          final parentNom =
              parentMaterial['nom']
                      ?.toString()
                      .trim() ??
                  '';

          if (parentNom.isNotEmpty) {
            material['kit_parent_nom'] =
                parentNom;
          }
        }
      }
    }

    return material;
  }

  // ============================================================
  // FETCH ONLINE / OFFLINE
  // ============================================================

  Future<Map<String, dynamic>> _fetch() async {
    // ----------------------------------------------------------
    // CACHE IMAGES EN PREMIER
    // ----------------------------------------------------------

    await _loadCachedImages();

    // ----------------------------------------------------------
    // OFFLINE
    // ----------------------------------------------------------

    if (Api.isOffline) {
      final local =
          await _loadLocalMaterial();

      if (local != null) {
        return local;
      }

      throw ApiException(
        'Ce matériel n’est pas disponible hors ligne.',
      );
    }

    // ----------------------------------------------------------
    // ONLINE
    // ----------------------------------------------------------

    try {
      final data = await Api.get(
        '/materiels/${widget.id}/',
        cache: false,
      );

      final material = _asMap(data);

      if (material.isEmpty) {
        throw ApiException(
          'Matériel introuvable.',
        );
      }

      // --------------------------------------------------------
      // COMPLETER LES ACCESSOIRES DEPUIS SQLITE
      // --------------------------------------------------------

      final rawAccessoires =
          material['accessoires'];

      final accessoiresManquants =
          rawAccessoires == null ||
          (rawAccessoires is List &&
              rawAccessoires.isEmpty);

      if (accessoiresManquants) {
        final local =
            await _loadLocalMaterial();

        if (local != null) {
          final localAccessoires =
              local['accessoires'];

          if (localAccessoires is List &&
              localAccessoires.isNotEmpty) {
            material['accessoires'] =
                localAccessoires;
          }

          material['kit_parent_nom'] ??=
              local['kit_parent_nom'];

          material['photo'] ??=
              local['photo'];
        }
      }

      // --------------------------------------------------------
      // CACHE PHOTO + QR
      // --------------------------------------------------------

      await _cacheOnlineImages(
        material,
      );

      return material;
    } catch (_) {
      // --------------------------------------------------------
      // FALLBACK SQLITE
      // --------------------------------------------------------

      final local =
          await _loadLocalMaterial();

      if (local != null) {
        return local;
      }

      throw ApiException(
        'Impossible de charger ce matériel.',
      );
    }
  }

  // ============================================================
  // RELOAD
  // ============================================================

  Future<void> _reload() async {
    if (!mounted) {
      return;
    }

    setState(() {
      _f = _fetch();
    });

    try {
      await _f;
    } catch (_) {
      // Loader gère l'erreur.
    }
  }

  // ============================================================
  // MODIFIER
  // ============================================================

  Future<void> _edit() async {
    if (Api.isOffline) {
      toast(
        context,
        'Modification impossible hors ligne.',
      );
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MaterialFormScreen(
          id: widget.id,
        ),
      ),
    );

    if (result != null && mounted) {
      await _reload();
    }
  }

  // ============================================================
  // SUPPRIMER
  // ============================================================

  Future<void> _delete() async {
    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Supprimer le matériel ?',
          ),
          content: const Text(
            'Cette action est définitive. '
            'Le matériel sera supprimé de l’inventaire.',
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
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red,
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
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    if (Api.isOffline) {
      toast(
        context,
        'Suppression impossible hors ligne.',
      );
      return;
    }

    try {
      await Api.delete(
        '/materiels/${widget.id}/',
      );

      if (!mounted) {
        return;
      }

      toast(
        context,
        'Matériel supprimé avec succès.',
      );

      Navigator.pop(
        context,
        true,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      toast(
        context,
        e.toString(),
      );
    }
  }

  // ============================================================
  // MODIFIER UN EQUIPEMENT
  // ============================================================

  Future<void> _editEquipment(
    int equipmentId,
  ) async {
    if (Api.isOffline) {
      toast(
        context,
        'Modification impossible hors ligne.',
      );
      return;
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MaterialFormScreen(
          id: equipmentId,
        ),
      ),
    );

    if (result != null && mounted) {
      await _reload();
    }
  }

  // ============================================================
  // RETIRER UN EQUIPEMENT
  // ============================================================

  Future<void> _removeEquipment(
    int equipmentId,
    String equipmentName,
  ) async {
    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Retirer du parent',
          ),
          content: Text(
            'Voulez-vous retirer '
            '"$equipmentName" '
            'de ce matériel parent ?\n\n'
            'L’équipement ne sera pas supprimé. '
            'Il redeviendra disponible dans '
            'l’inventaire principal.',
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
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  true,
                );
              },
              child: const Text(
                'Retirer',
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      return;
    }

    if (Api.isOffline) {
      toast(
        context,
        'Modification impossible hors ligne.',
      );
      return;
    }

    try {
      await Api.patch(
        '/materiels/$equipmentId/',
        {
          'kit_parent': null,
        },
      );

      if (!mounted) {
        return;
      }

      toast(
        context,
        '"$equipmentName" a été retiré '
        'du matériel parent.',
      );

      await _reload();
    } catch (e) {
      if (!mounted) {
        return;
      }

      toast(
        context,
        'Erreur lors du retrait : $e',
      );
    }
  }

  // ============================================================
  // ETAT
  // ============================================================

  String _displayEtat(
    dynamic value,
  ) {
    switch (value?.toString()) {
      case 'neuf':
        return 'Neuf';

      case 'bon':
        return 'Bon';

      case 'use':
        return 'Usé';

      case 'hs':
        return 'Hors service';

      default:
        return value?.toString() ?? '-';
    }
  }

  // ============================================================
  // SOUS-TITRE EQUIPEMENT
  // ============================================================

  String _accessoireSubtitle(
    dynamic accessory,
  ) {
    final a = _asMap(accessory);

    final parts = <String>[];

    final categorie =
        a['categorie_nom']
                ?.toString()
                .trim() ??
            '';

    final marque =
        a['marque']
                ?.toString()
                .trim() ??
            '';

    final modele =
        a['modele']
                ?.toString()
                .trim() ??
            '';

    final numero =
        a['numero_serie']
                ?.toString()
                .trim() ??
            '';

    if (categorie.isNotEmpty) {
      parts.add(categorie);
    }

    if (marque.isNotEmpty) {
      parts.add(marque);
    }

    if (modele.isNotEmpty) {
      parts.add(modele);
    }

    if (numero.isNotEmpty) {
      parts.add('N° $numero');
    }

    if (parts.isEmpty) {
      return 'Équipement du kit';
    }

    return parts.join(' • ');
  }

  // ============================================================
  // IMAGE PLACEHOLDER
  // ============================================================

  Widget _imagePlaceholder({
    required IconData icon,
    required String message,
    double height = 230,
  }) {
    return Container(
      height: height,
      width: double.infinity,
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest,
        borderRadius:
            BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisAlignment:
            MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 56,
            color: Theme.of(context)
                .colorScheme
                .onSurfaceVariant,
          ),
          const SizedBox(
            height: 10,
          ),
          Text(
            message,
            style: TextStyle(
              color: Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // PHOTO
  // ============================================================

  Widget _photoWidget(
    String? photo,
  ) {
    // ----------------------------------------------------------
    // CACHE LOCAL
    // ----------------------------------------------------------

    final cachedPhoto = _photoBytes;

    if (cachedPhoto != null &&
        cachedPhoto.isNotEmpty) {
      return ClipRRect(
        borderRadius:
            BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          height: 260,
          color: Colors.black12,
          child: Image.memory(
            cachedPhoto,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (
              context,
              error,
              stackTrace,
            ) {
              return _imagePlaceholder(
                icon:
                    Icons.broken_image_outlined,
                message:
                    'Photo indisponible',
                height: 260,
              );
            },
          ),
        ),
      );
    }

    // ----------------------------------------------------------
    // OFFLINE SANS CACHE
    // ----------------------------------------------------------

    if (Api.isOffline) {
      return _imagePlaceholder(
        icon: Icons.cloud_off_outlined,
        message:
            'Photo non disponible hors ligne',
      );
    }

    // ----------------------------------------------------------
    // ONLINE
    // ----------------------------------------------------------

    final photoUrl =
        Api.fileUrl(photo);

    if (photoUrl.isEmpty) {
      return _imagePlaceholder(
        icon:
            Icons.inventory_2_outlined,
        message: 'Aucune photo',
      );
    }

    return ClipRRect(
      borderRadius:
          BorderRadius.circular(20),
      child: Container(
        width: double.infinity,
        height: 260,
        color: Colors.black12,
        child: Image.network(
          photoUrl,
          headers: Api.headers,
          fit: BoxFit.contain,
          errorBuilder: (
            context,
            error,
            stackTrace,
          ) {
            return _imagePlaceholder(
              icon:
                  Icons.broken_image_outlined,
              message:
                  'Photo indisponible',
              height: 260,
            );
          },
          loadingBuilder: (
            context,
            child,
            loadingProgress,
          ) {
            if (loadingProgress == null) {
              return child;
            }

            return const Center(
              child:
                  CircularProgressIndicator(),
            );
          },
        ),
      ),
    );
  }

  // ============================================================
  // SECTION CARD
  // ============================================================

  Widget _sectionCard({
    required String title,
    required Widget child,
    IconData? icon,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      clipBehavior:
          Clip.antiAlias,
      child: Padding(
        padding:
            const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 20,
                  ),
                  const SizedBox(
                    width: 9,
                  ),
                ],
                Expanded(
                  child: Text(
                    title,
                    style:
                        const TextStyle(
                      fontSize: 16,
                      fontWeight:
                          FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(
              height: 16,
            ),
            child,
          ],
        ),
      ),
    );
  }

  // ============================================================
  // INFORMATION ITEM
  // ============================================================

  Widget _infoItem({
    required String label,
    required String value,
    IconData? icon,
  }) {
    final displayValue =
        value.trim().isEmpty
            ? '-'
            : value;

    return Expanded(
      child: Padding(
        padding:
            const EdgeInsets.only(
          bottom: 16,
        ),
        child: Row(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 18,
                color: Theme.of(context)
                    .colorScheme
                    .primary,
              ),
              const SizedBox(
                width: 9,
              ),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(
                    height: 3,
                  ),
                  Text(
                    displayValue,
                    maxLines: 2,
                    overflow:
                        TextOverflow.ellipsis,
                    style:
                        const TextStyle(
                      fontSize: 14,
                      fontWeight:
                          FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // QR CODE
  // ============================================================

  Widget _qrSection(
    Map<String, dynamic> material,
  ) {
    final rawId =
        material['id'] ?? widget.id;

    final materialId =
        int.tryParse(
              rawId.toString(),
            ) ??
            widget.id;

    final qrCode =
        material['qr_code']
                ?.toString()
                .trim() ??
            '';

    final cachedQr = _qrBytes;

    final hasCachedQr =
        cachedQr != null &&
        cachedQr.isNotEmpty;

    return _sectionCard(
      title: 'Identification',
      icon: Icons.qr_code_2,
      child: Row(
        children: [
          Container(
            width: 116,
            height: 116,
            padding:
                const EdgeInsets.all(8),
            decoration:
                BoxDecoration(
              color: Colors.white,
              borderRadius:
                  BorderRadius.circular(14),
              border: Border.all(
                color: Theme.of(context)
                    .dividerColor,
              ),
            ),
            child: hasCachedQr
                ? Image.memory(
                    cachedQr,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (
                      context,
                      error,
                      stackTrace,
                    ) {
                      return const Icon(
                        Icons.qr_code_2,
                        size: 80,
                      );
                    },
                  )
                : Api.isOffline
                    ? const Icon(
                        Icons.qr_code_2,
                        size: 80,
                      )
                    : Image.network(
                        '${Api.base}/materiels/$materialId/qr/',
                        headers:
                            Api.headers,
                        fit: BoxFit.contain,
                        errorBuilder: (
                          context,
                          error,
                          stackTrace,
                        ) {
                          return const Icon(
                            Icons.qr_code_2,
                            size: 80,
                          );
                        },
                      ),
          ),
          const SizedBox(
            width: 18,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  'Code QR',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                  ),
                ),
                const SizedBox(
                  height: 5,
                ),
                SelectableText(
                  qrCode.isEmpty
                      ? '-'
                      : qrCode,
                  style:
                      const TextStyle(
                    fontSize: 15,
                    fontWeight:
                        FontWeight.w700,
                  ),
                ),
                const SizedBox(
                  height: 12,
                ),
                Text(
                  hasCachedQr
                      ? 'QR disponible hors ligne'
                      : Api.isOffline
                          ? 'Image QR non encore mise en cache'
                          : 'Identifiant unique du matériel',
                  style:
                      const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
                ),
              ],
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
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Fiche matériel',
        ),
        actions: [
          if (Api.isAdmin) ...[
            IconButton(
              tooltip: 'Modifier',
              onPressed: _edit,
              icon: const Icon(
                Icons.edit_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Supprimer',
              onPressed: _delete,
              icon: const Icon(
                Icons.delete_outline,
              ),
            ),
          ],
        ],
      ),
      body: Loader(
        future: _f,
        onRefresh: _reload,
        builder: (data) {
          final m = _asMap(data);

          final rawAccessoires =
              _asList(
            m['accessoires'],
          );

          final accessoires =
              rawAccessoires
                  .whereType<Map>()
                  .map(
                    (item) => _asMap(item),
                  )
                  .toList();

          final kitParentNom =
              m['kit_parent_nom']
                      ?.toString()
                      .trim() ??
                  '';

          final nom =
              m['nom']
                      ?.toString()
                      .trim() ??
                  '-';

          final categorie =
              m['categorie_nom']
                      ?.toString()
                      .trim() ??
                  m['categorie']
                      ?.toString()
                      .trim() ??
                  '-';

          final marque =
              m['marque']
                      ?.toString()
                      .trim() ??
                  '';

          final modele =
              m['modele']
                      ?.toString()
                      .trim() ??
                  '';

          final numeroSerie =
              m['numero_serie']
                      ?.toString()
                      .trim() ??
                  '';

          final etat =
              _displayEtat(
            m['etat'],
          );

          final statut =
              m['statut']
                      ?.toString()
                      .trim() ??
                  '';

          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              physics:
                  const AlwaysScrollableScrollPhysics(),
              padding:
                  const EdgeInsets.fromLTRB(
                16,
                12,
                16,
                32,
              ),
              children: [

                // =================================================
                // PHOTO
                // =================================================

                _photoWidget(
                  m['photo']?.toString(),
                ),

                const SizedBox(
                  height: 18,
                ),

                // =================================================
                // EN-TETE
                // =================================================

                Row(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            nom,
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(
                                  fontWeight:
                                      FontWeight.w800,
                                ),
                          ),
                          const SizedBox(
                            height: 5,
                          ),
                          Text(
                            categorie,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      width: 12,
                    ),
                    StatutChip(
                      statut,
                    ),
                  ],
                ),

                const SizedBox(
                  height: 18,
                ),

                // =================================================
                // INFORMATIONS
                // =================================================

                _sectionCard(
                  title:
                      'Informations du matériel',
                  icon:
                      Icons.info_outline,
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          _infoItem(
                            label:
                                'Catégorie',
                            value:
                                categorie,
                            icon: Icons
                                .category_outlined,
                          ),
                          const SizedBox(
                            width: 12,
                          ),
                          _infoItem(
                            label:
                                'État',
                            value:
                                etat,
                            icon: Icons
                                .verified_outlined,
                          ),
                        ],
                      ),
                      Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          _infoItem(
                            label:
                                'Marque',
                            value:
                                marque,
                            icon: Icons
                                .business_outlined,
                          ),
                          const SizedBox(
                            width: 12,
                          ),
                          _infoItem(
                            label:
                                'Modèle',
                            value:
                                modele,
                            icon: Icons
                                .devices_outlined,
                          ),
                        ],
                      ),
                      Row(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          _infoItem(
                            label:
                                'N° de série',
                            value:
                                numeroSerie,
                            icon: Icons
                                .numbers_outlined,
                          ),
                          const SizedBox(
                            width: 12,
                          ),
                          _infoItem(
                            label:
                                'Statut',
                            value:
                                statutLabels[
                                        statut] ??
                                    statut,
                            icon: Icons
                                .radio_button_checked_outlined,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(
                  height: 12,
                ),

                // =================================================
                // QR CODE
                // =================================================

                _qrSection(m),

                // =================================================
                // KIT PARENT
                // =================================================

                if (kitParentNom.isNotEmpty) ...[
                  const SizedBox(
                    height: 12,
                  ),
                  _sectionCard(
                    title: 'Kit parent',
                    icon: Icons
                        .account_tree_outlined,
                    child: Container(
                      width:
                          double.infinity,
                      padding:
                          const EdgeInsets.all(12),
                      decoration:
                          BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        borderRadius:
                            BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons
                                .inventory_2_outlined,
                            color: Theme.of(context)
                                .colorScheme
                                .primary,
                          ),
                          const SizedBox(
                            width: 12,
                          ),
                          Expanded(
                            child: Text(
                              kitParentNom,
                              style:
                                  const TextStyle(
                                fontWeight:
                                    FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // =================================================
                // ACCESSOIRES
                // =================================================

                if (accessoires.isNotEmpty) ...[
                  const SizedBox(
                    height: 12,
                  ),
                  _sectionCard(
                    title:
                        'Équipements du kit',
                    icon: Icons
                        .extension_outlined,
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Text(
                              '${accessoires.length} équipement'
                              '${accessoires.length > 1 ? 's' : ''}',
                              style: TextStyle(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(
                          height: 8,
                        ),
                        for (
                          int i = 0;
                          i < accessoires.length;
                          i++
                        ) ...[
                          _equipmentTile(
                            accessoires[i],
                          ),
                          if (i <
                              accessoires.length - 1)
                            const Divider(
                              height: 1,
                            ),
                        ],
                      ],
                    ),
                  ),
                ],

                const SizedBox(
                  height: 8,
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ============================================================
  // EQUIPEMENT TILE
  // ============================================================

  Widget _equipmentTile(
    Map<String, dynamic> accessory,
  ) {
    final equipmentId =
        int.tryParse(
      accessory['id']?.toString() ?? '',
    );

    final rawEquipmentName =
        accessory['nom']
                ?.toString()
                .trim() ??
            '';

    final equipmentName =
        rawEquipmentName.isNotEmpty
            ? rawEquipmentName
            : 'Équipement';

    final qrCode =
        accessory['qr_code']
                ?.toString()
                .trim() ??
            '';

    final subtitle =
        _accessoireSubtitle(
      accessory,
    );

    return ListTile(
      contentPadding:
          const EdgeInsets.symmetric(
        vertical: 6,
      ),
      leading: Container(
        width: 44,
        height: 44,
        decoration:
            BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .surfaceContainerHighest,
          borderRadius:
              BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.extension_outlined,
          color: Theme.of(context)
              .colorScheme
              .primary,
        ),
      ),
      title: Text(
        equipmentName,
        maxLines: 1,
        overflow:
            TextOverflow.ellipsis,
        style:
            const TextStyle(
          fontWeight:
              FontWeight.w700,
        ),
      ),
      subtitle: Padding(
        padding:
            const EdgeInsets.only(
          top: 4,
        ),
        child: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Text(
              subtitle,
              maxLines: 2,
              overflow:
                  TextOverflow.ellipsis,
            ),
            if (qrCode.isNotEmpty) ...[
              const SizedBox(
                height: 2,
              ),
              Text(
                'QR : $qrCode',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      trailing:
          Api.isAdmin && equipmentId != null
              ? PopupMenuButton<String>(
                  tooltip: 'Actions',
                  onSelected:
                      (value) async {
                    if (value == 'edit') {
                      await _editEquipment(
                        equipmentId,
                      );
                    } else if (value ==
                        'remove') {
                      await _removeEquipment(
                        equipmentId,
                        equipmentName,
                      );
                    }
                  },
                  itemBuilder:
                      (context) =>
                          const [
                    PopupMenuItem<String>(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(
                            Icons
                                .edit_outlined,
                          ),
                          SizedBox(
                            width: 10,
                          ),
                          Text(
                            'Modifier',
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem<String>(
                      value: 'remove',
                      child: Row(
                        children: [
                          Icon(
                            Icons
                                .link_off_outlined,
                          ),
                          SizedBox(
                            width: 10,
                          ),
                          Text(
                            'Retirer du parent',
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : const Icon(
                  Icons.chevron_right_rounded,
                ),
      onTap:
          equipmentId == null
              ? null
              : () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          EquipmentDetailScreen(
                        id: equipmentId,
                      ),
                    ),
                  );

                  if (mounted) {
                    await _reload();
                  }
                },
    );
  }
}