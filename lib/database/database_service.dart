abstract class DatabaseService {
  static DatabaseService instance = NoOpDatabaseService();

  Future<void> initialize();

  Future<void> syncCurrentUser();

  void saveProfile();

  void saveSettings();

  void saveVerificationStatus(String status);

  void addTask(Map<String, String> task);

  void updateTask(String title, Map<String, String> changes);

  void addJob(Map<String, String> job);

  void updateJob(String title, Map<String, String> changes);

  void deleteJob(String title);

  void addEarning(Map<String, String> earning);

  void addReview(Map<String, String> review);

  void addChatMessage(String key, Map<String, String> message);

  void addNotification({
    required bool client,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  });

  Future<void> deleteTask(String title);

  Future<void> addOffer(Map<String, String> offer);

  Future<List<Map<String, String>>> getOffersForTask(String taskTitle);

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
  void addJob(Map<String, String> job) {}

  @override
  void updateJob(String title, Map<String, String> changes) {}

  @override
  void deleteJob(String title) {}

  @override
  void addEarning(Map<String, String> earning) {}

  @override
  void addReview(Map<String, String> review) {}

  @override
  void addChatMessage(String key, Map<String, String> message) {}

  @override
  void addNotification({
    required bool client,
    required String type,
    required String title,
    Map<String, String> extra = const {},
  }) {}

  @override
  Future<void> deleteTask(String title) async {}

  @override
  Future<void> addOffer(Map<String, String> offer) async {}

  @override
  Future<List<Map<String, String>>> getOffersForTask(String taskTitle) async => [];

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
