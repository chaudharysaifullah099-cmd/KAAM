import 'dart:typed_data';

abstract class DatabaseService {
  static DatabaseService instance = NoOpDatabaseService();

  Future<void> initialize();

  Future<void> syncCurrentUser();

  void saveProfile();

  void saveSettings();

  void saveVerificationStatus(String status);

  void addTask(Map<String, String> task);

  Future<void> updateTask(String title, Map<String, String> changes);

  Future<void> updateTaskById(String taskId, Map<String, String> changes);

  void addJob(Map<String, String> job);

  void updateJob(String title, Map<String, String> changes);

  void deleteJob(String title);

  void addEarning(Map<String, String> earning);

  Future<Map<String, dynamic>> addReview(Map<String, String> review);

  Future<void> addChatMessage(String key, Map<String, String> message, {List<String> participantIds = const []});

  void addNotification({
    required bool client,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  });

  Future<void> addNotificationForUser({
    required String targetUserId,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  });

  Future<void> deleteTask(String title);

  Future<void> deleteTaskById(String taskId);

  Future<void> addOffer(Map<String, String> offer);

  Future<Map<String, dynamic>> submitOffer(Map<String, String> offer);

  Future<Map<String, dynamic>> requestWorkerVerification();

  Future<Map<String, dynamic>> withdrawOffer(String offerId);

  Future<Map<String, dynamic>> updateOffer({
    required String offerId,
    required String price,
    required String message,
  });

  Future<List<Map<String, String>>> getReviewsForWorker(String workerId);

  Future<Map<String, dynamic>> cancelTask(String taskId);

  Future<Map<String, dynamic>> reopenTask(String taskId);

  Future<Map<String, dynamic>> editTask({required String taskId, required Map<String, String> changes});

  Future<Map<String, dynamic>> createReport({required String targetType, required String targetId, required String reason, String details = ''});
  Future<Map<String, dynamic>> createDispute({required String taskId, required String reason, String details = ''});
  Stream<List<Map<String, dynamic>>> watchMyDisputes({int limit = 50});

  Future<Map<String, dynamic>> requestJobCompletion(
    String jobId, {
    String completionNote = '',
    List<String> proofUrls = const [],
  });

  Future<String?> uploadCompletionProof({
    required String jobId,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  });

  // Worker profile, portfolio, verification docs & availability
  Future<String?> uploadProfileImage({
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  });

  Future<String?> uploadPortfolioImage({
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  });

  Future<String?> uploadVerificationDoc({
    required String docType,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  });

  Future<void> saveAvailability({
    required bool isOnline,
    Map<String, dynamic>? availability,
  });

  // Worker wallet & withdrawals
  Stream<List<Map<String, dynamic>>> watchMyWithdrawals({int limit = 100});
  Future<Map<String, dynamic>> requestWithdrawal({
    required String amount,
    required String method,
    required String accountTitle,
    required String accountNumber,
  });

  Future<Map<String, dynamic>> startJob(String jobId);

  Future<Map<String, dynamic>> confirmJobCompletion(String jobId);

  Future<Map<String, dynamic>> updateJobTracking({
    required String jobId,
    required String stage,
    String note = '',
    int? etaMinutes,
  });

  Stream<Map<String, dynamic>?> watchJobForTask(String taskId);

  Future<List<Map<String, String>>> getOffersForTask(String taskTitle);

  Stream<List<Map<String, String>>> watchOffersForTask(String taskIdOrTitle);

  Future<List<Map<String, String>>> getMyTasks();

  Future<List<Map<String, String>>> getOpenTasksForWorker();

  Future<List<Map<String, String>>> getMyOffers();

  Future<List<Map<String, String>>> getMyJobs();

  Future<List<Map<String, String>>> getMyEarnings();

  Future<Map<String, String>?> getJobForTask(String taskId);

  Future<Map<String, dynamic>> acceptOfferTransaction(String offerId);

  Future<void> updateOfferStatus({
    required String offerId,
    required String status,
  });

  Future<void> deleteOffersForTask(String taskTitle);

  Future<void> saveJob(Map<String, String> job);

  Future<void> removeSavedJob(String title);

  Future<List<Map<String, String>>> getSavedJobs();

  Future<bool> isJobSaved(String title);

  // Saved workers (client)
  Future<void> saveWorker(Map<String, String> worker);
  Future<void> removeSavedWorker(String workerKey);
  Future<List<Map<String, String>>> getSavedWorkers();
  Future<bool> isWorkerSaved(String workerKey);

  // Blocked workers / users
  Future<void> blockWorker(Map<String, String> worker);
  Future<void> unblockWorker(String workerKey);
  Future<List<Map<String, String>>> getBlockedWorkers();
  Future<bool> isWorkerBlocked(String workerKey);

  // Chat
  Stream<List<Map<String, dynamic>>> watchChatMessages(String chatId, {int limit = 100});
  Stream<Map<String, dynamic>> watchChatMeta(String chatId);
  Stream<List<Map<String, dynamic>>> watchMyConversations({int limit = 50});
  Future<void> markChatRead(String chatId);
  Future<void> setChatTyping(String chatId, bool isTyping);
  Future<String?> uploadChatImage({
    required String chatId,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  });
  Future<void> addChatImageMessage({
    required String chatKey,
    required String imageUrl,
    required List<String> participantIds,
    String caption = '',
  });
  Future<String?> resolveChatIdForParticipant(String otherUserId);

  // Notifications
  Stream<List<Map<String, dynamic>>> watchMyNotifications({int limit = 100});
  Future<void> markNotificationRead(String notificationId);
  Future<void> markAllNotificationsRead();

  // Payments & Refunds
  Stream<List<Map<String, dynamic>>> watchMyPayments({int limit = 100});
  Stream<List<Map<String, dynamic>>> watchMyRefundRequests({int limit = 100});
  Future<Map<String, dynamic>> initiatePayment({
    required String jobId,
    required String method,
  });
  Future<Map<String, dynamic>> requestRefund({
    required String paymentId,
    required String reason,
    String details = '',
  });
}

class NoOpDatabaseService implements DatabaseService {
  const NoOpDatabaseService();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> syncCurrentUser() async {}

  @override
  void saveProfile() {}

  @override
  void saveSettings() {}

  @override
  void saveVerificationStatus(String status) {}

  @override
  void addTask(Map<String, String> task) {}

  @override
  Future<void> updateTask(String title, Map<String, String> changes) async {}

  @override
  Future<void> updateTaskById(String taskId, Map<String, String> changes) async {}

  @override
  void addJob(Map<String, String> job) {}

  @override
  void updateJob(String title, Map<String, String> changes) {}

  @override
  void deleteJob(String title) {}

  @override
  void addEarning(Map<String, String> earning) {}

  @override
  Future<Map<String, dynamic>> addReview(Map<String, String> review) async =>
      const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<void> addChatMessage(String key, Map<String, String> message, {List<String> participantIds = const []}) async {}

  @override
  void addNotification({
    required bool client,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  }) {}

  @override
  Future<void> addNotificationForUser({
    required String targetUserId,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  }) async {}

  @override
  Future<void> deleteTask(String title) async {}

  @override
  Future<void> deleteTaskById(String taskId) async {}

  @override
  Future<void> addOffer(Map<String, String> offer) async {}

  @override
  Future<Map<String, dynamic>> submitOffer(Map<String, String> offer) async =>
      const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> requestWorkerVerification() async =>
      const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> withdrawOffer(String offerId) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> updateOffer({
    required String offerId,
    required String price,
    required String message,
  }) async =>
      const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<List<Map<String, String>>> getReviewsForWorker(String workerId) async => [];

  @override
  Future<Map<String, dynamic>> cancelTask(String taskId) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> reopenTask(String taskId) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> editTask({required String taskId, required Map<String, String> changes}) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> createReport({required String targetType, required String targetId, required String reason, String details = ''}) async => const {'ok': false, 'message': 'Not implemented'};
  @override
  Future<Map<String, dynamic>> createDispute({required String taskId, required String reason, String details = ''}) async => const {'ok': false, 'message': 'Not implemented'};
  @override
  Stream<List<Map<String, dynamic>>> watchMyDisputes({int limit = 50}) => const Stream.empty();

  @override
  Future<Map<String, dynamic>> requestJobCompletion(
    String jobId, {
    String completionNote = '',
    List<String> proofUrls = const [],
  }) async =>
      const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<String?> uploadCompletionProof({
    required String jobId,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async =>
      null;

  @override
  Future<String?> uploadProfileImage({
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async =>
      null;

  @override
  Future<String?> uploadPortfolioImage({
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async =>
      null;

  @override
  Future<String?> uploadVerificationDoc({
    required String docType,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async =>
      null;

  @override
  Future<void> saveAvailability({
    required bool isOnline,
    Map<String, dynamic>? availability,
  }) async {}

  @override
  Stream<List<Map<String, dynamic>>> watchMyWithdrawals({int limit = 100}) =>
      const Stream.empty();

  @override
  Future<Map<String, dynamic>> requestWithdrawal({
    required String amount,
    required String method,
    required String accountTitle,
    required String accountNumber,
  }) async =>
      const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> startJob(String jobId) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> confirmJobCompletion(String jobId) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> updateJobTracking({
    required String jobId,
    required String stage,
    String note = '',
    int? etaMinutes,
  }) async =>
      const {'ok': false, 'message': 'Not implemented'};

  @override
  Stream<Map<String, dynamic>?> watchJobForTask(String taskId) => const Stream.empty();

  @override
  Future<List<Map<String, String>>> getOffersForTask(String taskTitle) async => [];

  @override
  Stream<List<Map<String, String>>> watchOffersForTask(String taskIdOrTitle) =>
      Stream.fromFuture(getOffersForTask(taskIdOrTitle));

  @override
  Future<List<Map<String, String>>> getMyTasks() async => [];

  @override
  Future<List<Map<String, String>>> getOpenTasksForWorker() async => [];

  @override
  Future<List<Map<String, String>>> getMyOffers() async => [];

  @override
  Future<List<Map<String, String>>> getMyJobs() async => [];

  @override
  Future<List<Map<String, String>>> getMyEarnings() async => [];

  @override
  Future<Map<String, String>?> getJobForTask(String taskId) async => null;

  @override
  Future<Map<String, dynamic>> acceptOfferTransaction(String offerId) async =>
      const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<void> updateOfferStatus({required String offerId, required String status}) async {}

  @override
  Future<void> deleteOffersForTask(String taskTitle) async {}

  @override
  Future<void> saveJob(Map<String, String> job) async {}

  @override
  Future<void> removeSavedJob(String title) async {}

  @override
  Future<List<Map<String, String>>> getSavedJobs() async => [];

  @override
  Future<bool> isJobSaved(String title) async => false;

  @override
  Future<void> saveWorker(Map<String, String> worker) async {}
  @override
  Future<void> removeSavedWorker(String workerKey) async {}
  @override
  Future<List<Map<String, String>>> getSavedWorkers() async => [];
  @override
  Future<bool> isWorkerSaved(String workerKey) async => false;

  @override
  Future<void> blockWorker(Map<String, String> worker) async {}
  @override
  Future<void> unblockWorker(String workerKey) async {}
  @override
  Future<List<Map<String, String>>> getBlockedWorkers() async => [];
  @override
  Future<bool> isWorkerBlocked(String workerKey) async => false;

  @override
  Stream<List<Map<String, dynamic>>> watchChatMessages(String chatId, {int limit = 100}) => const Stream.empty();
  @override
  Stream<Map<String, dynamic>> watchChatMeta(String chatId) => const Stream.empty();
  @override
  Stream<List<Map<String, dynamic>>> watchMyConversations({int limit = 50}) => const Stream.empty();
  @override
  Future<void> markChatRead(String chatId) async {}
  @override
  Future<void> setChatTyping(String chatId, bool isTyping) async {}
  @override
  Future<String?> uploadChatImage({
    required String chatId,
    required Uint8List bytes,
    String fileExtension = 'jpg',
    String contentType = 'image/jpeg',
  }) async => null;
  @override
  Future<void> addChatImageMessage({
    required String chatKey,
    required String imageUrl,
    required List<String> participantIds,
    String caption = '',
  }) async {}
  @override
  Future<String?> resolveChatIdForParticipant(String otherUserId) async => null;
  @override
  Stream<List<Map<String, dynamic>>> watchMyNotifications({int limit = 100}) => const Stream.empty();
  @override
  Future<void> markNotificationRead(String notificationId) async {}
  @override
  Future<void> markAllNotificationsRead() async {}

  @override
  Stream<List<Map<String, dynamic>>> watchMyPayments({int limit = 100}) => const Stream.empty();
  @override
  Stream<List<Map<String, dynamic>>> watchMyRefundRequests({int limit = 100}) => const Stream.empty();
  @override
  Future<Map<String, dynamic>> initiatePayment({
    required String jobId,
    required String method,
  }) async =>
      const {'ok': false, 'message': 'Not implemented'};
  @override
  Future<Map<String, dynamic>> requestRefund({
    required String paymentId,
    required String reason,
    String details = '',
  }) async =>
      const {'ok': false, 'message': 'Not implemented'};
}
