import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaam/auth/session.dart';
import 'package:kaam/database/database_service.dart';
import 'package:kaam/database/firestore_database_service.dart';
import 'package:kaam/worker_screens/browse_task_screen.dart';
import 'package:kaam/worker_screens/earning_screen.dart';
import 'package:kaam/worker_screens/my_job_screen.dart';
import 'package:kaam/worker_screens/my_offers_screen.dart';
import 'package:kaam/worker_screens/saved_jobs_screen.dart';
import 'package:kaam/worker_screens/send_offer_screen.dart';
import 'package:kaam/worker_screens/task_detail_screen.dart';
import 'package:kaam/worker_screens/worker_drawer.dart';
import 'package:kaam/widgets/widgets.dart';

class _FakeWorkerDb extends NoOpDatabaseService {
  List<Map<String, String>> openTasksData = [];
  List<Map<String, String>> jobsData = [];
  List<Map<String, String>> offersData = [];
  List<Map<String, String>> savedJobsData = [];
  List<Map<String, String>> earningsData = [];
  List<Map<String, dynamic>> withdrawalsData = [];
  final List<Map<String, String>> updatedOffers = [];
  final List<String> removedSavedKeys = [];

  @override
  Future<List<Map<String, String>>> getMyEarnings() async =>
      List<Map<String, String>>.from(earningsData);

  @override
  Stream<List<Map<String, dynamic>>> watchMyWithdrawals({int limit = 100}) =>
      Stream.value(List<Map<String, dynamic>>.from(withdrawalsData));

  @override
  Future<List<Map<String, String>>> getOpenTasksForWorker() async =>
      List<Map<String, String>>.from(openTasksData);

  @override
  Future<List<Map<String, String>>> getMyJobs() async =>
      List<Map<String, String>>.from(jobsData);

  @override
  Future<List<Map<String, String>>> getMyOffers() async =>
      List<Map<String, String>>.from(offersData);

  @override
  Future<Map<String, dynamic>> updateOffer({
    required String offerId,
    required String price,
    required String message,
  }) async {
    updatedOffers.add({'offerId': offerId, 'price': price, 'message': message});
    for (var i = 0; i < offersData.length; i++) {
      if ((offersData[i]['id'] ?? offersData[i]['offerId']) == offerId) {
        offersData[i] = {
          ...offersData[i],
          'price': price,
          'message': message,
        };
      }
    }
    return {'ok': true, 'message': 'Offer updated.'};
  }

  @override
  Future<List<Map<String, String>>> getSavedJobs() async =>
      List<Map<String, String>>.from(savedJobsData);

  @override
  Future<void> removeSavedJob(String key) async {
    removedSavedKeys.add(key);
    savedJobsData.removeWhere((j) => (j['taskId'] ?? j['title']) == key);
  }

  @override
  Future<bool> isJobSaved(String key) async =>
      savedJobsData.any((j) => (j['taskId'] ?? j['title']) == key);
}

void _approveWorkerSession({String name = 'Sara Worker'}) {
  UserSession.clear();
  UserSession.signIn(email: 'sara@test.com', name: name, role: 'worker');
  UserSession.saveProfile(
    name: name,
    city: 'Lahore',
    skills: {'Design'},
    role: 'worker',
  );
  UserSession.workerApprovalStatus = 'approved';
  UserSession.accountStatus = 'active';
}

void main() {
  late _FakeWorkerDb fakeDb;
  late DatabaseService originalDb;

  setUp(() {
    originalDb = DatabaseService.instance;
    fakeDb = _FakeWorkerDb();
    DatabaseService.instance = fakeDb;
    _approveWorkerSession();
  });

  tearDown(() {
    DatabaseService.instance = originalDb;
    UserSession.clear();
  });

  group('FirestoreDatabaseService.mapTaskDocData', () {
    test('preserves open-mirror worker fields', () {
      final mapped = FirestoreDatabaseService.mapTaskDocData('task1_open', {
        'kind': 'open',
        'taskId': 'task1',
        'ownerId': 'client1',
        'status': 'Open',
        'title': 'Design Flyer',
        'data': {
          'taskId': 'task1',
          'title': 'Design Flyer',
          'category': 'Design',
          'price': '2500',
          'where': 'Lahore',
          'mode': 'Nearby',
          'due': 'Due Friday',
          'km': '2.5',
          'client': 'Ayesha',
          'posted': 'Just now',
          'description': 'Need a clean A5 flyer.',
        },
      });

      expect(mapped['taskId'], 'task1');
      expect(mapped['price'], '2500');
      expect(mapped['budget'], '2500');
      expect(mapped['where'], 'Lahore');
      expect(mapped['location'], 'Lahore');
      expect(mapped['mode'], 'Nearby');
      expect(mapped['workType'], 'Nearby');
      expect(mapped['due'], 'Due Friday');
      expect(mapped['km'], '2.5');
      expect(mapped['client'], 'Ayesha');
      expect(mapped['posted'], 'Just now');
    });

    test('falls back from client fields and remote mode', () {
      final mapped = FirestoreDatabaseService.mapTaskDocData('task2', {
        'kind': 'client',
        'ownerId': 'client2',
        'status': 'Open',
        'title': 'Write Blog',
        'data': {
          'category': 'Writing',
          'budget': '1200',
          'workType': 'Remote',
          'deadline': '2026-12-30',
        },
      });

      expect(mapped['price'], '1200');
      expect(mapped['mode'], 'Remote');
      expect(mapped['where'], 'Remote');
      expect(mapped['due'], 'Due 2026-12-30');
    });
  });

  group('taskMatchesCategoryFilter', () {
    test('matches specific WorkerHomeScreen chips and grouped categories', () {
      final designTask = {'category': 'Design', 'title': 'Logo work'};
      final itTask = {'category': 'IT Support', 'title': 'Fix laptop'};
      final writingTask = {'category': 'Writing', 'title': 'Article'};
      final tutoringTask = {'category': 'Tutoring', 'title': 'Math tutor'};

      expect(taskMatchesCategoryFilter(designTask, 'Design'), isTrue);
      expect(taskMatchesCategoryFilter(designTask, 'Design & Creative'), isTrue);
      expect(taskMatchesCategoryFilter(itTask, 'IT Support'), isTrue);
      expect(taskMatchesCategoryFilter(itTask, 'Technology'), isTrue);
      expect(taskMatchesCategoryFilter(writingTask, 'Writing'), isTrue);
      expect(taskMatchesCategoryFilter(tutoringTask, 'Tutoring'), isTrue);
      expect(taskMatchesCategoryFilter(designTask, 'Tutoring'), isFalse);
      expect(taskMatchesCategoryFilter(designTask, 'All'), isTrue);
    });
  });

  testWidgets('SendOfferScreen handles missing price/title and edit mode', (tester) async {
    Map<String, String>? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: ElevatedButton(
            onPressed: () async {
              result = await Navigator.push<Map<String, String>>(
                context,
                MaterialPageRoute(
                  builder: (_) => const SendOfferScreen(
                    task: {},
                    initialPrice: '1500',
                    initialMessage: 'I can complete this quickly and cleanly.',
                    screenTitle: 'Edit Offer',
                    submitLabel: 'Save Changes',
                  ),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Offer'), findsOneWidget);
    expect(find.text('Budget TBD'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), '1800');
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(result?['price'], '1,800');
    expect(result?['message'], 'I can complete this quickly and cleanly.');
  });

  testWidgets('BrowseTasksScreen matches Design chip and clears filters', (tester) async {
    fakeDb.openTasksData = [
      {
        'taskId': 't1',
        'title': 'Restaurant Menu Design',
        'category': 'Design',
        'price': '2000',
        'where': 'Remote',
        'mode': 'Remote',
        'due': 'Due soon',
      },
      {
        'taskId': 't2',
        'title': 'Math Tutor',
        'category': 'Tutoring',
        'price': '1500',
        'where': 'Lahore',
        'mode': 'Nearby',
        'due': 'Due Friday',
      },
    ];

    await tester.pumpWidget(const MaterialApp(
      home: BrowseTasksScreen(category: 'Design', mode: 'Remote'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Restaurant Menu Design'), findsOneWidget);
    expect(find.text('Math Tutor'), findsNothing);
    expect(find.text('Rs. 2000 • Remote'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();

    expect(find.text('Restaurant Menu Design'), findsOneWidget);
    expect(find.text('Math Tutor'), findsOneWidget);
  });

  testWidgets('MyJobsScreen Active filter includes Assigned/In Progress/CompletionRequested', (tester) async {
    fakeDb.jobsData = [
      {'id': 'j1', 'title': 'Job Assigned', 'status': 'Assigned', 'amount': 'Rs. 1,000', 'client': 'Ali'},
      {'id': 'j2', 'title': 'Job Running', 'status': 'In Progress', 'price': '', 'amount': 'Rs. 2,000', 'client': 'Bina'},
      {'id': 'j3', 'title': 'Job Review', 'status': 'CompletionRequested', 'price': '3000', 'client': 'Omar'},
      {'id': 'j4', 'title': 'Job Done', 'status': 'Completed', 'price': '4000', 'client': 'Zara'},
    ];

    await tester.pumpWidget(const MaterialApp(
      home: MyJobsScreen(initialFilter: 'Active'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Job Assigned'), findsOneWidget);
    expect(find.text('Job Running'), findsOneWidget);
    expect(find.text('Job Review'), findsOneWidget);
    expect(find.text('Job Done'), findsNothing);
    expect(find.textContaining('Rs. Rs.'), findsNothing);
    expect(find.text('Rs. 2,000 • Bina'), findsOneWidget);
  });

  testWidgets('MyOffersScreen edits pending offer and hides edit for withdrawn', (tester) async {
    fakeDb.offersData = [
      {
        'id': 'o1',
        'taskId': 't1',
        'taskTitle': 'Build Portfolio',
        'price': '3000',
        'message': 'Experienced designer ready to start today.',
        'status': 'Pending',
      },
      {
        'id': 'o2',
        'taskId': 't2',
        'taskTitle': 'Old Task',
        'price': '1000',
        'message': 'Withdrawn offer message here.',
        'status': 'Withdrawn',
      },
    ];

    await tester.pumpWidget(const MaterialApp(home: MyOffersScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Edit'), findsOneWidget);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), '3500');
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(fakeDb.updatedOffers.length, 1);
    expect(fakeDb.updatedOffers.first['offerId'], 'o1');
    expect(fakeDb.updatedOffers.first['price'], '3,500');
  });

  testWidgets('TaskDetailsScreen reflects existing pending offer by taskId', (tester) async {
    fakeDb.offersData = [
      {'id': 'o1', 'taskId': 't_pending', 'status': 'Pending'},
      {'id': 'o2', 'taskId': 't_withdrawn', 'status': 'Withdrawn'},
    ];

    await tester.pumpWidget(const MaterialApp(
      home: TaskDetailsScreen(
        task: {
          'taskId': 't_pending',
          'title': 'Logo Task',
          'category': 'Design',
          'price': '2000',
          'where': 'Remote',
          'mode': 'Remote',
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Offer Sent (Pending)'), findsOneWidget);
    expect(find.text('Manage in My Offers'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(
      home: TaskDetailsScreen(
        task: {
          'taskId': 't_withdrawn',
          'title': 'Logo Task',
          'category': 'Design',
          'price': '2000',
          'where': 'Remote',
          'mode': 'Remote',
        },
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Send Offer'), findsOneWidget);
  });

  testWidgets('SavedJobsScreen removes saved job by taskId', (tester) async {
    fakeDb.savedJobsData = [
      {'taskId': 't99', 'title': 'Same Title', 'category': 'Design', 'budget': '2200'},
    ];

    await tester.pumpWidget(const MaterialApp(home: SavedJobsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Design • Rs. 2200'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(fakeDb.removedSavedKeys, ['t99']);
    expect(find.text('No saved jobs yet.'), findsOneWidget);
  });

  testWidgets('WorkerDrawer shows real session name and Verification entry', (tester) async {
    UserSession.clear();
    UserSession.signIn(email: 'w@test.com', name: 'Bilal Tariq', role: 'worker');

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        drawer: WorkerDrawer(onLogout: () {}),
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => Scaffold.of(context).openDrawer(),
            child: const Text('Menu'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();

    expect(find.text('Bilal Tariq'), findsOneWidget);
    expect(find.text('BT'), findsOneWidget);
    expect(find.text('Ali Ahmed'), findsNothing);
    expect(find.text('Verification'), findsOneWidget);
  });

  testWidgets('VerifiedBadge renders compact and full variants', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            VerifiedBadge(),
            VerifiedBadge(compact: true),
          ],
        ),
      ),
    ));

    expect(find.text('Verified'), findsOneWidget);
    expect(find.byIcon(Icons.verified), findsNWidgets(2));
  });

  testWidgets('MyJobsScreen Cancelled filter shows only cancelled jobs', (tester) async {
    fakeDb.jobsData = [
      {'id': 'j1', 'title': 'Cancelled Job', 'status': 'Cancelled', 'price': '1500', 'client': 'Usman'},
      {'id': 'j2', 'title': 'Done Job', 'status': 'Completed', 'price': '2000', 'client': 'Zara'},
    ];

    await tester.pumpWidget(const MaterialApp(
      home: MyJobsScreen(initialFilter: 'Cancelled'),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Cancelled Job'), findsOneWidget);
    expect(find.text('Done Job'), findsNothing);
  });

  testWidgets('Unapproved worker is blocked from Offers, Jobs, Earnings, and Saved Jobs', (tester) async {
    UserSession.workerApprovalStatus = 'pending';

    await tester.pumpWidget(const MaterialApp(home: MyOffersScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('admin approval is required'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: MyJobsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('admin approval is required'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: EarningsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('admin approval is required'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: SavedJobsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('admin approval is required'), findsOneWidget);
  });

  testWidgets('EarningsScreen computes available balance from verified earnings minus withdrawals', (tester) async {
    fakeDb.jobsData = [
      {'id': 'j1', 'title': 'Logo Job', 'status': 'Completed', 'price': '5000'},
      {'id': 'j2', 'title': 'App Fix', 'status': 'Completed', 'price': '2000'},
    ];
    fakeDb.earningsData = [
      {'id': 'e1', 'title': 'Logo Job', 'amount': '5000', 'status': 'Verified', 'date': '2027-01-01'},
      {'id': 'e2', 'title': 'App Fix', 'amount': '2000', 'status': 'Pending', 'date': '2027-01-01'},
    ];
    fakeDb.withdrawalsData = [
      {
        'withdrawalId': 'w1',
        'amount': '1500',
        'amountValue': 1500.0,
        'method': 'jazzcash',
        'accountTitle': 'Sara Worker',
        'accountNumber': '03001234567',
        'status': 'paid',
        'payoutStatus': 'paid',
        'createdAt': 1700000000000,
      },
    ];

    await tester.pumpWidget(const MaterialApp(home: EarningsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Rs. 5,000'), findsOneWidget);
    expect(find.text('Available balance: Rs. 3,500'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.text('Wallet'));
    await tester.pumpAndSettle();
    expect(find.text('Rs. 3,500'), findsOneWidget);
    expect(find.text('+ Rs. 5,000'), findsOneWidget);
    expect(find.text('- Rs. 1,500'), findsOneWidget);

    await tester.tap(find.text('Withdrawals'));
    await tester.pumpAndSettle();
    expect(find.text('Rs. 1500'), findsOneWidget);
    expect(find.textContaining('JazzCash'), findsOneWidget);
  });
}
