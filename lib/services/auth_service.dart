import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart' hide FirebaseService;
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import '../models/app_user.dart';
import 'firebase_service.dart';

/// Service gérant l'authentification des utilisateurs de l'application via le SDK officiel Firebase Auth.
class AuthService {
  static const String googleWebClientId =
      '278248091968-9gm90d90ec9426c1979j3nqrrlf68se4.apps.googleusercontent.com';

  static Future<void>? _googleInitFuture;

  final FirebaseService _firebaseService = FirebaseService();
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebasePerformance _performance = FirebasePerformance.instance;

  /// Initialise [GoogleSignIn.instance] (obligatoire en v7) de manière idempotente.
  Future<void> initGoogleSignIn() {
    _googleInitFuture ??= GoogleSignIn.instance.initialize(
      clientId: kIsWeb ? googleWebClientId : null,
      serverClientId: kIsWeb ? null : googleWebClientId,
    );
    return _googleInitFuture!;
  }

  /// Flux d'événements d'authentification Google (utilisé notamment par le bouton Web GIS et One Tap).
  Stream<GoogleSignInAuthenticationEvent> get googleAuthEvents =>
      GoogleSignIn.instance.authenticationEvents;

  /// Indique si la plateforme supporte l'appel direct à `authenticate()` (Android/iOS).
  bool get supportsDirectGoogleAuthenticate =>
      GoogleSignIn.instance.supportsAuthenticate();

  /// Déclenche l'authentification légère / One Tap (notamment sur Web).
  Future<void> attemptGoogleLightweightSignIn() async {
    await initGoogleSignIn();
    await GoogleSignIn.instance.attemptLightweightAuthentication();
  }

  /// Flux unifié émettant l'utilisateur actuellement connecté ([AppUser]).
  /// Enrichit les données de base (Firebase Auth) avec les métadonnées de Firestore.
  /// Retourne `null` si le document `users/{uid}` n'existe pas (compte non autorisé).
  Stream<AppUser?> get user {
    return _auth.authStateChanges().asyncMap((user) async {
      if (user != null) {
        final userDoc = await _firebaseService.getUserDocument(user.uid);
        if (userDoc == null) {
          return null;
        }
        return AppUser(
          id: user.uid,
          email: user.email,
          displayName: userDoc['displayName'] ?? user.displayName,
          mustChangePassword: userDoc['mustChangePassword'] ?? false,
        );
      }
      return null;
    });
  }

  /// Récupère l'utilisateur actuel de manière synchrone (données minimales).
  AppUser? get currentUser {
    final user = _auth.currentUser;
    if (user != null) {
      return AppUser(id: user.uid, email: user.email, displayName: user.displayName);
    }
    return null;
  }

  /// Connecte un utilisateur via email/mot de passe.
  Future<void> signInWithEmail(String email, String password) async {
    final trace = _performance.newTrace('auth_sign_in');
    await trace.start();
    try {
      await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      trace.putAttribute('status', 'success');
    } catch (e) {
      trace.putAttribute('status', 'error');
      rethrow;
    } finally {
      await trace.stop();
    }
  }

  /// Connecte un utilisateur via Google sur les plateformes mobiles (Android / iOS).
  /// Retourne `true` si la connexion a réussi, `false` si annulée par l'utilisateur.
  Future<bool> signInWithGoogle() async {
    await initGoogleSignIn();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      await signInWithGoogleAccount(account);
      return true;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return false;
      }
      rethrow;
    }
  }

  /// Finalise la connexion Firebase à partir d'un compte [GoogleSignInAccount] (Web & Mobile).
  /// Vérifie que le compte correspond à un utilisateur autorisé dans `users/{uid}`.
  Future<void> signInWithGoogleAccount(GoogleSignInAccount account) async {
    final trace = _performance.newTrace('auth_google_sign_in');
    await trace.start();
    try {
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw Exception("Jeton d'authentification Google manquant.");
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCredential = await _auth.signInWithCredential(credential);
      final uid = userCredential.user?.uid;

      final userDoc =
          uid != null ? await _firebaseService.getUserDocument(uid) : null;
      if (userDoc == null) {
        await signOut();
        throw Exception(
          "Accès refusé : ce compte Google n'est pas autorisé à accéder à l'application.",
        );
      }

      trace.putAttribute('status', 'success');
    } catch (e) {
      trace.putAttribute('status', 'error');
      rethrow;
    } finally {
      await trace.stop();
    }
  }

  /// Déconnecte l'utilisateur actuel (Firebase + session Google Sign-In).
  Future<void> signOut() async {
    await _auth.signOut();
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Ignore si GoogleSignIn n'a pas encore été initialisé.
    }
  }

  /// Envoie un email de réinitialisation de mot de passe.
  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  /// Inscrit un nouvel utilisateur sans déconnecter l'administrateur actuel.
  Future<void> registerUser(String email, String name, String password) async {
    final trace = _performance.newTrace('auth_register_user');
    await trace.start();
    try {
      // Création via une instance secondaire pour ne pas perdre la session admin
      FirebaseApp tempApp = await Firebase.initializeApp(
        name: 'TempApp-${DateTime.now().millisecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      String uid;
      try {
        final credential = await FirebaseAuth.instanceFor(app: tempApp)
            .createUserWithEmailAndPassword(email: email, password: password);
        uid = credential.user!.uid;
        await credential.user?.updateDisplayName(name);
      } finally {
        await tempApp.delete();
      }
      
      // Initialisation du document utilisateur dans Firestore
      await _firebaseService.createUserDocument(uid, email, name, true); // true pour forcer le changement au 1er login
      trace.putAttribute('status', 'success');
    } catch (e) {
      trace.putAttribute('status', 'error');
      rethrow;
    } finally {
      await trace.stop();
    }
  }

  /// Met à jour le mot de passe de l'utilisateur actuel et lève le flag [mustChangePassword].
  Future<void> updatePassword(String newPassword) async {
    await _auth.currentUser?.updatePassword(newPassword);
    
    final uid = currentUser?.id;
    if (uid != null) {
      await _firebaseService.updateUserPasswordFlag(uid, false);
    }
  }
}
