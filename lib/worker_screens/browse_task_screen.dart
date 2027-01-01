import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../auth/session.dart';
import '../client_screens/location_helper.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'worker_sample_data.dart';
import 'worker_task_card.dart';

/// Shared helper so WorkerHomeScreen category chips and BrowseTasksScreen
/// filter groups both match tasks consistently.
bool taskMatchesCategoryFilter(Map<String, String> task, String? filter) {
  final f = (filter ?? '').trim();
  if (f.isEmpty || f.toLowerCase() == 'all') return true;
  final rawCategory = (task['category'] ?? '').trim().toLowerCase();
  final hay = '${task['category'] ?? ''} ${task['title'] ?? ''} ${task['description'] ?? ''}'.toLowerCase();
  final target = f.toLowerCase();

  if (rawCategory == target || rawCategory.contains(target)) return true;

  switch (target) {
    case 'marketing':
      return hay.contains('market') || hay.contains('seo') || hay.contains('social media');
    case 'home services':
      return hay.contains('clean') ||
          hay.contains('repair') ||
          hay.contains('home') ||
          hay.contains('install') ||
          hay.contains('plumb') ||
          hay.contains('electric');
    case 'design & creative':
      return hay.contains('design') ||
          hay.contains('logo') ||
          hay.contains('ui') ||
          hay.contains('ux') ||
          hay.contains('video') ||
          hay.contains('poster') ||
          hay.contains('graphic') ||
          hay.contains('writing') ||
          hay.contains('content');
    case 'technology':
      return hay.contains('web') ||
          hay.contains('app') ||
          hay.contains('software') ||
          hay.contains('it support') ||
          hay.contains('laptop') ||
          hay.contains('tech') ||
          hay.contains('data');
    default:
      return hay.contains(target);
  }
}

class BrowseTasksScreen extends StatefulWidget {
  final String? query;
  final String? category;
  final String? mode;

  const BrowseTasksScreen({
    super.key,
    this.query,
    this.category,
    this.mode,
  });

  @override
  State<BrowseTasksScreen> createState() => _BrowseTasksScreenState();
}

class _BrowseTasksScreenState extends State<BrowseTasksScreen> {
  late final TextEditingController searchController =
      TextEditingController(text: widget.query ?? '');

  late String? category = widget.category;
  late String? mode = widget.mode;
  bool skillMatchOnly = false;
  int? _minBudget;
  int? _maxBudget;
  String? _locationFilter;
  double? _maxDistanceKm;
  String _sortBy = 'relevant'; // relevant | newest | budget_high | budget_low | nearest
  LatLng? _originCoords;
  bool _locating = false;

  bool _loading = true;
  String? _error;
  List<Map<String, String>> _tasks = const [];
  bool _canSubmitOffers = true;
  String _approvalMessage = '';

  static const filterCategories = [
    'All',
    'Design',
    'IT Support',
    'Writing',
    'Tutoring',
    'Technology',
    'Design & Creative',
    'Home Services',
    'Marketing',
  ];

  static const filterModes = ['All', 'Nearby', 'Remote'];

  static const _sortOptions = [
    ('relevant', 'Most Relevant'),
    ('newest', 'Newest'),
    ('nearest', 'Nearest'),
    ('budget_high', 'Highest Budget'),
    ('budget_low', 'Lowest Budget'),
  ];

  static const _distanceOptions = <double?>[null, 5, 10, 25, 50];

  @override
  void initState() {
    super.initState();
    if (UserSession.lat != null && UserSession.lng != null) {
      _originCoords = LatLng(UserSession.lat!, UserSession.lng!);
    } else {
      _originCoords = coordsForCity(UserSession.city);
    }
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await DatabaseService.instance.syncCurrentUser();
      if (!mounted) return;
      if (!UserSession.canAccessWorkerPortal) {
        final status = UserSession.workerApprovalStatus.trim().toLowerCase();
        final msg = UserSession.isAccountSuspended
            ? 'Your account is suspended. Worker task browsing is unavailable.'
            : !UserSession.isWorkerProfileComplete
                ? 'Complete your worker profile and get admin approval before browsing tasks.'
                : status == 'pending'
                    ? 'Your worker verification is pending admin approval. Task browsing is locked until approval.'
                    : status == 'rejected'
                        ? 'Your worker verification was rejected. Task browsing is locked until admin approval.'
                        : 'Worker admin approval is required before browsing tasks.';
        setState(() {
          _tasks = const [];
          _canSubmitOffers = false;
          _approvalMessage = msg;
          _loading = false;
        });
        return;
      }
      final tasks = await DatabaseService.instance.getOpenTasksForWorker();
      openTasks
        ..clear()
        ..addAll(tasks.map((e) => Map<String, String>.from(e)));
      if (!mounted) return;
      setState(() {
        _tasks = tasks;
        _canSubmitOffers = true;
        _approvalMessage = '';
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      final approvalSessionIssue = msg.contains('sign out and sign in again') ||
          msg.contains('worker approval may not be active') ||
          msg.toLowerCase().contains('permission-denied');
      setState(() {
        _error = approvalSessionIssue
            ? 'Your worker approval may not be active in this session yet. Please sign out and sign in again, or contact Admin if the issue continues.'
            : 'Could not load open tasks. Please try again.';
        _loading = false;
      });
    }
  }

  Future<void> _useCurrentLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final pos = await tryGetCurrentLatLng();
      if (!mounted) return;
      if (pos == null) {
        showAppToast(context, 'Location unavailable. Using city fallback.');
        return;
      }
      setState(() {
        _originCoords = pos;
        _sortBy = 'nearest';
      });
      showAppToast(context, 'Showing tasks sorted near your location.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BrowseTasksScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      searchController.text = widget.query ?? '';
      setState(() {});
    }
    if (oldWidget.category != widget.category ||
        oldWidget.mode != widget.mode) {
      setState(() {
        category = widget.category;
        mode = widget.mode;
      });
    }
  }

  int _parseBudget(Map<String, String> task) {
    final raw = (task['price'] ?? '').trim().isNotEmpty
        ? task['price']!
        : (task['budget'] ?? '');
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  double? _taskDistanceKm(Map<String, String> task) {
    final rawKm = double.tryParse((task['km'] ?? '').trim());
    final origin = _originCoords ?? coordsForCity(UserSession.city);
    final lat = double.tryParse((task['lat'] ?? '').trim());
    final lng = double.tryParse((task['lng'] ?? '').trim());
    LatLng? target;
    if (lat != null && lng != null && lat.abs() <= 90 && lng.abs() <= 180) {
      target = LatLng(lat, lng);
    } else {
      target = coordsForCity(task['where'] ?? task['location']);
    }
    if (origin != null && target != null) {
      return distanceKmBetween(origin, target);
    }
    return rawKm;
  }

  bool _matchesSkill(Map<String, String> task) {
    final skills = UserSession.skills.map((s) => s.trim().toLowerCase()).where((s) => s.isNotEmpty).toList();
    if (skills.isEmpty) return true;
    final hay = '${task['title'] ?? ''} ${task['category'] ?? ''} ${task['description'] ?? ''}'.toLowerCase();
    return skills.any((s) {
      final firstToken = s.split(RegExp(r'\s+')).first;
      return hay.contains(s) || (firstToken.length >= 2 && hay.contains(firstToken));
    });
  }

  int _relevanceScore(Map<String, String> task, String query) {
    int score = 0;
    final q = query.trim().toLowerCase();
    final title = (task['title'] ?? '').toLowerCase();
    final cat = (task['category'] ?? '').toLowerCase();
    final desc = (task['description'] ?? '').toLowerCase();
    final loc = '${task['where'] ?? ''} ${task['location'] ?? ''}'.toLowerCase();

    if (q.isNotEmpty) {
      for (final token in q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty)) {
        if (title.contains(token)) score += 10;
        if (cat.contains(token)) score += 6;
        if (desc.contains(token)) score += 3;
        if (loc.contains(token)) score += 2;
      }
    }
    if (_matchesSkill(task)) score += 8;
    final wCats = UserSession.serviceCategories.map((c) => c.toLowerCase());
    if (wCats.any((c) => cat.contains(c) || c.contains(cat))) score += 5;
    final d = _taskDistanceKm(task);
    if (d != null) {
      if (d <= 5) {
        score += 6;
      } else if (d <= 15) {
        score += 4;
      } else if (d <= 50) {
        score += 2;
      }
    }
    return score;
  }

  bool get _hasActiveFilters =>
      (category != null && category != 'All') ||
      (mode != null && mode != 'All') ||
      skillMatchOnly ||
      _minBudget != null ||
      _maxBudget != null ||
      (_locationFilter != null && _locationFilter!.trim().isNotEmpty) ||
      _maxDistanceKm != null ||
      searchController.text.trim().isNotEmpty;

  void _clearFilters() {
    searchController.clear();
    setState(() {
      category = null;
      mode = null;
      skillMatchOnly = false;
      _minBudget = null;
      _maxBudget = null;
      _locationFilter = null;
      _maxDistanceKm = null;
      _sortBy = 'relevant';
    });
  }

  Future<void> _openFilterSheet() async {
    int? tempMin = _minBudget;
    int? tempMax = _maxBudget;
    String tempLoc = _locationFilter ?? '';
    double? tempDist = _maxDistanceKm;
    String tempSort = _sortBy;
    final minCtrl = TextEditingController(text: tempMin?.toString() ?? '');
    final maxCtrl = TextEditingController(text: tempMax?.toString() ?? '');
    final locCtrl = TextEditingController(text: tempLoc);

    final apply = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: kSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            18,
            18,
            18 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('Filters & Sort', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kDark)),
                    const Spacer(),
                    TextButton(
                      onPressed: () {
                        minCtrl.clear();
                        maxCtrl.clear();
                        locCtrl.clear();
                        setSheetState(() {
                          tempMin = null;
                          tempMax = null;
                          tempLoc = '';
                          tempDist = null;
                          tempSort = 'relevant';
                        });
                      },
                      child: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Sort by', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _sortOptions.map((opt) {
                    return SelectChip(
                      label: opt.$2,
                      selected: tempSort == opt.$1,
                      onTap: () => setSheetState(() => tempSort = opt.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text('Budget range (Rs.)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: minCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Min Rs.',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: maxCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Max Rs.',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text('Location / City', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                const SizedBox(height: 8),
                TextField(
                  controller: locCtrl,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Lahore, Karachi, Remote',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kQuickCities.take(5).map((c) {
                    return SelectChip(
                      label: c,
                      selected: locCtrl.text.trim().toLowerCase() == c.toLowerCase(),
                      onTap: () => setSheetState(() {
                        locCtrl.text = c;
                        tempLoc = c;
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text('Max Distance', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _distanceOptions.map((d) {
                    return SelectChip(
                      label: d == null ? 'Any distance' : 'Within ${d.round()} km',
                      selected: tempDist == d,
                      onTap: () => setSheetState(() => tempDist = d),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                PrimaryButton(
                  text: 'Apply Filters',
                  onPressed: () => Navigator.pop(ctx, true),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final parsedMin = int.tryParse(minCtrl.text.replaceAll(',', '').trim());
    final parsedMax = int.tryParse(maxCtrl.text.replaceAll(',', '').trim());
    final locValue = locCtrl.text.trim();
    minCtrl.dispose();
    maxCtrl.dispose();
    locCtrl.dispose();

    if (apply != true || !mounted) return;
    setState(() {
      _minBudget = parsedMin;
      _maxBudget = parsedMax;
      _locationFilter = locValue.isEmpty ? null : locValue;
      _maxDistanceKm = tempDist;
      _sortBy = tempSort;
    });
  }

  List<Map<String, String>> get visibleTasks {
    final query = searchController.text.trim().toLowerCase();
    final locNeedle = (_locationFilter ?? '').trim().toLowerCase();

    final filtered = _tasks.where((task) {
      if (!taskMatchesCategoryFilter(task, category)) return false;
      if (mode != null && mode != 'All') {
        final taskMode = (task['mode'] ?? task['workType'] ?? '').trim().toLowerCase();
        if (taskMode != mode!.trim().toLowerCase()) return false;
      }
      if (skillMatchOnly && !_matchesSkill(task)) return false;

      final budget = _parseBudget(task);
      if (_minBudget != null && budget < _minBudget!) return false;
      if (_maxBudget != null && budget > _maxBudget!) return false;

      if (locNeedle.isNotEmpty) {
        final locHay = '${task['where'] ?? ''} ${task['location'] ?? ''} ${task['mode'] ?? ''}'.toLowerCase();
        if (!locHay.contains(locNeedle)) return false;
      }

      if (_maxDistanceKm != null) {
        final d = _taskDistanceKm(task);
        if (d == null || d > _maxDistanceKm!) return false;
      }

      if (query.isEmpty) return true;

      final searchable = [
        task['title'] ?? '',
        task['category'] ?? '',
        task['description'] ?? '',
        task['client'] ?? '',
        task['where'] ?? '',
        task['location'] ?? '',
      ].join(' ').toLowerCase();

      return query.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).every(searchable.contains);
    }).toList();

    filtered.sort((a, b) {
      switch (_sortBy) {
        case 'budget_high':
          return _parseBudget(b).compareTo(_parseBudget(a));
        case 'budget_low':
          return _parseBudget(a).compareTo(_parseBudget(b));
        case 'nearest':
          final da = _taskDistanceKm(a) ?? double.infinity;
          final db = _taskDistanceKm(b) ?? double.infinity;
          return da.compareTo(db);
        case 'newest':
          final ca = int.tryParse(a['createdAt'] ?? '') ?? 0;
          final cb = int.tryParse(b['createdAt'] ?? '') ?? 0;
          return cb.compareTo(ca);
        default:
          return _relevanceScore(b, query).compareTo(_relevanceScore(a, query));
      }
    });

    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Browse Tasks', actions: [
        IconButton(
          tooltip: 'Near my location',
          onPressed: _locating ? null : _useCurrentLocation,
          icon: Icon(Icons.my_location, color: _locating ? kGrey : kGreen),
        ),
        IconButton(
          tooltip: 'Filters & sort',
          onPressed: _openFilterSheet,
          icon: const Icon(Icons.tune, color: kGreen),
        ),
      ]),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: AnimatedBuilder(
                animation: appState,
                builder: (context, _) {
                  final tasks = visibleTasks;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SearchBox(
                        hint: 'Smart search by skill, title, or city',
                        controller: searchController,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: filterCategories.map((c) {
                          final selected = (category ?? 'All') == c;
                          return SelectChip(
                            label: c,
                            selected: selected,
                            onTap: () => setState(() {
                              category = c == 'All' ? null : c;
                            }),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: filterModes.map((m) {
                          final selected = (mode ?? 'All').toLowerCase() == m.toLowerCase();
                          return SelectChip(
                            label: m,
                            selected: selected,
                            onTap: () => setState(() {
                              mode = m == 'All' ? null : m;
                            }),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.auto_awesome, size: 16, color: kGreen),
                          const SizedBox(width: 6),
                          Text('Skill match', style: TextStyle(fontSize: 13, color: kGrey)),
                          const Spacer(),
                          Switch(
                            value: skillMatchOnly,
                            activeThumbColor: kGreen,
                            onChanged: (v) => setState(() => skillMatchOnly = v),
                          ),
                        ],
                      ),
                      if (!_loading && _error == null && _canSubmitOffers)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 4,
                              children: [
                                Text(
                                  tasks.length == 1 ? '1 task found' : '${tasks.length} tasks found',
                                  style: TextStyle(fontSize: 12, color: kGrey),
                                ),
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    TextButton.icon(
                                      onPressed: _openFilterSheet,
                                      icon: const Icon(Icons.sort, size: 15),
                                      label: Text(
                                        _sortOptions.firstWhere((s) => s.$1 == _sortBy).$2,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    if (_hasActiveFilters)
                                      TextButton(
                                        onPressed: _clearFilters,
                                        child: const Text('Clear filters'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (_minBudget != null || _maxBudget != null || _locationFilter != null || _maxDistanceKm != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              if (_minBudget != null || _maxBudget != null)
                                Chip(
                                  label: Text('Rs. ${_minBudget ?? 0} – ${_maxBudget?.toString() ?? 'Any'}', style: const TextStyle(fontSize: 11)),
                                  onDeleted: () => setState(() {
                                    _minBudget = null;
                                    _maxBudget = null;
                                  }),
                                  visualDensity: VisualDensity.compact,
                                ),
                              if (_locationFilter != null)
                                Chip(
                                  label: Text(_locationFilter!, style: const TextStyle(fontSize: 11)),
                                  onDeleted: () => setState(() => _locationFilter = null),
                                  visualDensity: VisualDensity.compact,
                                ),
                              if (_maxDistanceKm != null)
                                Chip(
                                  label: Text('≤ ${_maxDistanceKm!.round()} km', style: const TextStyle(fontSize: 11)),
                                  onDeleted: () => setState(() => _maxDistanceKm = null),
                                  visualDensity: VisualDensity.compact,
                                ),
                            ],
                          ),
                        ),
                      if (!_canSubmitOffers && _approvalMessage.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: const Color(0xFFFFF8E7), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFFF0D48A))),
                          child: Text(_approvalMessage, style: const TextStyle(fontSize: 12, color: Color(0xFF7A5A00))),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 30),
                          child: Center(
                            child: Column(
                              children: [
                                Text(_error!, style: TextStyle(color: kGrey)),
                                const SizedBox(height: 10),
                                SmallButton(text: 'Retry', filled: true, onPressed: _load),
                              ],
                            ),
                          ),
                        )
                      else if (tasks.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Center(
                            child: Column(
                              children: [
                                Text(
                                  _tasks.isNotEmpty && _hasActiveFilters
                                      ? 'No tasks match your current filters.'
                                      : 'No open tasks available right now.',
                                  style: TextStyle(color: kGrey),
                                  textAlign: TextAlign.center,
                                ),
                                if (_tasks.isNotEmpty && _hasActiveFilters) ...[
                                  const SizedBox(height: 10),
                                  SmallButton(text: 'Clear filters', filled: true, onPressed: _clearFilters),
                                ],
                              ],
                            ),
                          ),
                        )
                      else
                        ...tasks.map((t) => WorkerTaskCard(task: t, distanceKm: _taskDistanceKm(t))),
                      const SizedBox(height: 24),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
