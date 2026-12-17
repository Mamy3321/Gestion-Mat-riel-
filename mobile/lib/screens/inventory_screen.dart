import 'package:flutter/material.dart';

import '../api.dart';
import '../repositories/materiel_repository.dart';
import '../widgets.dart';
import 'material_detail_screen.dart';
import 'material_form_screen.dart';

class InventoryScreen extends StatefulWidget {
  final String? initialStatut;

  const InventoryScreen({
    super.key,
    this.initialStatut,
  });

  @override
  State<InventoryScreen> createState() =>
      _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  String _q = '';

  String? _statut;

  late Future<dynamic> _f;

  @override
  void initState() {
    super.initState();

    _setInitialStatut();

    _f = _fetch();
  }

  // ================================================================
  // NORMALISATION STATUT
  // ================================================================

  String _normalizeStatut(
    dynamic value,
  ) {
    final statut =
        value?.toString().trim() ?? '';

    // Ancienne valeur SQLite / ancien backend
    if (statut == 'dispo') {
      return 'disponible';
    }

    return statut;
  }

  // ================================================================
  // STATUT INITIAL
  // ================================================================

  void _setInitialStatut() {
    final initial =
        _normalizeStatut(
      widget.initialStatut,
    );

    if (initial.isEmpty ||
        initial == 'emprunte') {
      _statut = null;
      return;
    }

    _statut = initial;
  }

  // ================================================================
  // FETCH
  // ================================================================

  Future<dynamic> _fetch() async {
    if (Api.isOffline) {
      return _fetchLocal();
    }

    final qs = <String>[
      'root=true',
    ];

    final search = _q.trim();

    if (search.isNotEmpty) {
      qs.add(
        'search=${Uri.encodeQueryComponent(search)}',
      );
    }

    final statut =
        _normalizeStatut(_statut);

    if (statut.isNotEmpty &&
        statut != 'emprunte') {
      qs.add(
        'statut=${Uri.encodeQueryComponent(statut)}',
      );
    }

    final path =
        '/materiels/?${qs.join('&')}';

    debugPrint(
      'INVENTAIRE API => $path',
    );

    try {
      final result = await Api.get(
        path,
        cache: false,
      );

      debugPrint(
        'INVENTAIRE ONLINE SUCCESS',
      );

      return result;
    } catch (e, stack) {
      debugPrint(
        'INVENTAIRE API ERROR => $e',
      );

      debugPrintStack(
        stackTrace: stack,
      );

      Api.isOffline = true;

      debugPrint(
        'INVENTAIRE => PASSAGE AUTOMATIQUE EN MODE OFFLINE',
      );

      return _fetchLocal();
    }
  }

  // ================================================================
  // FETCH LOCAL SQLITE
  // ================================================================

  Future<List<Map<String, dynamic>>> _fetchLocal() async {
    debugPrint(
      '================================================',
    );

    debugPrint(
      'INVENTAIRE OFFLINE => SQLITE',
    );

    try {
      final local =
          await MaterielRepository.instance.getLocal(
        includeDeleted: false,
      );

      debugPrint(
        'INVENTAIRE SQLITE COUNT: ${local.length}',
      );

      final filtered =
          _filterLocalItems(local);

      debugPrint(
        'INVENTAIRE SQLITE FILTERED: ${filtered.length}',
      );

      return filtered;
    } catch (e, stack) {
      debugPrint(
        'INVENTAIRE SQLITE ERROR: $e',
      );

      debugPrintStack(
        stackTrace: stack,
      );

      throw ApiException(
        'Les données du matériel ne sont pas disponibles hors ligne.',
      );
    }
  }

  // ================================================================
  // FILTRE LOCAL SQLITE
  // ================================================================

  List<Map<String, dynamic>> _filterLocalItems(
    List<Map<String, dynamic>> source,
  ) {
    final search =
        _q.trim().toLowerCase();

    final statut =
        _normalizeStatut(_statut);

    final result =
        <Map<String, dynamic>>[];

    for (final item in source) {
      final material =
          Map<String, dynamic>.from(item);

      // ------------------------------------------------------------
      // ROOT UNIQUEMENT
      // ------------------------------------------------------------

      final parent =
          material['kit_parent'];

      if (parent != null &&
          parent.toString().trim().isNotEmpty &&
          parent.toString() != '0' &&
          parent.toString() != 'null') {
        continue;
      }

      // ------------------------------------------------------------
      // STATUT
      // ------------------------------------------------------------

      if (statut.isNotEmpty &&
          statut != 'emprunte') {
        final rawItemStatut =
            material['statut']
                    ?.toString()
                    .trim() ??
                '';

        final itemStatut =
            _normalizeStatut(
          rawItemStatut,
        );

        if (itemStatut != statut) {
          continue;
        }
      }

      // ------------------------------------------------------------
      // SEARCH
      // ------------------------------------------------------------

      if (search.isNotEmpty) {
        final values = [
          material['nom'],
          material['marque'],
          material['modele'],
          material['numero_serie'],
          material['qr_code'],
          material['categorie_nom'],
          material['categorie'],
        ];

        final searchable = values
            .map(
              (value) =>
                  value?.toString().toLowerCase() ?? '',
            )
            .join(' ');

        if (!searchable.contains(search)) {
          continue;
        }
      }

      // ------------------------------------------------------------
      // NORMALISATION POUR L'AFFICHAGE
      // ------------------------------------------------------------

      final normalized =
          Map<String, dynamic>.from(
        material,
      );

      normalized['statut'] =
          _normalizeStatut(
        material['statut'],
      );

      result.add(normalized);
    }

    return result;
  }

  // ================================================================
  // RELOAD
  // ================================================================

  Future<void> _reload() async {
    if (!mounted) {
      return;
    }

    final future = _fetch();

    setState(() {
      _f = future;
    });

    try {
      await future;
    } catch (_) {
      // Loader affiche déjà l'erreur.
    }
  }

  // ================================================================
  // AJOUTER UN MATÉRIEL
  // ================================================================

  Future<void> _addMaterial() async {
    if (Api.isOffline) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context)
          .showSnackBar(
        const SnackBar(
          content: Text(
            'L’ajout de matériel nécessite une connexion au serveur.',
          ),
        ),
      );

      return;
    }

    final result =
        await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const MaterialFormScreen(),
      ),
    );

    if (!mounted) {
      return;
    }

    if (result != null) {
      await _reload();
    }
  }

  // ================================================================
  // SELECT STATUT
  // ================================================================

  void _selectStatut(
    String? statut,
  ) {
    final normalized =
        statut == null
            ? null
            : _normalizeStatut(statut);

    if (normalized == 'emprunte') {
      return;
    }

    if (_statut == normalized) {
      return;
    }

    setState(() {
      _statut = normalized;
      _f = _fetch();
    });
  }

  // ================================================================
  // SEARCH
  // ================================================================

  void _search(
    String value,
  ) {
    final query =
        value.trim();

    if (_q == query) {
      return;
    }

    setState(() {
      _q = query;
      _f = _fetch();
    });
  }

  // ================================================================
  // OPEN MATERIAL DETAIL
  // ================================================================

  Future<void> _openMaterialDetail(
    int materialId,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            MaterialDetailScreen(
          id: materialId,
        ),
      ),
    );

    if (!mounted) {
      return;
    }

    await _reload();
  }

  // ================================================================
  // BUILD
  // ================================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Matériel',
        ),
        actions: [
          IconButton(
            tooltip:
                'Ajouter un matériel',
            onPressed:
                _addMaterial,
            icon: const Icon(
              Icons.add_rounded,
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ========================================================
            // FILTRES STATUT
            // ========================================================

            SingleChildScrollView(
              scrollDirection:
                  Axis.horizontal,
              padding:
                  const EdgeInsets.all(8),
              child: Row(
                children: [
                  Padding(
                    padding:
                        const EdgeInsets.only(
                      right: 6,
                    ),
                    child: ChoiceChip(
                      label:
                          const Text(
                        'Tous',
                      ),
                      selected:
                          _statut == null,
                      onSelected: (_) {
                        _selectStatut(
                          null,
                        );
                      },
                    ),
                  ),

                  for (final entry
                      in statutLabels.entries.where(
                    (entry) =>
                        entry.key !=
                        'emprunte',
                  ))
                    Padding(
                      padding:
                          const EdgeInsets.only(
                        right: 6,
                      ),
                      child: ChoiceChip(
                        label:
                            Text(
                          entry.value,
                        ),
                        selected:
                            _normalizeStatut(
                                  _statut,
                                ) ==
                                _normalizeStatut(
                                  entry.key,
                                ),
                        onSelected: (_) {
                          _selectStatut(
                            entry.key,
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),

            // ========================================================
            // RECHERCHE
            // ========================================================

            Padding(
              padding:
                  const EdgeInsets.fromLTRB(
                12,
                0,
                12,
                8,
              ),
              child: TextField(
                textInputAction:
                    TextInputAction.search,
                decoration:
                    const InputDecoration(
                  prefixIcon:
                      Icon(Icons.search),
                  hintText:
                      'Nom, marque, n° de série, code…',
                  border:
                      OutlineInputBorder(),
                ),
                onSubmitted:
                    _search,
              ),
            ),

            // ========================================================
            // LISTE
            // ========================================================

            Expanded(
              child: Loader(
                future: _f,
                onRefresh:
                    _reload,
                builder: (data) {
                  final items =
                      _normalizeItems(
                    data,
                  );

                  if (items.isEmpty) {
                    return ListView(
                      physics:
                          const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(
                          height: 80,
                        ),
                        Center(
                          child: Column(
                            mainAxisSize:
                                MainAxisSize.min,
                            children: [
                              Icon(
                                _statut ==
                                        'maintenance'
                                    ? Icons
                                        .build_circle_outlined
                                    : Icons
                                        .inventory_2_outlined,
                                size: 54,
                                color: Theme
                                    .of(
                                  context,
                                )
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                              const SizedBox(
                                height: 14,
                              ),
                              Text(
                                _statut ==
                                        'maintenance'
                                    ? 'Aucun matériel en maintenance'
                                    : 'Aucun matériel',
                                textAlign:
                                    TextAlign.center,
                                style:
                                    TextStyle(
                                  fontSize: 17,
                                  fontWeight:
                                      FontWeight.w600,
                                  color: Theme
                                      .of(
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
                    );
                  }

                  return ListView
                      .separated(
                    physics:
                        const AlwaysScrollableScrollPhysics(),
                    padding:
                        const EdgeInsets.only(
                      bottom: 30,
                    ),
                    itemCount:
                        items.length,
                    separatorBuilder:
                        (_, __) =>
                            const Divider(
                      height: 1,
                    ),
                    itemBuilder:
                        (
                      context,
                      index,
                    ) {
                      final raw =
                          items[index];

                      if (raw is! Map) {
                        return const SizedBox
                            .shrink();
                      }

                      final m =
                          Map<String,
                              dynamic>.from(
                        raw,
                      );

                      // ------------------------------------------------
                      // ID
                      // ------------------------------------------------

                      final materialId =
                          _parseId(
                        m['id'] ??
                            m['server_id'],
                      );

                      // ------------------------------------------------
                      // STATUT
                      // ------------------------------------------------

                      final statut =
                          _normalizeStatut(
                        m['statut'],
                      );

                      // ------------------------------------------------
                      // NOM
                      // ------------------------------------------------

                      final nom =
                          m['nom']
                                  ?.toString()
                                  .trim() ??
                              '';

                      // ------------------------------------------------
                      // CATEGORIE
                      // ------------------------------------------------

                      final categorie =
                          m['categorie_nom']
                                  ?.toString()
                                  .trim() ??
                              '';

                      // ------------------------------------------------
                      // MARQUE
                      // ------------------------------------------------

                      final marque =
                          m['marque']
                                  ?.toString()
                                  .trim() ??
                              '';

                      // ------------------------------------------------
                      // MODELE
                      // ------------------------------------------------

                      final modele =
                          m['modele']
                                  ?.toString()
                                  .trim() ??
                              '';

                      // ------------------------------------------------
                      // DETAILS
                      // ------------------------------------------------

                      final details = [
                        categorie,
                        marque,
                        modele,
                      ]
                          .where(
                            (value) =>
                                value.isNotEmpty,
                          )
                          .join(' • ');

                      // ------------------------------------------------
                      // NOM AFFICHÉ
                      // ------------------------------------------------

                      final displayName =
                          nom.isEmpty
                              ? 'Matériel'
                              : nom;

                      // ------------------------------------------------
                      // MATERIAL TILE
                      // ------------------------------------------------

                      return ListTile(
                        contentPadding:
                            const EdgeInsets
                                .symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        leading:
                            CircleAvatar(
                          backgroundColor:
                              statutColor(
                            statut,
                          ).withValues(
                            alpha: .15,
                          ),
                          child: Icon(
                            Icons
                                .videocam_outlined,
                            color:
                                statutColor(
                              statut,
                            ),
                          ),
                        ),
                        title: Text(
                          displayName,
                          maxLines: 1,
                          overflow:
                              TextOverflow
                                  .ellipsis,
                          style:
                              const TextStyle(
                            fontWeight:
                                FontWeight
                                    .w600,
                          ),
                        ),
                        subtitle:
                            details.isEmpty
                                ? null
                                : Text(
                                    details,
                                    maxLines: 2,
                                    overflow:
                                        TextOverflow
                                            .ellipsis,
                                  ),
                        trailing:
                            StatutChip(
                          statut,
                        ),
                        onTap:
                            materialId ==
                                    null
                                ? null
                                : () =>
                                    _openMaterialDetail(
                                      materialId,
                                    ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ================================================================
  // NORMALIZE ITEMS
  // ================================================================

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

    return [];
  }

  // ================================================================
  // PARSE ID
  // ================================================================

  int? _parseId(
    dynamic value,
  ) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    if (value != null) {
      return int.tryParse(
        value.toString(),
      );
    }

    return null;
  }
}