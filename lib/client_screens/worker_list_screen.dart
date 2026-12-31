import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../auth/session.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'location_helper.dart';
import 'sample_data.dart';
import 'worker_actions.dart';
import 'worker_card.dart';
import 'worker_comparison_screen.dart';

class WorkersListScreen extends StatefulWidget {
  final String title;
  final String? category;
  final String? query;

  const WorkersListScreen({
    super.key,
    required this.title,
    this.category,
    this.query,
  });

  @override
  State<WorkersListScreen> createState() => _WorkersListScreenState();
}

class _WorkersListScreenState extends State<WorkersListScreen> {
  late final TextEditingController searchController =
      TextEditingController(text: widget.query ?? '');
  late String query = widget.query ?? '';
  String _sortBy = 'Score';
  String _cityFilter = 'All';
  bool _compareMode = false;
  final Set<String> _selectedKeys = {};
  LatLng? _myCoords;
  bool _locating = false;

  String get _originCity =>
      UserSession.city.trim().isNotEmpty ? UserSession.city.trim() : 'Lahore';

  @override
  void initState() {
    super.initState();
    syncWorkerPreferences();
  }

  Future<void> _detectLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final pos = await tryGetCurrentLatLng();
      if (!mounted) return;
      if (pos == null) {
        showAppToast(context, 'Using city fallback ($_originCity). Enable GPS for exact distance.');
        return;
      }
      setState(() {
        _myCoords = pos;
        _sortBy = 'Nearest';
      });
      showAppToast(context, 'Sorting workers by distance from your location.');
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
  void didUpdateWidget(covariant WorkersListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.query != widget.query) {
      setState(() {
        query = widget.query ?? '';
        searchController.text = query;
      });
    }
  }

  int _numeric(Map<String, String> w, String key) {
    return int.tryParse((w[key] ?? '').replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
  }

  double _double(Map<String, String> w, String key) {
    return double.tryParse((w[key] ?? '').trim()) ?? 0.0;
  }

  List<String> get _cities {
    final set = workerList
        .where((w) => !isWorkerBlockedLocal(w))
        .map((w) => (w['city'] ?? '').trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['All', ...set];
  }

  List<Map<String, String>> get workers {
    final q = query.trim().toLowerCase();
    final filtered = workerList.where((w) {
      if (isWorkerBlockedLocal(w)) return false;
      final matchCategory =
          widget.category == null || w['category'] == widget.category;
      final matchCity = _cityFilter == 'All' || (w['city'] ?? '').trim() == _cityFilter;
      final matchQuery = q.isEmpty ||
          (w['name'] ?? '').toLowerCase().contains(q) ||
          (w['role'] ?? '').toLowerCase().contains(q) ||
          (w['category'] ?? '').toLowerCase().contains(q) ||
          (w['skills'] ?? '').toLowerCase().contains(q) ||
          (w['city'] ?? '').toLowerCase().contains(q);
      return matchCategory && matchCity && matchQuery;
    }).toList();

    switch (_sortBy) {
      case 'Nearest':
        filtered.sort((a, b) {
          final ad = workerDistanceKm(worker: a, originCoords: _myCoords, originCity: _originCity) ?? 999999;
          final bd = workerDistanceKm(worker: b, originCoords: _myCoords, originCity: _originCity) ?? 999999;
          return ad.compareTo(bd);
        });
        break;
      case 'Rating':
        filtered.sort((a, b) => _double(b, 'rating').compareTo(_double(a, 'rating')));
        break;
      case 'Lowest Rate':
        filtered.sort((a, b) {
          final ar = _numeric(a, 'rate');
          final br = _numeric(b, 'rate');
          if (ar == 0 && br == 0) return 0;
          if (ar == 0) return 1;
          if (br == 0) return -1;
          return ar.compareTo(br);
        });
        break;
      case 'Tasks Done':
        filtered.sort((a, b) => _numeric(b, 'tasks').compareTo(_numeric(a, 'tasks')));
        break;
      default:
        filtered.sort((a, b) => _numeric(b, 'score').compareTo(_numeric(a, 'score')));
    }
    return filtered;
  }

  void _toggleCompare(Map<String, String> w) {
    final key = workerKeyOf(w);
    setState(() {
      if (_selectedKeys.contains(key)) {
        _selectedKeys.remove(key);
      } else if (_selectedKeys.length < 3) {
        _selectedKeys.add(key);
      } else {
        showAppToast(context, 'Select up to 3 workers to compare.');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar(widget.title, actions: [
        IconButton(
          tooltip: 'Use my location for distance',
          icon: _locating
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: kGreen),
                )
              : Icon(Icons.my_location, color: _myCoords != null ? kGreen : kDark),
          onPressed: _locating ? null : _detectLocation,
        ),
        IconButton(
          tooltip: _compareMode ? 'Cancel compare' : 'Compare workers',
          icon: Icon(_compareMode ? Icons.close : Icons.compare_arrows),
          onPressed: () => setState(() {
            _compareMode = !_compareMode;
            _selectedKeys.clear();
          }),
        ),
      ]),
      bottomNavigationBar: _compareMode && _selectedKeys.length >= 2
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: PrimaryButton(
                  text: 'Compare Selected (${_selectedKeys.length})',
                  onPressed: () {
                    final selected = workers
                        .where((w) => _selectedKeys.contains(workerKeyOf(w)))
                        .toList();
                    if (selected.length < 2) {
                      showAppToast(context, 'Select at least 2 workers to compare.');
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => WorkerComparisonScreen(workers: selected),
                      ),
                    );
                  },
                ),
              ),
            )
          : null,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: appState,
          builder: (context, _) {
            final list = workers;
            final cities = _cities;
            return SingleChildScrollView(
              child: ResponsiveWrapper(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SearchBox(
                      hint: 'Search by name, skill, or city',
                      controller: searchController,
                      onChanged: (value) => setState(() => query = value),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: ['Score', 'Nearest', 'Rating', 'Lowest Rate', 'Tasks Done']
                            .map((s) => Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: SelectChip(
                                    label: 'Sort: $s',
                                    selected: _sortBy == s,
                                    onTap: () => setState(() => _sortBy = s),
                                  ),
                                ))
                            .toList(),
                      ),
                    ),
                    if (cities.length > 2) ...[
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: cities
                              .map((c) => Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: SelectChip(
                                      label: c,
                                      selected: _cityFilter == c,
                                      onTap: () => setState(() => _cityFilter = c),
                                    ),
                                  ))
                              .toList(),
                        ),
                      ),
                    ],
                    if (_compareMode) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Select 2–3 workers to compare (${_selectedKeys.length}/3)',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kGreen),
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (list.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Center(
                          child: Text(
                            'No workers found',
                            style: TextStyle(fontSize: 13, color: kGrey),
                          ),
                        ),
                      )
                    else
                      ...list.map(
                        (w) => WorkerCard(
                          worker: w,
                          compareMode: _compareMode,
                          selectedForCompare: _selectedKeys.contains(workerKeyOf(w)),
                          onToggleCompare: () => _toggleCompare(w),
                          distanceKm: workerDistanceKm(
                            worker: w,
                            originCoords: _myCoords,
                            originCity: _originCity,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
