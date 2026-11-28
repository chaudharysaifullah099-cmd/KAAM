import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:google_sign_in/google_sign_in.dart';

const String googleWebClientId =
    '744560311694-ekpmk3vml79s58i65jn89hk2b94vb02l.apps.googleusercontent.com';

class AuthUser {
  const AuthUser({
    required this.email,
    this.displayName,
    this.isNewUser = false,
  });

  final String email;
  final String? displayName;
  final bool isNewUser;
}

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code = 'unknown'});

  final String message;
  final String code;

  @override
  String toString() => message;
}

abstract class AuthService {
  static AuthService instance = FirebaseAuthService();

  Future<void> initialize();

  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  Future<AuthUser> registerWithEmailAndPassword({
    required String email,
    required String password,
    String? displayName,
  });

  Future<void> sendPasswordResetEmail(String email);

  Future<AuthUser> signInWithGoogle();

  Future<void> signOut();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuth get _auth => FirebaseAuth.instance;

  bool _googleInitialized = false;
  String? _googleInitError;

  @override
  Future<void> initialize() async {
    if (_googleInitialized) return;

    try {
      await GoogleSignIn.instance.initialize(
        serverClientId: googleWebClientId,
      );
      _googleInitialized = true;
      _googleInitError = null;
    } on GoogleSignInException catch (e) {
      _googleInitError = googleSignInMessage(e);
    } catch (e) {
      _googleInitError = friendlyAuthMessage(e);
    }
  }

  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return _authUserFrom(credential);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e) {
      throw AuthFailure(friendlyAuthMessage(e));
    }
  }

  @override
  Future<AuthUser> registerWithEmailAndPassword({
    required String email,
    required String password,
    String? displayName,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final name = displayName?.trim();
      if (name != null && name.isNotEmpty) {
        try {
          await credential.user?.updateDisplayName(name);
        } catch (e) {
          debugPrint('Could not update Firebase display name: $e');
        }
      }
      return _authUserFrom(credential);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e) {
      throw AuthFailure(friendlyAuthMessage(e));
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e) {
      throw AuthFailure(friendlyAuthMessage(e));
    }
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    if (_googleInitError != null) {
      throw AuthFailure(_googleInitError!, code: 'google-initialization');
    }

    if (!_googleInitialized) {
      await initialize();
      if (_googleInitError != null) {
        throw AuthFailure(_googleInitError!, code: 'google-initialization');
      }
    }

    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw const AuthFailure(
        'Google Sign-In is not available on this platform.',
        code: 'unsupported',
      );
    }

    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(
          'Google sign-in failed. Please try again.',
          code: 'missing-id-token',
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCredential = await _auth.signInWithCredential(credential);
      return _authUserFrom(userCredential);
    } on AuthFailure {
      rethrow;
    } on GoogleSignInException catch (e) {
      throw AuthFailure(googleSignInMessage(e), code: e.code.name);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e) {
      throw AuthFailure(friendlyAuthMessage(e));
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e) {
      throw AuthFailure(friendlyAuthMessage(e));
    }

    if (_googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (e) {
        debugPrint('Could not sign out of Google: $e');
      }
    }
  }

  AuthUser _authUserFrom(UserCredential credential) {
    final user = credential.user;
    if (user == null) {
      throw const AuthFailure(
        'Sign-in failed. Please try again.',
        code: 'missing-user',
      );
    }

    return AuthUser(
      email: user.email ?? '',
      displayName: user.displayName,
      isNewUser: credential.additionalUserInfo?.isNewUser ?? false,
    );
  }
}

String friendlyAuthMessage(Object error) {
  if (error is AuthFailure) return error.message;
  if (error is FirebaseAuthException) return firebaseAuthMessage(error);
  if (error is GoogleSignInException) return googleSignInMessage(error);
  return 'Something went wrong. Please try again.';
}

String firebaseAuthMessage(FirebaseAuthException error) {
  switch (error.code) {
    case 'email-already-in-use':
      return 'An account already exists with this email.';
    case 'invalid-email':
      return 'Enter a valid email address.';
    case 'operation-not-allowed':
      return 'Email/password sign-in is not enabled. Contact support.';
    case 'weak-password':
      return 'Password is too weak. Use at least 6 characters.';
    case 'user-not-found':
      return 'No account found for this email.';
    case 'wrong-password':
      return 'Incorrect password.';
    case 'invalid-credential':
      return 'Incorrect email or password.';
    case 'user-disabled':
      return 'This account has been disabled.';
    case 'too-many-requests':
      return 'Too many attempts. Please try again later.';
    case 'network-request-failed':
      return 'No internet connection. Please try again.';
    case 'expired-action-code':
      return 'This reset link has expired. Please request a new one.';
    case 'invalid-action-code':
      return 'This reset link is invalid. Please request a new one.';
    default:
      return error.message ?? 'Authentication failed. Please try again.';
  }
}

String googleSignInMessage(GoogleSignInException error) {
  switch (error.code) {
    case GoogleSignInExceptionCode.canceled:
    case GoogleSignInExceptionCode.interrupted:
    case GoogleSignInExceptionCode.uiUnavailable:
      return 'Google sign-in was cancelled.';
    case GoogleSignInExceptionCode.clientConfigurationError:
    case GoogleSignInExceptionCode.providerConfigurationError:
      return 'Google Sign-In is not configured correctly. Contact support.';
    case GoogleSignInExceptionCode.userMismatch:
      return 'Sign in with the Google account used for this app.';
    case GoogleSignInExceptionCode.unknownError:
      return error.description ?? 'Google sign-in failed. Please try again.';
  }
}
