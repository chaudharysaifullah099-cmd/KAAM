import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart'
    show debugPrint, kDebugMode, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

/// Google "Web application" OAuth client ID (OAuth 2.0 Client ID of type
/// `Web application` in Google Cloud Console / Firebase `google-services.json`
/// `client_type: 3`).
///
/// On Android, `google_sign_in` 7.x requires this as `serverClientId` so the
/// ID token it returns can be verified by Firebase Auth. This value must match
/// a real client registered for project `kaam-efa04`; it is NOT a secret.
const String googleWebClientId =
    '744560311694-ekpmk3vml79s58i65jn89hk2b94vb02l.apps.googleusercontent.com';

/// Logs technical details in debug builds only. Never logs secrets.
void authDebugLog(String message) {
  if (kDebugMode) {
    debugPrint('[KAAM Auth] $message');
  }
}

class AuthUser {
  const AuthUser({
    required this.email,
    this.displayName,
    this.uid,
    this.isNewUser = false,
  });

  final String email;
  final String? displayName;
  final String? uid;
  final bool isNewUser;
}

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code = 'unknown', this.canceled = false});

  final String message;
  final String code;

  /// True when the user simply dismissed the Google account picker. Callers
  /// should reset their loading state without showing a scary error.
  final bool canceled;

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

  /// Returns true only when the signed-in Firebase user has the trusted
  /// `admin` custom claim. This is the authoritative client-side check;
  /// Firestore/Cloud Function rules must still enforce admin access server-side.
  Future<bool> isCurrentUserAdmin();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuth get _auth => FirebaseAuth.instance;

  bool _googleInitialized = false;
  String? _googleInitError;

  /// Ensures `GoogleSignIn.instance.initialize()` is called exactly once and
  /// fully completes before any other Google Sign-In call. Concurrent callers
  /// share the same future.
  Future<void>? _googleInitFuture;

  @override
  Future<void> initialize() => _ensureGoogleInitialized();

  Future<void> _ensureGoogleInitialized() {
    // Web uses FirebaseAuth popup/redirect flow; the google_sign_in plugin's
    // web implementation (v7) requires a Web clientId/meta-tag and does not
    // support authenticate(), so we skip plugin initialization on Web.
    if (kIsWeb) return Future<void>.value();
    if (_googleInitialized) return Future<void>.value();
    return _googleInitFuture ??= _initializeGoogle();
  }

  Future<void> _initializeGoogle() async {
    try {
      await GoogleSignIn.instance.initialize(
        serverClientId: googleWebClientId,
      );
      _googleInitialized = true;
      _googleInitError = null;
    } on GoogleSignInException catch (e, stack) {
      _googleInitialized = false;
      _googleInitError = googleSignInMessage(e);
      authDebugLog('GoogleSignIn.initialize failed: ${e.code} ${e.description}\n$stack');
    } catch (e, stack) {
      // Do NOT swallow the real cause. Keep a friendly message for the UI but
      // remember technical detail for debug logs. `_googleInitFuture` is reset
      // below so a later attempt can retry.
      _googleInitialized = false;
      _googleInitError = googleInitMessage(e);
      authDebugLog('GoogleSignIn.initialize failed: $e\n$stack');
    } finally {
      // Allow retry after a failed init; a successful init stays latched.
      if (!_googleInitialized) _googleInitFuture = null;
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
    } on FirebaseAuthException catch (e, stack) {
      authDebugLog('signInWithEmailAndPassword failed: ${e.code} ${e.message}\n$stack');
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e, stack) {
      authDebugLog('signInWithEmailAndPassword failed: $e\n$stack');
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
      // Firebase Auth returns the existing user or creates exactly one new
      // user for a given email; it never creates duplicates.
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final name = displayName?.trim();
      if (name != null && name.isNotEmpty) {
        try {
          await credential.user?.updateDisplayName(name);
        } catch (e) {
          authDebugLog('Could not update Firebase display name: $e');
        }
      }
      return _authUserFrom(credential);
    } on FirebaseAuthException catch (e, stack) {
      authDebugLog('registerWithEmailAndPassword failed: ${e.code} ${e.message}\n$stack');
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e, stack) {
      authDebugLog('registerWithEmailAndPassword failed: $e\n$stack');
      throw AuthFailure(friendlyAuthMessage(e));
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e, stack) {
      authDebugLog('sendPasswordResetEmail failed: ${e.code} ${e.message}\n$stack');
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e, stack) {
      authDebugLog('sendPasswordResetEmail failed: $e\n$stack');
      throw AuthFailure(friendlyAuthMessage(e));
    }
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    if (kIsWeb) {
      return _signInWithGoogleWeb();
    }
    return _signInWithGoogleMobile();
  }

  Future<AuthUser> _signInWithGoogleWeb() async {
    try {
      final provider = GoogleAuthProvider();
      // Firebase Auth web popup flow. This uses the Firebase Web app/OAuth
      // configuration (authDomain/authorized domains/provider) rather than the
      // mobile google_sign_in plugin flow.
      final userCredential = await _auth.signInWithPopup(provider);

      final user = userCredential.user;
      if (user == null) {
        throw const AuthFailure(
          'Google sign-in failed. Please try again.',
          code: 'missing-user',
        );
      }

      authDebugLog(
        'Google web sign-in succeeded; isNewUser=${userCredential.additionalUserInfo?.isNewUser}',
      );
      return _authUserFrom(userCredential);
    } on AuthFailure {
      rethrow;
    } on FirebaseAuthException catch (e, stack) {
      authDebugLog('Web Google sign-in failed: ${e.code} ${e.message}\n$stack');
      throw AuthFailure(
        firebaseAuthMessage(e),
        code: e.code,
        canceled: e.code == 'popup-closed-by-user' ||
            e.code == 'cancelled-popup-request',
      );
    } catch (e, stack) {
      authDebugLog('Web Google sign-in failed: $e\n$stack');
      throw AuthFailure(friendlyAuthMessage(e));
    }
  }

  Future<AuthUser> _signInWithGoogleMobile() async {
    // google_sign_in 7.x: `GoogleSignIn.instance.initialize()` must complete
    // exactly once before `authenticate()`. Retry if a previous attempt failed.
    await _ensureGoogleInitialized();

    if (_googleInitError != null && !_googleInitialized) {
      throw AuthFailure(
        _googleInitError ?? googleConfigurationMessage,
        code: 'google-initialization',
      );
    }

    if (!GoogleSignIn.instance.supportsAuthenticate()) {
      throw const AuthFailure(
        'Google Sign-In is not available on this platform.',
        code: 'unsupported',
      );
    }

    try {
      // Opens the Google account selection UI. Throws GoogleSignInException
      // (e.g. canceled) on cancellation or failure; never returns null.
      final account = await GoogleSignIn.instance.authenticate();

      // Authentication token. In google_sign_in 7.x the access token moved to
      // `account.authorizationClient`; Firebase only needs the ID token.
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(
          'Google sign-in failed: no ID token returned. Please try again.',
          code: 'missing-id-token',
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      // Firebase Auth returns the existing Firebase user for this Google
      // account, or creates exactly one new Firebase user. No duplicates.
      final userCredential = await _auth.signInWithCredential(credential);

      final user = userCredential.user;
      if (user == null) {
        throw const AuthFailure(
          'Google sign-in failed. Please try again.',
          code: 'missing-user',
        );
      }

      authDebugLog(
        'Google sign-in succeeded; isNewUser=${userCredential.additionalUserInfo?.isNewUser}',
      );
      return _authUserFrom(userCredential);
    } on AuthFailure {
      rethrow;
    } on GoogleSignInException catch (e, stack) {
      authDebugLog('GoogleSignIn.authenticate failed: ${e.code} ${e.description}\n$stack');
      throw AuthFailure(
        googleSignInMessage(e),
        code: e.code.name,
        canceled: e.code == GoogleSignInExceptionCode.canceled ||
            e.code == GoogleSignInExceptionCode.interrupted,
      );
    } on FirebaseAuthException catch (e, stack) {
      authDebugLog('signInWithCredential failed: ${e.code} ${e.message}\n$stack');
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e, stack) {
      authDebugLog('Google sign-in failed: $e\n$stack');
      throw AuthFailure(friendlyAuthMessage(e));
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } on FirebaseAuthException catch (e, stack) {
      authDebugLog('signOut failed: ${e.code} ${e.message}\n$stack');
      throw AuthFailure(firebaseAuthMessage(e), code: e.code);
    } catch (e, stack) {
      authDebugLog('signOut failed: $e\n$stack');
      throw AuthFailure(friendlyAuthMessage(e));
    }

    if (_googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (e) {
        authDebugLog('Could not sign out of Google: $e');
      }
    }
  }

  @override
  Future<bool> isCurrentUserAdmin() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      // Force refresh so a newly provisioned/revoked admin claim is picked up.
      final token = await user.getIdTokenResult(true);
      final claims = token.claims;
      return claims?['admin'] == true || claims?['role'] == 'admin';
    } catch (e, stack) {
      authDebugLog('isCurrentUserAdmin failed: $e\n$stack');
      return false;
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
      uid: user.uid,
      isNewUser: credential.additionalUserInfo?.isNewUser ?? false,
    );
  }
}

const String googleConfigurationMessage =
    'Google Sign-In is not configured correctly. Please check the app\'s '
    'Firebase/Google Cloud OAuth settings.';

/// Converts any error from `GoogleSignIn.instance.initialize()` into a clear,
/// user-friendly message. Never returns a bare "Something went wrong."
String googleInitMessage(Object error) {
  if (error is GoogleSignInException) return googleSignInMessage(error);
  if (error is FirebaseAuthException) return firebaseAuthMessage(error);
  final text = error.toString();
  if (_looksLikeNetworkError(text)) {
    return 'No internet connection. Please check your network and try again.';
  }
  return googleConfigurationMessage;
}

String friendlyAuthMessage(Object error) {
  if (error is AuthFailure) return error.message;
  if (error is FirebaseAuthException) return firebaseAuthMessage(error);
  if (error is GoogleSignInException) return googleSignInMessage(error);
  final text = error.toString();
  if (_looksLikeNetworkError(text)) {
    return 'No internet connection. Please check your network and try again.';
  }
  // Requirement: never surface ONLY a bare "Something went wrong."
  return 'Authentication failed. Please try again.';
}

bool _looksLikeNetworkError(String text) {
  final t = text.toLowerCase();
  return t.contains('network') ||
      t.contains('socket') ||
      t.contains('timeout') ||
      t.contains('timed out') ||
      t.contains('failed to connect') ||
      t.contains('connection') ||
      t.contains('unavailable') ||
      t.contains('network-request-failed');
}

String firebaseAuthMessage(FirebaseAuthException error) {
  switch (error.code) {
    case 'email-already-in-use':
      return 'An account already exists with this email.';
    case 'invalid-email':
      return 'Enter a valid email address.';
    case 'operation-not-allowed':
      return 'This sign-in method is not enabled. Contact support.';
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
      return 'No internet connection. Please check your network and try again.';
    case 'expired-action-code':
      return 'This reset link has expired. Please request a new one.';
    case 'invalid-action-code':
      return 'This reset link is invalid. Please request a new one.';
    case 'account-exists-with-different-credential':
      return 'An account already exists with this email using a different '
          'sign-in method.';
    case 'credential-already-in-use':
      return 'This sign-in is already linked to another account.';
    case 'provider-already-linked':
      return 'This sign-in method is already linked.';
    case 'invalid-verification-code':
      return 'The verification code is invalid. Please try again.';
    case 'session-expired':
      return 'Your session expired. Please try again.';
    case 'requires-recent-login':
      return 'Please sign in again to complete this action.';
    case 'popup-closed-by-user':
      return 'Google sign-in was cancelled.';
    case 'cancelled-popup-request':
      return 'Google sign-in was interrupted. Please try again.';
    case 'popup-blocked':
      return 'Google sign-in popup was blocked by the browser. Allow popups for this site and try again.';
    case 'unauthorized-domain':
      return 'This domain is not authorized for Google sign-in. Please check Firebase Authentication authorized domains.';
    case 'web-context-cancelled':
      return 'Google sign-in was cancelled. Please try again.';
    case 'operation-not-supported-in-this-environment':
      return 'Google sign-in is not supported in this browser environment.';
    default:
      return error.message ?? 'Authentication failed. Please try again.';
  }
}

String googleSignInMessage(GoogleSignInException error) {
  switch (error.code) {
    case GoogleSignInExceptionCode.canceled:
      return 'Google sign-in was cancelled.';
    case GoogleSignInExceptionCode.interrupted:
      return 'Google sign-in was interrupted. Please try again.';
    case GoogleSignInExceptionCode.uiUnavailable:
      return 'Google sign-in screen could not be opened. Please try again.';
    case GoogleSignInExceptionCode.clientConfigurationError:
    case GoogleSignInExceptionCode.providerConfigurationError:
      final d = error.description?.trim();
      if (d != null && d.isNotEmpty) {
        return '$googleConfigurationMessage ($d)';
      }
      return googleConfigurationMessage;
    case GoogleSignInExceptionCode.userMismatch:
      return 'Sign in with the Google account used for this app.';
    case GoogleSignInExceptionCode.unknownError:
      final d = error.description?.trim();
      if (d != null && d.isNotEmpty) return d;
      return 'Google sign-in failed. Please try again.';
  }
}
