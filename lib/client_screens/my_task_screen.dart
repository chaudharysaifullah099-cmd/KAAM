import 'package:flutter/material.dart';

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
  final filters = ['All', 'Open', 'In Progress', 'Completed'];
  late String filter = widget.initialFilter;

  List<Map<String, String>> get visibleTasks {
    if (filter == 'All') return myTasks;
    return myTasks.where((t) => t['status'] == filter).toList();
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('My Tasks'),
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
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: filters.map((f) {
                        return SelectChip(
                          label: f,
                          selected: filter == f,
                          onTap: () => setState(() => filter = f),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    if (tasks.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: Center(
                          child: Text(
                            'No tasks here yet',
                            style: TextStyle(fontSize: 13, color: kGrey),
                          ),
                        ),
                      )
                    else
                      ...tasks.map((t) => TaskCard(task: t)),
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