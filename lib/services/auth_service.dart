import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthService extends ChangeNotifier {
  AuthService({FirebaseAuth? firebaseAuth, GoogleSignIn? googleSignIn})
    : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
      _googleSignIn = googleSignIn ?? GoogleSignIn.instance {
    _currentUser = _firebaseAuth.currentUser;
    _authSubscription = _firebaseAuth.authStateChanges().listen(
      (user) {
        _currentUser = user;
        notifyListeners();
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Firebase auth state stream failed: $error');
      },
    );
  }

  final FirebaseAuth _firebaseAuth;
  final GoogleSignIn _googleSignIn;
  late final StreamSubscription<User?> _authSubscription;
  User? _currentUser;
  Future<void>? _googleInitialization;

  User? get currentUser => _currentUser;
  Stream<User?> get authStateChanges => _firebaseAuth.authStateChanges();

  Future<UserCredential?> signInWithGoogle() async {
    await (_googleInitialization ??= _googleSignIn.initialize());

    try {
      final googleUser = await _googleSignIn.authenticate();
      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw StateError(
          'Google tidak mengembalikan ID token. Periksa konfigurasi OAuth '
          'web client dan Google Services untuk Android.',
        );
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      return await _firebaseAuth.signInWithCredential(credential);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  Future<void> signOut() async {
    await (_googleInitialization ??= _googleSignIn.initialize());
    await _googleSignIn.signOut();
    await _firebaseAuth.signOut();
  }

  @override
  void dispose() {
    unawaited(_authSubscription.cancel());
    super.dispose();
  }
}
