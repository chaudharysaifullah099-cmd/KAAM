abstract class DatabaseService {
  static DatabaseService instance = NoOpDatabaseService();

  Future<void> initialize();

  Future<void> syncCurrentUser();

  void saveProfile();

  void saveSettings();

  void saveVerificationStatus(String status);

  void addTask(Map<String, String> task);

  void updateTask(String title, Map<String, String> changes);

  void updateTaskById(String taskId, Map<String, String> changes);

  void addJob(Map<String, String> job);

  void updateJob(String title, Map<String, String> changes);

  void deleteJob(String title);

  void addEarning(Map<String, String> earning);

  Future<Map<String, dynamic>> addReview(Map<String, String> review);

  void addChatMessage(String key, Map<String, String> message, {List<String> participantIds = const []});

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

  Future<Map<String, dynamic>> cancelTask(String taskId);

  Future<Map<String, dynamic>> createReport({required String targetType, required String targetId, required String reason, String details = ''});
  Future<Map<String, dynamic>> createDispute({required String taskId, required String reason, String details = ''});

  Future<Map<String, dynamic>> requestJobCompletion(String jobId);

  Future<Map<String, dynamic>> confirmJobCompletion(String jobId);

  Future<List<Map<String, String>>> getOffersForTask(String taskTitle);

  Future<List<Map<String, String>>> getMyTasks();

  Future<List<Map<String, String>>> getOpenTasksForWorker();

  Future<List<Map<String, String>>> getMyOffers();

  Future<List<Map<String, String>>> getMyJobs();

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
  void updateTask(String title, Map<String, String> changes) {}

  @override
  void updateTaskById(String taskId, Map<String, String> changes) {}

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
  void addChatMessage(String key, Map<String, String> message, {List<String> participantIds = const []}) {}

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
  Future<Map<String, dynamic>> cancelTask(String taskId) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> createReport({required String targetType, required String targetId, required String reason, String details = ''}) async => const {'ok': false, 'message': 'Not implemented'};
  @override
  Future<Map<String, dynamic>> createDispute({required String taskId, required String reason, String details = ''}) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> requestJobCompletion(String jobId) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<Map<String, dynamic>> confirmJobCompletion(String jobId) async => const {'ok': false, 'message': 'Not implemented'};

  @override
  Future<List<Map<String, String>>> getOffersForTask(String taskTitle) async => [];

  @override
  Future<List<Map<String, String>>> getMyTasks() async => [];

  @override
  Future<List<Map<String, String>>> getOpenTasksForWorker() async => [];

  @override
  Future<List<Map<String, String>>> getMyOffers() async => [];

  @override
  Future<List<Map<String, String>>> getMyJobs() async => [];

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
}
