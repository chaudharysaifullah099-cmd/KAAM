import 'package:flutter/material.dart';

import '../widgets/widgets.dart';
import 'sample_data.dart';
import 'worker_card.dart';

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

  List<Map<String, String>> get workers {
    final q = query.trim().toLowerCase();
    return sampleWorkers.where((w) {
      final matchCategory =
          widget.category == null || w['category'] == widget.category;
      final matchQuery = q.isEmpty ||
          w['name']!.toLowerCase().contains(q) ||
          w['role']!.toLowerCase().contains(q) ||
          w['category']!.toLowerCase().contains(q);
      return matchCategory && matchQuery;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    final list = workers;

    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar(widget.title),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SearchBox(
                  hint: 'Search workers',
                  controller: searchController,
                  onChanged: (value) => setState(() => query = value),
                ),
                const SizedBox(height: 16),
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
                  ...list.map((w) => WorkerCard(worker: w)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}