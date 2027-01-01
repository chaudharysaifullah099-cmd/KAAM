// Holds the signed in user so every screen shows the same name / role.
// Firebase will replace this later, the screens already read from here.
class UserSession {
  UserSession._();

  static String name = '';
  static String email = '';
  static String role = 'client';
  static String city = '';
  static String bio = '';
  static String workPreference = 'Both';
  static final Set<String> skills = {};
  static String profileImageUrl = '';
  static String experience = '';
  static String hourlyRate = '';
  static final Set<String> serviceCategories = {};
  static final List<Map<String, String>> portfolioItems = [];
  static final List<Map<String, String>> verificationDocs = [];
  static bool isOnline = true;
  static Map<String, dynamic> availability = {
    'days': <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
    'startTime': '09:00',
    'endTime': '18:00',
    'note': '',
  };
  static double? lat;
  static double? lng;
  /// True only when the signed-in Firebase user has the trusted `admin` custom
  /// claim (set via Admin SDK / Cloud Function). Never set from client input.
  static bool isAdmin = false;
  /// Account status from Firestore (e.g. active/suspended). Client-side UX
  /// only; real enforcement should also disable the Firebase Auth user via Admin SDK.
  static String accountStatus = 'active';
  static String accountStatusReason = '';
  /// Worker verification state mirrored from Firestore (server-authoritative for access).
  /// Values: not_requested, pending, approved, rejected (or empty/unknown).
  static String workerApprovalStatus = 'not_requested';
  static String workerApprovalReason = '';

  static bool get isWorker => role == 'worker';
  static bool get isClient => role == 'client';

  /// Minimal client-side profile completeness check for worker gating.
  /// Server-side eligibility (submitOffer/acceptOffer) remains authoritative.
  static bool get isWorkerProfileComplete {
    if (!isWorker) return true;
    return name.trim().isNotEmpty && city.trim().isNotEmpty && skills.isNotEmpty;
  }

  static bool get isWorkerApproved {
    final s = workerApprovalStatus.trim().toLowerCase();
    return s == 'approved' || s == 'verified';
  }

  static bool get isAccountSuspended {
    final s = accountStatus.trim().toLowerCase();
    return const ['suspended', 'deleted', 'blocked', 'inactive', 'disabled'].contains(s);
  }

  static bool get canAccessWorkerPortal =>
      isWorker && isWorkerProfileComplete && isWorkerApproved && !isAccountSuspended;

  static String get firstName {
    for (final part in name.trim().split(RegExp(r'\s+'))) {
      if (part.isNotEmpty) return part;
    }
    return 'there';
  }

  static String get initials {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'K';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts[0].substring(0, 1) + parts[1].substring(0, 1)).toUpperCase();
  }

  static void signIn({
    required String email,
    String? name,
    String? role,
  }) {
    final mail = email.trim();
    final sameUser = mail.isNotEmpty && mail == UserSession.email;

    UserSession.email = mail;

    if (name != null && name.trim().isNotEmpty) {
      UserSession.name = name.trim();
    } else if (!sameUser || UserSession.name.trim().isEmpty) {
      UserSession.name = nameFromEmail(mail);
    }

    if (role != null && role != 'admin') {
      UserSession.role = role;
    } else if (!sameUser) {
      UserSession.role = 'client';
    }
  }

  static void signUp({
    required String name,
    required String email,
  }) {
    UserSession.name = name.trim();
    UserSession.email = email.trim();
    UserSession.role = 'client';
  }

  static void saveProfile({
    String? name,
    String? city,
    String? bio,
    Set<String>? skills,
    String? workPreference,
    String? role,
    String? profileImageUrl,
    String? experience,
    String? hourlyRate,
    Set<String>? serviceCategories,
    List<Map<String, String>>? portfolioItems,
    List<Map<String, String>>? verificationDocs,
    bool? isOnline,
    Map<String, dynamic>? availability,
    double? lat,
    double? lng,
  }) {
    if (name != null && name.trim().isNotEmpty) {
      UserSession.name = name.trim();
    }
    if (city != null) UserSession.city = city.trim();
    if (bio != null) UserSession.bio = bio.trim();
    if (skills != null) {
      UserSession.skills
        ..clear()
        ..addAll(skills);
    }
    if (workPreference != null) UserSession.workPreference = workPreference;
    // Never allow a client-side flow to elevate to admin.
    if (role != null && role != 'admin') UserSession.role = role;
    if (profileImageUrl != null) UserSession.profileImageUrl = profileImageUrl.trim();
    if (experience != null) UserSession.experience = experience.trim();
    if (hourlyRate != null) UserSession.hourlyRate = hourlyRate.trim();
    if (serviceCategories != null) {
      UserSession.serviceCategories
        ..clear()
        ..addAll(serviceCategories);
    }
    if (portfolioItems != null) {
      UserSession.portfolioItems
        ..clear()
        ..addAll(portfolioItems.map((e) => Map<String, String>.from(e)));
    }
    if (verificationDocs != null) {
      UserSession.verificationDocs
        ..clear()
        ..addAll(verificationDocs.map((e) => Map<String, String>.from(e)));
    }
    if (isOnline != null) UserSession.isOnline = isOnline;
    if (availability != null) {
      UserSession.availability = Map<String, dynamic>.from(availability);
    }
    if (lat != null) UserSession.lat = lat;
    if (lng != null) UserSession.lng = lng;
  }

  /// Sets admin state from a trusted Firebase ID token claim check.
  static void setAdminClaim(bool value) {
    isAdmin = value;
    if (value) {
      role = 'admin';
    } else if (role == 'admin') {
      role = 'client';
    }
  }

  static void clear() {
    UserSession.name = '';
    UserSession.email = '';
    UserSession.role = 'client';
    UserSession.city = '';
    UserSession.bio = '';
    UserSession.workPreference = 'Both';
    UserSession.skills.clear();
    UserSession.profileImageUrl = '';
    UserSession.experience = '';
    UserSession.hourlyRate = '';
    UserSession.serviceCategories.clear();
    UserSession.portfolioItems.clear();
    UserSession.verificationDocs.clear();
    UserSession.isOnline = true;
    UserSession.availability = {
      'days': <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'],
      'startTime': '09:00',
      'endTime': '18:00',
      'note': '',
    };
    UserSession.lat = null;
    UserSession.lng = null;
    UserSession.isAdmin = false;
    UserSession.accountStatus = 'active';
    UserSession.accountStatusReason = '';
    UserSession.workerApprovalStatus = 'not_requested';
    UserSession.workerApprovalReason = '';
  }

  static String nameFromEmail(String email) {
    final local = email.split('@').first;
    final parts = local
        .split(RegExp(r'[._\-+0-9]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'User';
    return parts.map((p) => p.substring(0, 1).toUpperCase() + p.substring(1)).join(' ');
  }
}
