import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'worker_sample_data.dart';
import 'worker_task_card.dart';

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

  static const filterCategories = [
    'All',
    'Technology',
    'Design & Creative',
    'Home Services',
    'Marketing',
  ];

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

  String _groupForTask(Map<String, String> task) {
    final raw = '${task['category'] ?? ''} ${task['title'] ?? ''}'.toLowerCase();
    if (raw.contains('market')) return 'Marketing';
    if (raw.contains('clean') || raw.contains('repair') || raw.contains('home') || raw.contains('install') || raw.contains('plumb') || raw.contains('electric')) {
      return 'Home Services';
    }
    if (raw.contains('design') || raw.contains('logo') || raw.contains('ui') || raw.contains('ux') || raw.contains('video') || raw.contains('poster') || raw.contains('graphic') || raw.contains('writing') || raw.contains('content')) {
      return 'Design & Creative';
    }
    if (raw.contains('web') || raw.contains('app') || raw.contains('software') || raw.contains('it') || raw.contains('laptop') || raw.contains('tech') || raw.contains('data')) {
      return 'Technology';
    }
    return 'Design & Creative';
  }

  bool _matchesSkill(Map<String, String> task) {
    final skills = workerSkills.map((s) => s.toLowerCase()).toList();
    if (skills.isEmpty) return true;
    final hay = '${task['title'] ?? ''} ${task['category'] ?? ''} ${task['description'] ?? ''}'.toLowerCase();
    return skills.any((s) => hay.contains(s.toLowerCase().split(' ').first));
  }

  List<Map<String, String>> get visibleTasks {
    final query = searchController.text.trim().toLowerCase();

    return openTasks.where((task) {
      if (category != null && category != 'All' && _groupForTask(task) != category) return false;
      if (mode != null && task['mode'] != mode) return false;
      if (skillMatchOnly && !_matchesSkill(task)) return false;
      if (query.isEmpty) return true;

      final searchable = [
        task['title'] ?? '',
        task['category'] ?? '',
        task['description'] ?? '',
        task['client'] ?? '',
        task['where'] ?? '',
      ].join(' ').toLowerCase();

      return searchable.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Browse Tasks'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: AnimatedBuilder(
              animation: appState,
              builder: (context, _) {
                final tasks = visibleTasks;
                return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SearchBox(
                  hint: 'Search jobs by title or description',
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
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ['Nearby', 'Remote'].map((m) {
                    return SelectChip(
                      label: m,
                      selected: mode == m,
                      onTap: () => setState(() {
                        mode = mode == m ? null : m;
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SelectChip(
                        label: 'Match my skills',
                        selected: skillMatchOnly,
                        onTap: () => setState(() => skillMatchOnly = !skillMatchOnly),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => setState(() {
                        category = null;
                        mode = null;
                        skillMatchOnly = false;
                        searchController.clear();
                      }),
                      child: const Text('Show all jobs', style: TextStyle(color: kGreen, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SectionHeader(
                  title: tasks.length == 1
                      ? '${tasks.length} job found'
                      : '${tasks.length} jobs found',
                ),
                const SizedBox(height: 12),
                if (tasks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text(
                        'No jobs match your search',
                        style: TextStyle(fontSize: 13, color: kGrey),
                      ),
                    ),
                  )
                else
                  ...tasks.map((t) => WorkerTaskCard(task: t)),
              ],
            );
              },
            ),
          ),
        ),
      ),
    );
  }
}
