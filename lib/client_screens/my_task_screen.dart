import 'package:flutter/material.dart';

import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';
import 'task_card.dart';

class MyTasksScreen extends StatefulWidget {
  // 'All', 'Open', 'In Progress' or 'Completed'
  final String initialFilter;

  const MyTasksScreen({super.key, this.initialFilter = 'All'});

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen> {
  final filters = ['All', 'Open', 'In Progress', 'CompletionRequested', 'Completed', 'Cancelled'];
  late String filter = widget.initialFilter;
  final _searchCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _minPriceCtrl = TextEditingController();
  final _maxPriceCtrl = TextEditingController();
  String _query = '';
  String _categoryFilter = 'All';
  String _locationFilter = '';
  int? _minPrice;
  int? _maxPrice;
  bool _showFilters = false;

  bool _loading = true;
  String? _error;
  List<Map<String, String>> _tasks = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _locationCtrl.dispose();
    _minPriceCtrl.dispose();
    _maxPriceCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await DatabaseService.instance.getMyTasks();
      // Keep legacy global cache in sync for other screens still reading it.
      myTasks
        ..clear()
        ..addAll(items.map((e) => Map<String, String>.from(e)));
      if (!mounted) return;
      setState(() {
        _tasks = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your tasks. Please try again.';
        _loading = false;
      });
    }
  }

  int? _extractPrice(Map<String, String> task) {
    final raw = (task['budget'] ?? task['price'] ?? task['info'] ?? '').trim();
    if (raw.isEmpty) return null;
    final match = RegExp(r'[\d,]+').firstMatch(raw);
    if (match == null) return null;
    return int.tryParse(match.group(0)!.replaceAll(',', ''));
  }

  List<String> get _availableCategories {
    final cats = _tasks
        .map((t) => (t['category'] ?? '').trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return ['All', ...cats];
  }

  bool get _hasActiveAdvancedFilters =>
      _query.trim().isNotEmpty ||
      _categoryFilter != 'All' ||
      _locationFilter.trim().isNotEmpty ||
      _minPrice != null ||
      _maxPrice != null;

  void _clearAdvancedFilters() {
    setState(() {
      _searchCtrl.clear();
      _locationCtrl.clear();
      _minPriceCtrl.clear();
      _maxPriceCtrl.clear();
      _query = '';
      _categoryFilter = 'All';
      _locationFilter = '';
      _minPrice = null;
      _maxPrice = null;
    });
  }

  List<Map<String, String>> get visibleTasks {
    final q = _query.trim().toLowerCase();
    final loc = _locationFilter.trim().toLowerCase();
    return _tasks.where((t) {
      if (filter != 'All' && t['status'] != filter) return false;
      if (_categoryFilter != 'All' && (t['category'] ?? '').trim() != _categoryFilter) {
        return false;
      }
      if (loc.isNotEmpty) {
        final taskLoc = (t['location'] ?? t['where'] ?? t['workType'] ?? '').toLowerCase();
        if (!taskLoc.contains(loc)) return false;
      }
      if (_minPrice != null || _maxPrice != null) {
        final price = _extractPrice(t);
        if (price == null) return false;
        if (_minPrice != null && price < _minPrice!) return false;
        if (_maxPrice != null && price > _maxPrice!) return false;
      }
      if (q.isNotEmpty) {
        final hay = [
          t['title'] ?? '',
          t['description'] ?? '',
          t['category'] ?? '',
          t['location'] ?? '',
          t['worker'] ?? '',
          t['info'] ?? '',
        ].join(' ').toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  Widget _buildFilterPanel() {
    final cats = _availableCategories;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cats.length > 1) ...[
            Text('Category', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kDark)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: cats
                  .map((c) => SelectChip(
                        label: c,
                        selected: _categoryFilter == c,
                        onTap: () => setState(() => _categoryFilter = c),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 12),
          ],
          AppTextField(
            label: 'Location / Work Type',
            hint: 'e.g. Lahore or Remote',
            controller: _locationCtrl,
            onChanged: (v) => setState(() => _locationFilter = v),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  label: 'Min Budget (Rs)',
                  hint: 'e.g. 500',
                  controller: _minPriceCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (v) => setState(
                    () => _minPrice = int.tryParse(v.replaceAll(',', '').trim()),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppTextField(
                  label: 'Max Budget (Rs)',
                  hint: 'e.g. 10000',
                  controller: _maxPriceCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (v) => setState(
                    () => _maxPrice = int.tryParse(v.replaceAll(',', '').trim()),
                  ),
                ),
              ),
            ],
          ),
          if (_hasActiveAdvancedFilters) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _clearAdvancedFilters,
                icon: const Icon(Icons.clear_all, size: 16),
                label: const Text('Clear filters'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('My Tasks', actions: [
        IconButton(
          tooltip: 'Search filters',
          icon: Icon(
            _showFilters ? Icons.filter_list_off : Icons.filter_list,
            color: _hasActiveAdvancedFilters ? kGreen : kDark,
          ),
          onPressed: () => setState(() => _showFilters = !_showFilters),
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
                      const SizedBox(height: 10),
                      SearchBox(
                        hint: 'Search tasks by keyword, worker, or category',
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                      ),
                      if (_showFilters) _buildFilterPanel(),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: filters
                            .map((f) => SelectChip(
                                label: f,
                                selected: filter == f,
                                onTap: () => setState(() => filter = f)))
                            .toList(),
                      ),
                      if (_hasActiveAdvancedFilters && !_showFilters) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Showing ${tasks.length} matching task${tasks.length == 1 ? '' : 's'}',
                                style: TextStyle(fontSize: 12, color: kGreen, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(
                              onPressed: _clearAdvancedFilters,
                              child: const Text('Clear'),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 14),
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
                          padding: const EdgeInsets.symmetric(vertical: 30),
                          child: Center(
                            child: Column(
                              children: [
                                Text(
                                  _hasActiveAdvancedFilters
                                      ? 'No tasks match your search filters.'
                                      : 'No tasks found for this filter.',
                                  style: TextStyle(color: kGrey),
                                ),
                                if (_hasActiveAdvancedFilters) ...[
                                  const SizedBox(height: 8),
                                  SmallButton(
                                    text: 'Reset Filters',
                                    onPressed: _clearAdvancedFilters,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      else
                        ...tasks.map((t) => TaskCard(task: t, onChanged: _load)),
                      const SizedBox(height: 20),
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
