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
}
