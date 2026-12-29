import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'sample_data.dart';
import 'worker_actions.dart';
import 'worker_card.dart';
import 'worker_comparison_screen.dart';

class SavedWorkersScreen extends StatefulWidget {
  const SavedWorkersScreen({super.key});

  @override
  State<SavedWorkersScreen> createState() => _SavedWorkersScreenState();
}

class _SavedWorkersScreenState extends State<SavedWorkersScreen> {
  bool _loading = true;
  bool _compareMode = false;
  final Set<String> _selectedKeys = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    await syncWorkerPreferences();
    if (mounted) setState(() => _loading = false);
  }

  void _toggleCompareSelection(Map<String, String> worker) {
    final key = workerKeyOf(worker);
    setState(() {
      if (_selectedKeys.contains(key)) {
        _selectedKeys.remove(key);
      } else if (_selectedKeys.length < 3) {
        _selectedKeys.add(key);
      } else {
        showAppToast(context, 'You can compare up to 3 workers at a time.');
      }
    });
  }

  void _openComparison(List<Map<String, String>> saved) {
    final selected = saved.where((w) => _selectedKeys.contains(workerKeyOf(w))).toList();
    if (selected.length < 2) {
      showAppToast(context, 'Select at least 2 workers to compare.');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => WorkerComparisonScreen(workers: selected)),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      backgroundColor: kSurface,
      appBar: kaamAppBar('Saved Workers', actions: [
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
                  onPressed: () => _openComparison(appState.savedWorkersCache),
                ),
              ),
            )
          : null,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ResponsiveWrapper(
              child: AnimatedBuilder(
                animation: appState,
                builder: (context, _) {
                  final saved = appState.savedWorkersCache;
                  if (_loading && saved.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (saved.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 50),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.bookmark_border, size: 48, color: kGrey),
                            const SizedBox(height: 10),
                            Text('No saved workers yet', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kDark)),
                            const SizedBox(height: 4),
                            Text('Tap the bookmark icon on any worker profile to save them here.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: kGrey)),
                          ],
                        ),
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      Text(
                        _compareMode
                            ? 'Select 2–3 saved workers to compare (${_selectedKeys.length}/3)'
                            : '${saved.length} saved worker${saved.length == 1 ? '' : 's'}',
                        style: TextStyle(fontSize: 12, color: kGrey),
                      ),
                      const SizedBox(height: 12),
                      ...saved.map(
                        (w) => WorkerCard(
                          worker: w,
                          compareMode: _compareMode,
                          selectedForCompare: _selectedKeys.contains(workerKeyOf(w)),
                          onToggleCompare: () => _toggleCompareSelection(w),
                        ),
                      ),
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
