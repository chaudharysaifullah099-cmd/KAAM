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
  bool _loading = true;
  String? _error;
  List<Map<String, String>> _tasks = const [];

  @override
  void initState() {
    super.initState();
    _load();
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

  List<Map<String, String>> get visibleTasks {
    if (filter == 'All') return _tasks;
    return _tasks.where((t) => t['status'] == filter).toList();
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('My Tasks'),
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
                      const SizedBox(height: 14),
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
                            child: Text('No tasks found for this filter.', style: TextStyle(color: kGrey)),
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
