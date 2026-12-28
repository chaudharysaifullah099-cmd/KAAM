import 'package:flutter/material.dart';

import '../auth/session.dart';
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

  // Exact or substring match for specific chips (Design, IT Support, Writing, Tutoring, etc.).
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
      // Keep legacy list in sync for any remaining local readers.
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

  bool _matchesSkill(Map<String, String> task) {
    final skills = UserSession.skills.map((s) => s.trim().toLowerCase()).where((s) => s.isNotEmpty).toList();
    if (skills.isEmpty) return true;
    final hay = '${task['title'] ?? ''} ${task['category'] ?? ''} ${task['description'] ?? ''}'.toLowerCase();
    return skills.any((s) {
      final firstToken = s.split(RegExp(r'\s+')).first;
      return hay.contains(s) || (firstToken.length >= 2 && hay.contains(firstToken));
    });
  }

  bool get _hasActiveFilters =>
      (category != null && category != 'All') ||
      (mode != null && mode != 'All') ||
      skillMatchOnly ||
      searchController.text.trim().isNotEmpty;

  void _clearFilters() {
    searchController.clear();
    setState(() {
      category = null;
      mode = null;
      skillMatchOnly = false;
    });
  }

  List<Map<String, String>> get visibleTasks {
    final query = searchController.text.trim().toLowerCase();

    return _tasks.where((task) {
      if (!taskMatchesCategoryFilter(task, category)) return false;
      if (mode != null && mode != 'All') {
        final taskMode = (task['mode'] ?? task['workType'] ?? '').trim().toLowerCase();
        if (taskMode != mode!.trim().toLowerCase()) return false;
      }
      if (skillMatchOnly && !_matchesSkill(task)) return false;
      if (query.isEmpty) return true;

      final searchable = [
        task['title'] ?? '',
        task['category'] ?? '',
        task['description'] ?? '',
        task['client'] ?? '',
        task['where'] ?? '',
        task['location'] ?? '',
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
                      const Icon(Icons.tune, size: 16, color: kGreen),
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
                      child: Row(
                        children: [
                          Text(
                            tasks.length == 1 ? '1 task found' : '${tasks.length} tasks found',
                            style: TextStyle(fontSize: 12, color: kGrey),
                          ),
                          const Spacer(),
                          if (_hasActiveFilters)
                            TextButton(
                              onPressed: _clearFilters,
                              child: const Text('Clear filters'),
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
                    ...tasks.map((t) => WorkerTaskCard(task: t)),
                  const SizedBox(height: 24),
                ],
              );
            },
          ),
        ),
      ),
    )));
  }
}
