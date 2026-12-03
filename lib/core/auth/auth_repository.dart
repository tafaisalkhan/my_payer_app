import 'dart:async';
import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:mynamaz_scheduler/core/config/app_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthRepository {
  AuthRepository._();

  static final AuthRepository instance = AuthRepository._();

  bool _googleInitialized = false;

  SupabaseClient? get _client =>
      AppConfig.hasSupabaseConfig ? Supabase.instance.client : null;

  User? get currentUser => _client?.auth.currentUser;
  bool get isConfigured => AppConfig.hasGoogleConfig;

  Stream<User?> authStateChanges() async* {
    final client = _client;
    if (client == null) {
      yield null;
      return;
    }
    yield client.auth.currentUser;
    yield* client.auth.onAuthStateChange.map((event) => event.session?.user);
  }

  Future<User> signInWithGoogle() async {
    final client = _client;
    if (client == null || !AppConfig.hasGoogleConfig) {
      throw const AuthException(
        'Google sign-in is not configured for this build.',
      );
    }

    final google = GoogleSignIn.instance;
    if (!_googleInitialized) {
      await google.initialize(
        serverClientId: AppConfig.googleWebClientId,
        clientId: Platform.isIOS && AppConfig.googleIosClientId.isNotEmpty
            ? AppConfig.googleIosClientId
            : null,
      );
      _googleInitialized = true;
    }

    final account = await google.authenticate();
    const scopes = ['email', 'profile'];
    final authorization =
        await account.authorizationClient.authorizationForScopes(scopes) ??
            await account.authorizationClient.authorizeScopes(scopes);
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AuthException('Google did not return an ID token.');
    }

    final response = await client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
      accessToken: authorization.accessToken,
    );
    final user = response.user;
    if (user == null) {
      throw const AuthException('Supabase did not create a user session.');
    }
    return user;
  }

  Future<void> signOut() async {
    final client = _client;
    if (client == null) return;
    await client.auth.signOut();
    if (_googleInitialized) await GoogleSignIn.instance.signOut();
  }
}
