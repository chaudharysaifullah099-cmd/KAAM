import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kaam/auth/auth_service.dart';
import 'package:kaam/auth/session.dart';
import 'package:kaam/client_screens/my_task_screen.dart';
import 'package:kaam/client_screens/sample_data.dart';

import 'package:kaam/database/database_service.dart';
import 'package:kaam/worker_screens/browse_task_screen.dart';
import 'package:kaam/worker_screens/my_job_screen.dart';
import 'package:kaam/worker_screens/my_offers_screen.dart';
import 'package:kaam/worker_screens/worker_sample_data.dart';

import 'fake_auth_service.dart';

Future<void> loadRealFonts() async {
  final loader = FontLoader('Poppins')
    ..addFont(rootBundle.load('assets/fonts/Poppins/Poppins-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Poppins/Poppins-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Poppins/Poppins-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Poppins/Poppins-Bold.ttf'));
  await loader.load();
}

void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void approveWorkerSession() {
  UserSession.role = 'worker';
  UserSession.name = 'Test Worker';
  UserSession.city = 'Lahore';
  UserSession.skills
    ..clear()
    ..add('Electrical');
  UserSession.workerApprovalStatus = 'approved';
  UserSession.accountStatus = 'active';
}

class FakeDb extends NoOpDatabaseService {
  List<Map<String, String>> myTasksResult = [];
  List<Map<String, String>> openTasksResult = [];
  List<Map<String, String>> myOffersResult = [];
  List<Map<String, String>> myJobsResult = [];
  List<Map<String, String>> offersForTaskResult = [];
  Map<String, String>? jobForTaskResult;
  Map<String, dynamic> cancelTaskResult = {'ok': true, 'message': 'Task cancelled.'};
  Map<String, dynamic> withdrawOfferResult = {'ok': true, 'message': 'Offer withdrawn.'};
  Map<String, dynamic> requestJobCompletionResult = {'ok': true, 'message': 'Completion requested.'};
  Map<String, dynamic> confirmJobCompletionResult = {'ok': true, 'message': 'Job completed.'};
  Map<String, dynamic> acceptOfferResult = {'ok': true, 'message': 'Offer accepted.'};
  bool throwMyTasks = false;
  bool throwOpenTasks = false;
  bool throwMyOffers = false;
  bool throwMyJobs = false;
  int cancelCalls = 0;
  int withdrawCalls = 0;
  int requestCompletionCalls = 0;
  int confirmCompletionCalls = 0;
  String? lastCancelledTaskId;
  String? lastWithdrawnOfferId;
  String? lastRequestedJobId;
  String? lastConfirmedJobId;
  String? lastJobLookupTaskId;

  @override
  Future<List<Map<String, String>>> getMyTasks() async {
    if (throwMyTasks) throw Exception('boom');
    return myTasksResult.map((e) => Map<String, String>.from(e)).toList();
  }

  @override
  Future<List<Map<String, String>>> getOpenTasksForWorker() async {
    if (throwOpenTasks) throw Exception('boom');
    return openTasksResult.map((e) => Map<String, String>.from(e)).toList();
  }

  @override
  Future<List<Map<String, String>>> getMyOffers() async {
    if (throwMyOffers) throw Exception('boom');
    return myOffersResult.map((e) => Map<String, String>.from(e)).toList();
  }

  @override
  Future<List<Map<String, String>>> getMyJobs() async {
    if (throwMyJobs) throw Exception('boom');
    return myJobsResult.map((e) => Map<String, String>.from(e)).toList();
  }

  @override
  Future<List<Map<String, String>>> getOffersForTask(String taskTitle) async {
    return offersForTaskResult.map((e) => Map<String, String>.from(e)).toList();
  }

  @override
  Future<Map<String, String>?> getJobForTask(String taskId) async {
    lastJobLookupTaskId = taskId;
    return jobForTaskResult == null ? null : Map<String, String>.from(jobForTaskResult!);
  }

  @override
  Future<Map<String, dynamic>> cancelTask(String taskId) async {
    cancelCalls++;
    lastCancelledTaskId = taskId;
    return cancelTaskResult;
  }

  @override
  Future<Map<String, dynamic>> withdrawOffer(String offerId) async {
    withdrawCalls++;
    lastWithdrawnOfferId = offerId;
    return withdrawOfferResult;
  }

  @override
  Future<Map<String, dynamic>> requestJobCompletion(String jobId) async {
    requestCompletionCalls++;
    lastRequestedJobId = jobId;
    return requestJobCompletionResult;
  }

  @override
  Future<Map<String, dynamic>> confirmJobCompletion(String jobId) async {
    confirmCompletionCalls++;
    lastConfirmedJobId = jobId;
    return confirmJobCompletionResult;
  }

  @override
  Future<Map<String, dynamic>> acceptOfferTransaction(String offerId) async {
    return acceptOfferResult;
  }
}

void main() {
  setUpAll(loadRealFonts);
  late FakeDb db;

  setUp(() {
    AuthService.instance = FakeAuthService();
    UserSession.clear();
    myTasks
      ..clear()
      ..addAll(sampleTasks);
    openTasks.clear();
    myJobs.clear();
    db = FakeDb();
    DatabaseService.instance = db;
  });

  tearDown(() {
    AuthService.instance = FirebaseAuthService();
    DatabaseService.instance = NoOpDatabaseService();
  });

  testWidgets('client My Tasks shows real loaded tasks', (tester) async {
    usePhoneSize(tester);
    db.myTasksResult = [
      {'id': 't1', 'docId': 't1', 'taskId': 't1', 'ownerId': 'client1', 'title': 'Fix sink', 'status': 'Open', 'info': 'Rs. 500', 'action': 'View Offers'},
    ];
    await tester.pumpWidget(const MaterialApp(home: MyTasksScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Fix sink'), findsOneWidget);
  });

  testWidgets('client My Tasks shows empty state', (tester) async {
    usePhoneSize(tester);
    db.myTasksResult = [];
    await tester.pumpWidget(const MaterialApp(home: MyTasksScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('No tasks found for this filter.'), findsOneWidget);
  });

  testWidgets('client My Tasks shows error state on load failure', (tester) async {
    usePhoneSize(tester);
    db.throwMyTasks = true;
    await tester.pumpWidget(const MaterialApp(home: MyTasksScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Could not load your tasks. Please try again.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('client can cancel open task via callable and UI refreshes', (tester) async {
    usePhoneSize(tester);
    db.myTasksResult = [
      {'id': 't2', 'docId': 't2', 'taskId': 't2', 'ownerId': 'client1', 'title': 'Paint wall', 'status': 'Open', 'info': 'Rs. 1000', 'action': 'View Offers'},
    ];
    await tester.pumpWidget(const MaterialApp(home: MyTasksScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Paint wall'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel Task'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel Task'));
    await tester.pumpAndSettle();

    expect(db.cancelCalls, 1);
    expect(db.lastCancelledTaskId, 't2');
  });

  testWidgets('client completion lookup uses getJobForTask when task has no jobId', (tester) async {
    usePhoneSize(tester);
    db.myTasksResult = [
      {'id': 't3', 'docId': 't3', 'taskId': 't3', 'ownerId': 'client1', 'title': 'AC service', 'status': 'CompletionRequested', 'info': 'Waiting', 'action': 'View'},
    ];
    db.jobForTaskResult = {'jobId': 'job_t3', 'taskId': 't3', 'clientId': 'client1'};
    await tester.pumpWidget(const MaterialApp(home: MyTasksScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Confirm Completion'), findsOneWidget);
    await tester.tap(find.text('Confirm Completion'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(TextButton, 'Confirm'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(db.lastJobLookupTaskId, 't3');
    expect(db.confirmCompletionCalls, 1);
    expect(db.lastConfirmedJobId, 'job_t3');
  });

  testWidgets('worker browse tasks shows real open tasks', (tester) async {
    usePhoneSize(tester);
    approveWorkerSession();
    db.openTasksResult = [
      {'id': 'tw1', 'docId': 'tw1', 'taskId': 'tw1', 'ownerId': 'client9', 'title': 'Install fan', 'status': 'Open', 'category': 'Home Services', 'description': 'Need fan installed', 'budget': '1500', 'price': '1500', 'location': 'Lahore', 'where': 'Lahore', 'due': 'Tomorrow', 'mode': 'Onsite'},
    ];
    await tester.pumpWidget(const MaterialApp(home: BrowseTasksScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Install fan'), findsOneWidget);
  });

  testWidgets('worker browse tasks shows empty state', (tester) async {
    usePhoneSize(tester);
    approveWorkerSession();
    db.openTasksResult = [];
    await tester.pumpWidget(const MaterialApp(home: BrowseTasksScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('No open tasks available right now.'), findsOneWidget);
  });

  testWidgets('worker My Offers shows real offers and withdraw calls callable', (tester) async {
    usePhoneSize(tester);
    db.myOffersResult = [
      {'id': 'o1', 'offerId': 'o1', 'taskId': 't9', 'taskTitle': 'Fix door', 'workerId': 'w1', 'price': '900', 'status': 'Pending', 'message': 'Can do today'},
    ];
    await tester.pumpWidget(const MaterialApp(home: MyOffersScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Fix door'), findsOneWidget);
    expect(find.text('Withdraw'), findsOneWidget);

    await tester.tap(find.text('Withdraw'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Withdraw'));
    await tester.pumpAndSettle();

    expect(db.withdrawCalls, 1);
    expect(db.lastWithdrawnOfferId, 'o1');
  });

  testWidgets('worker My Jobs shows real jobs and request completion calls callable', (tester) async {
    usePhoneSize(tester);
    db.myJobsResult = [
      {'id': 'j1', 'jobId': 'j1', 'taskId': 't7', 'clientId': 'c1', 'workerId': 'w1', 'title': 'Repair AC', 'client': 'Ali', 'price': '2000', 'status': 'In Progress'},
    ];
    await tester.pumpWidget(const MaterialApp(home: MyJobsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Repair AC'), findsOneWidget);
    await tester.tap(find.text('Request Completion'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Request completion'));
    await tester.pumpAndSettle();

    expect(db.requestCompletionCalls, 1);
    expect(db.lastRequestedJobId, 'j1');
  });

  testWidgets('client cancel shows callable failure message', (tester) async {
    usePhoneSize(tester);
    db.myTasksResult = [
      {'id': 't4', 'docId': 't4', 'taskId': 't4', 'ownerId': 'client1', 'title': 'Broken tap', 'status': 'Open', 'info': 'Rs. 100', 'action': 'View Offers'},
    ];
    db.cancelTaskResult = {'ok': false, 'message': 'Assigned/in-progress tasks require a supported resolution flow.'};
    await tester.pumpWidget(const MaterialApp(home: MyTasksScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel Task').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel Task'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(db.cancelCalls, 1);
    expect(find.textContaining('resolution flow'), findsOneWidget);
  });

  testWidgets('completion lookup handles missing job safely', (tester) async {
    usePhoneSize(tester);
    db.myTasksResult = [
      {'id': 't5', 'docId': 't5', 'taskId': 't5', 'ownerId': 'client1', 'title': 'No job', 'status': 'CompletionRequested', 'info': 'Waiting', 'action': 'View'},
    ];
    db.jobForTaskResult = null;
    await tester.pumpWidget(const MaterialApp(home: MyTasksScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Confirm Completion'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(db.lastJobLookupTaskId, 't5');
    expect(db.confirmCompletionCalls, 0);
    expect(find.textContaining('No matching job found'), findsOneWidget);
  });

  testWidgets('completion lookup handles duplicate job safely', (tester) async {
    usePhoneSize(tester);
    db.myTasksResult = [
      {'id': 't6', 'docId': 't6', 'taskId': 't6', 'ownerId': 'client1', 'title': 'Dup job', 'status': 'CompletionRequested', 'info': 'Waiting', 'action': 'View'},
    ];
    db.jobForTaskResult = {'__error__': 'duplicate'};
    await tester.pumpWidget(const MaterialApp(home: MyTasksScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Confirm Completion'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(db.confirmCompletionCalls, 0);
    expect(find.textContaining('Multiple job records'), findsOneWidget);
  });
}
