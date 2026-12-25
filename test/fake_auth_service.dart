import 'package:kaam/auth/auth_service.dart';
import 'package:kaam/auth/session.dart';

class FakeAuthService implements AuthService {
  AuthFailure? failure;

  @override
  Future<void> initialize() async {}

  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    _throwIfNeeded();
    return AuthUser(
      email: email,
      displayName: UserSession.nameFromEmail(email),
    );
  }

  @override
  Future<AuthUser> registerWithEmailAndPassword({
    required String email,
    required String password,
    String? displayName,
  }) async {
    _throwIfNeeded();
    return AuthUser(
      email: email,
      displayName: displayName ?? UserSession.nameFromEmail(email),
      isNewUser: true,
    );
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    _throwIfNeeded();
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    _throwIfNeeded();
    return const AuthUser(
      email: 'google.user@example.com',
      displayName: 'Google User',
      isNewUser: true,
    );
  }

  @override
  Future<void> signOut() async {
    _throwIfNeeded();
  }

  @override
  Future<bool> isCurrentUserAdmin() async => false;

  void _throwIfNeeded() {
    final failure = this.failure;
    if (failure != null) throw failure;
  }
}
