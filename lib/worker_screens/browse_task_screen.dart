import 'package:flutter/material.dart';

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

  List<Map<String, String>> get visibleTasks {
    final query = searchController.text.trim().toLowerCase();

    return sampleOpenTasks.where((task) {
      if (category != null && task['category'] != category) return false;
      if (mode != null && task['mode'] != mode) return false;
      if (query.isEmpty) return true;

      final searchable = [
        task['title'] ?? '',
        task['category'] ?? '',
        task['description'] ?? '',
        task['client'] ?? '',
      ].join(' ').toLowerCase();

      return searchable.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final tasks = visibleTasks;

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Browse Tasks'),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SearchBox(
                  hint: 'Search tasks by skill or keyword',
                  controller: searchController,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: taskCategories.map((c) {
                    return SelectChip(
                      label: c,
                      selected: category == c,
                      onTap: () => setState(() {
                        category = category == c ? null : c;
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
                const SizedBox(height: 20),
                SectionHeader(
                  title: tasks.length == 1
                      ? '${tasks.length} task found'
                      : '${tasks.length} tasks found',
                ),
                const SizedBox(height: 12),
                if (tasks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(
                      child: Text(
                        'No tasks match your search',
                        style: TextStyle(fontSize: 13, color: kGrey),
                      ),
                    ),
                  )
                else
                  ...tasks.map((t) => WorkerTaskCard(task: t)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
