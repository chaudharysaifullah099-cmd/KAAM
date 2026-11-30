import 'package:flutter/material.dart';

import '../auth/session.dart';
import '../database/database_service.dart';
import '../state/app_state.dart';
import '../widgets/widgets.dart';
import 'client_drawer.dart';
import 'client_profile_screen.dart';
import 'logout.dart';
import 'my_task_screen.dart';
import 'notification_screen.dart';
import 'post_task_screen.dart';
import 'sample_data.dart';
import 'task_card.dart';
import 'worker_card.dart';
import 'worker_list_screen.dart';

class ClientHomeScreen extends StatefulWidget {
  const ClientHomeScreen({super.key});

  @override
  State<ClientHomeScreen> createState() => _ClientHomeScreenState();
}

class _ClientHomeScreenState extends State<ClientHomeScreen> {
  // Sample data. This will come from Firebase later.
  static const userName = 'Abdullah';
  static const userInitials = 'AB';

  static const categories = ['Design', 'IT Support', 'Writing', 'Tutoring'];

  final scaffoldKey = GlobalKey<ScaffoldState>();

  List<Map<String, String>> get tasks => myTasks;

  String get greetingName =>
      UserSession.name.isEmpty ? userName : UserSession.firstName;

  String get avatarInitials =>
      UserSession.name.isEmpty ? userInitials : UserSession.initials;

  int countOf(String status) =>
      tasks.where((t) => t['status'] == status).length;

  void open(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> openPostTask() async {
    final result = await Navigator.push<Map<String, String>>(
      context,
      MaterialPageRoute(builder: (_) => const PostTaskScreen()),
    );

    if (!mounted || result == null) return;

    final budget = (result['budget'] ?? '').trim();
    final info = budget.isEmpty ? 'Just posted' : 'Rs. $budget · no offers';
    final task = <String, String>{
      ...result,
      'title': result['title'] ?? 'Untitled task',
      'status': 'Open',
      'info': info,
      'action': 'View Offers',
    };

    setState(() => tasks.insert(0, task));
    DatabaseService.instance.addTask(task);
    appState.markChanged();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Task "${result['title']}" posted')),
    );
  }

  Widget topBar() {
    return Row(
      children: [
        GestureDetector(
          onTap: () => scaffoldKey.currentState?.openDrawer(),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: kBorder),
            ),
            child: Icon(Icons.menu, size: 20, color: kDark),
          ),
        ),
        const SizedBox(width: 10),
        const KaamLogo(size: 36),
        const Spacer(),
        GestureDetector(
          onTap: () => open(const NotificationsScreen()),
          child: Stack(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kBorder),
                ),
                child: Icon(Icons.notifications_none,
                    size: 18, color: kDark),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: Color(0xFFD64545),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        GestureDetector(
          onTap: () => open(const ClientProfileScreen()),
          child: CircleAvatar(
            radius: 18,
            backgroundColor: kNavy,
            child: Text(
              avatarInitials,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Widget statCard(String value, String label, String filter) {
    return Expanded(
      child: GestureDetector(
        onTap: () => open(MyTasksScreen(initialFilter: filter)),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w700, color: kDark),
              ),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 11, color: kGrey)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    KaamThemeScope.watch(context);
    return Scaffold(
      key: scaffoldKey,
      backgroundColor: kSurface,
      drawer: ClientDrawer(
        onPostTask: openPostTask,
        onLogout: () => confirmLogout(context),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          child: ResponsiveWrapper(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                topBar(),
                const SizedBox(height: 20),
                Text(
                  'Hello, $greetingName 👋',
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w700, color: kDark),
                ),
                const SizedBox(height: 2),
                Text(
                  'What do you need done today?',
                  style: TextStyle(fontSize: 13, color: kGrey),
                ),
                const SizedBox(height: 16),
                SearchBox(
                  hint: 'Search workers by skill',
                  onSubmitted: (text) {
                    final q = text.trim();
                    if (q.isEmpty) return;
                    open(WorkersListScreen(title: 'Search results', query: q));
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: categories.map((c) {
                    return SelectChip(
                      label: c,
                      selected: false,
                      onTap: () =>
                          open(WorkersListScreen(title: c, category: c)),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                PrimaryButton(
                  text: '+ Post a Task',
                  onPressed: openPostTask,
                ),
                const SizedBox(height: 8),
                Center(
                  child: Text(
                    'Find the right person for your task',
                    style: TextStyle(fontSize: 12, color: kGrey),
                  ),
                ),
                const SizedBox(height: 16),
                AnimatedBuilder(
                  animation: appState,
                  builder: (context, _) => Row(
                    children: [
                      statCard('${countOf('Open')}', 'Open Tasks', 'Open'),
                      const SizedBox(width: 10),
                      statCard('${countOf('In Progress')}', 'Active Tasks',
                          'In Progress'),
                      const SizedBox(width: 10),
                      statCard(
                          '${countOf('Completed')}', 'Completed', 'Completed'),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                SectionHeader(
                  title: 'Recent Tasks',
                  onSeeAll: () => open(const MyTasksScreen()),
                ),
                const SizedBox(height: 12),
                AnimatedBuilder(
                  animation: appState,
                  builder: (context, _) => Column(
                    children: tasks.take(3).map((t) => TaskCard(task: t)).toList(),
                  ),
                ),
                const SizedBox(height: 12),
                SectionHeader(
                  title: 'Recommended Workers',
                  onSeeAll: () => open(
                      const WorkersListScreen(title: 'Recommended Workers')),
                ),
                const SizedBox(height: 12),
                ...workerList.take(2).map((w) => WorkerCard(worker: w)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
