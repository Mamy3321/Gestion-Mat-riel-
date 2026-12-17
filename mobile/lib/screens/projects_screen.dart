import 'package:flutter/material.dart';

import '../api.dart';
import '../widgets.dart';
import 'project_detail_screen.dart';

class ProjectsScreen extends StatefulWidget {
  final String? initialStatut;

  const ProjectsScreen({
    super.key,
    this.initialStatut,
  });

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen>
    with SingleTickerProviderStateMixin {
  late Future<dynamic> _future;
  late TabController _tabController;

  final TextEditingController _searchController =
      TextEditingController();

  bool _isReloading = false;
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();

    _future = _fetch();

    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: _initialTabIndex(),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  int _initialTabIndex() {
    switch (widget.initialStatut) {
      case 'preparation':
        return 0;

      case 'en_cours':
        return 1;

      case 'termine':
      case 'historique':
      case 'annule':
        return 2;

      default:
        return 0;
    }
  }

  String _dateOnly(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');

    return '$year-$month-$day';
  }

  DateTime? _parseDateOnly(dynamic value) {
    if (value == null) {
      return null;
    }

    final text = value.toString().trim();

    if (text.isEmpty) {
      return null;
    }

    final datePart = text.length >= 10
        ? text.substring(0, 10)
        : text;

    final parsed = DateTime.tryParse(datePart);

    if (parsed == null) {
      return null;
    }

    return DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
    );
  }

  String _displayDate(dynamic value) {
    final date = _parseDateOnly(value);

    if (date == null) {
      return '-';
    }

    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');

    return '$day/$month/${date.year}';
  }

  String _displayPeriod(
    dynamic debut,
    dynamic fin,
  ) {
    return '${_displayDate(debut)} → ${_displayDate(fin)}';
  }

  String _projectStatus(dynamic value) {
    final status = value?.toString().trim() ?? '';

    switch (status) {
      case 'preparation':
        return 'preparation';

      case 'en_cours':
        return 'en_cours';

      case 'termine':
        return 'termine';

      case 'annule':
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

  IconData _projectStatusIcon(String status) {
    switch (status) {
      case 'preparation':
        return Icons.schedule_outlined;

      case 'en_cours':
        return Icons.play_circle_outline;

      case 'termine':
        return Icons.check_circle_outline;

      case 'annule':
        return Icons.cancel_outlined;

      default:
        return Icons.help_outline;
    }
  }

  Color _projectStatusColor(
    BuildContext context,
    String status,
  ) {
    final scheme = Theme.of(context).colorScheme;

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

  Future<dynamic> _fetch() {
    return Api.get(
      '/projets/',
      cache: false,
    );
  }

  Future<void> _reload() async {
    if (!mounted || _isReloading) {
      return;
    }

    _isReloading = true;

    try {
      /*
       * On attend la fin du frame courant avant de remplacer
       * le Future utilisé par Loader.
       *
       * Cela évite de modifier l'arbre pendant qu'un TabBarView,
       * un Dialog ou une route est encore en train de se reconstruire.
       */
      await Future<void>.delayed(
        const Duration(milliseconds: 80),
      );

      if (!mounted) {
        return;
      }

      final future = _fetch();

      setState(() {
        _future = future;
      });

      await future.catchError((_) {});
    } finally {
      _isReloading = false;
    }
  }

  Future<void> _reloadAfterNavigation() async {
    if (!mounted) {
      return;
    }

    /*
     * Laisse Flutter terminer complètement la transition
     * de la route avant de reconstruire Loader + TabBarView.
     */
    await Future<void>.delayed(
      const Duration(milliseconds: 120),
    );

    if (!mounted) {
      return;
    }

    await _reload();
  }

  List<Map<String, dynamic>> _projectsFromData(
    dynamic data,
  ) {
    if (data is List) {
      return data
          .whereType<Map>()
          .map(
            (item) => Map<String, dynamic>.from(item),
          )
          .toList();
    }

    if (data is Map && data['results'] is List) {
      return (data['results'] as List)
          .whereType<Map>()
          .map(
            (item) => Map<String, dynamic>.from(item),
          )
          .toList();
    }

    return <Map<String, dynamic>>[];
  }

  List<Map<String, dynamic>> _filterProjects(
    List<Map<String, dynamic>> projects,
    int tabIndex,
  ) {
    final search =
        _searchController.text.trim().toLowerCase();

    return projects.where((project) {
      final status = _projectStatus(
        project['statut'],
      );

      bool statusMatch;

      if (tabIndex == 0) {
        statusMatch = status == 'preparation';
      } else if (tabIndex == 1) {
        statusMatch = status == 'en_cours';
      } else {
        statusMatch =
            status == 'termine' || status == 'annule';
      }

      if (!statusMatch) {
        return false;
      }

      if (search.isEmpty) {
        return true;
      }

      final nom =
          project['nom']?.toString().trim().toLowerCase() ??
              '';

      final lieu =
          project['lieu']?.toString().trim().toLowerCase() ??
              '';

      return nom.contains(search) ||
          lieu.contains(search);
    }).toList();
  }

  Future<void> _create() async {
    if (_isCreating || !mounted) {
      return;
    }

    _isCreating = true;

    try {
      final now = DateTime.now();

      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(
          now.year - 1,
          now.month,
          now.day,
        ),
        lastDate: DateTime(
          now.year + 2,
          now.month,
          now.day,
        ),
        helpText: 'Période du tournage',
        cancelText: 'Annuler',
        confirmText: 'Valider',
      );

      if (range == null || !mounted) {
        return;
      }

      final nom = TextEditingController();
      final lieu = TextEditingController();

      final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) {
          return AlertDialog(
            title: const Text('Nouveau projet'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nom,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Nom du projet',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: lieu,
                    decoration: const InputDecoration(
                      labelText: 'Lieu',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(false);
                },
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Créer'),
              ),
            ],
          );
        },
      );

      final projectName = nom.text.trim();
      final projectLieu = lieu.text.trim();

      /*
       * On attend un petit moment avant de disposer les controllers,
       * afin de laisser la fermeture du dialog se terminer proprement.
       */
      await Future<void>.delayed(
        const Duration(milliseconds: 50),
      );

      nom.dispose();
      lieu.dispose();

      if (ok != true ||
          projectName.isEmpty ||
          !mounted) {
        return;
      }

      final debut = DateTime(
        range.start.year,
        range.start.month,
        range.start.day,
      );

      final fin = DateTime(
        range.end.year,
        range.end.month,
        range.end.day,
      );

      if (fin.isBefore(debut)) {
        toast(
          context,
          'La date de fin ne peut pas être avant la date de début.',
        );
        return;
      }

      final result = await guard(
        context,
        () => Api.post(
          '/projets/',
          {
            'nom': projectName,
            'lieu': projectLieu,
            'date_debut': _dateOnly(debut),
            'date_fin': _dateOnly(fin),
          },
        ),
      );

      if (result == null || !mounted) {
        return;
      }

      if (result is! Map) {
        toast(
          context,
          'Réponse invalide du serveur.',
        );
        return;
      }

      final id = result['id'];

      if (id == null) {
        toast(
          context,
          'Projet créé mais identifiant introuvable.',
        );

        await _reloadAfterNavigation();
        return;
      }

      /*
       * On laisse d'abord la route actuelle terminer son frame
       * avant d'ouvrir ProjectDetailScreen.
       */
      await Future<void>.delayed(
        const Duration(milliseconds: 50),
      );

      if (!mounted) {
        return;
      }

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProjectDetailScreen(
            id: int.tryParse(
                  id.toString(),
                ) ??
                0,
          ),
        ),
      );

      if (!mounted) {
        return;
      }

      /*
       * Très important :
       * on ne recharge pas immédiatement pendant la transition
       * de retour de ProjectDetailScreen.
       */
      await _reloadAfterNavigation();
    } finally {
      _isCreating = false;
    }
  }

  Widget _projectCard(
    BuildContext context,
    Map<String, dynamic> project,
  ) {
    final nom =
        project['nom']?.toString().trim().isNotEmpty == true
            ? project['nom'].toString()
            : 'Projet';

    final lieu =
        project['lieu']?.toString().trim() ?? '';

    final statut = _projectStatus(
      project['statut'],
    );

    final reservations =
        project['reservations'] is List
            ? project['reservations'] as List
            : const [];

    final statusColor = _projectStatusColor(
      context,
      statut,
    );

    return Card(
      margin: const EdgeInsets.only(
        bottom: 12,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          final id = int.tryParse(
            project['id']?.toString() ?? '',
          );

          if (id == null || !mounted) {
            return;
          }

          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ProjectDetailScreen(
                id: id,
              ),
            ),
          );

          if (!mounted) {
            return;
          }

          await _reloadAfterNavigation();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(
                        alpha: .12,
                      ),
                      borderRadius:
                          BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _projectStatusIcon(
                        statut,
                      ),
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment:
                          CrossAxisAlignment.start,
                      children: [
                        Text(
                          nom,
                          maxLines: 2,
                          overflow:
                              TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(
                                fontWeight:
                                    FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 5),
                        _ProjectStatusChip(
                          label:
                              _projectStatusLabel(
                            statut,
                          ),
                          color: statusColor,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.chevron_right_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.calendar_month_outlined,
                    size: 18,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _displayPeriod(
                        project['date_debut'],
                        project['date_fin'],
                      ),
                    ),
                  ),
                ],
              ),
              if (lieu.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 18,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        lieu,
                        maxLines: 1,
                        overflow:
                            TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 18,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${reservations.length} matériel'
                    '${reservations.length > 1 ? 's' : ''}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(
    BuildContext context,
    String message,
  ) {
    return ListView(
      key: const PageStorageKey<String>(
        'projects-empty-state',
      ),
      physics:
          const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(
        horizontal: 24,
        vertical: 100,
      ),
      children: [
        Icon(
          Icons.folder_open_outlined,
          size: 64,
          color: Theme.of(context)
              .colorScheme
              .onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Center(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
      ],
    );
  }

  Widget _buildTabList(
    BuildContext context,
    List<Map<String, dynamic>> projects,
    String storageKey,
  ) {
    if (projects.isEmpty) {
      return _emptyState(
        context,
        'Aucun projet dans cette catégorie.',
      );
    }

    return ListView.builder(
      key: PageStorageKey<String>(
        storageKey,
      ),
      physics:
          const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        12,
        12,
        12,
        110,
      ),
      itemCount: projects.length,
      itemBuilder: (context, index) {
        return _projectCard(
          context,
          projects[index],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Projets'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(
              icon: Icon(
                Icons.schedule_outlined,
              ),
              text: 'Préparation',
            ),
            Tab(
              icon: Icon(
                Icons.play_circle_outline,
              ),
              text: 'En cours',
            ),
            Tab(
              icon: Icon(
                Icons.history_rounded,
              ),
              text: 'Historique',
            ),
          ],
        ),
      ),
      floatingActionButton:
          FloatingActionButton.extended(
        onPressed:
            _isCreating ? null : _create,
        icon: const Icon(
          Icons.add_rounded,
        ),
        label: const Text('Projet'),
      ),
      body: Loader(
        future: _future,
        onRefresh: _reload,
        builder: (data) {
          final projects =
              _projectsFromData(data);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  8,
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) {
                    if (!mounted) {
                      return;
                    }

                    setState(() {});
                  },
                  decoration: InputDecoration(
                    hintText:
                        'Rechercher un projet ou un lieu...',
                    prefixIcon: const Icon(
                      Icons.search,
                    ),
                    suffixIcon:
                        _searchController
                                .text
                                .isNotEmpty
                            ? IconButton(
                                tooltip: 'Effacer',
                                onPressed: () {
                                  _searchController
                                      .clear();

                                  if (!mounted) {
                                    return;
                                  }

                                  setState(() {});
                                },
                                icon: const Icon(
                                  Icons.clear,
                                ),
                              )
                            : null,
                    border:
                        const OutlineInputBorder(),
                  ),
                ),
              ),
              Expanded(
                child: TabBarView(
                  key: const PageStorageKey<String>(
                    'projects-tab-view',
                  ),
                  controller: _tabController,
                  children: [
                    _buildTabList(
                      context,
                      _filterProjects(
                        projects,
                        0,
                      ),
                      'projects-preparation',
                    ),
                    _buildTabList(
                      context,
                      _filterProjects(
                        projects,
                        1,
                      ),
                      'projects-en-cours',
                    ),
                    _buildTabList(
                      context,
                      _filterProjects(
                        projects,
                        2,
                      ),
                      'projects-historique',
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

class _ProjectStatusChip extends StatelessWidget {
  final String label;
  final Color color;

  const _ProjectStatusChip({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(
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
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}