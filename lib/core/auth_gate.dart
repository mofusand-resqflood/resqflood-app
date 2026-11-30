import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/resident/auth/sign_up_screen.dart';
import '../features/resident/auth/welcome_screen.dart';
import '../features/resident/resident_shell.dart';
import '../features/responder/auth/biometric_unlock_screen.dart';
import '../features/responder/responder_shell.dart';
import '../services/biometric_service.dart';
import '../services/auth_role_cache.dart';
import '../services/auth_profile_creation_gate.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _cachedUserId;
  Future<Map<String, dynamic>?>? _cachedProfile;

  late final StreamSubscription<AuthState> _authSubscription;
  late final StreamSubscription<void> _profileCreatedSubscription;
  String? _observedUserId;
  int _profileGeneration = 0;

  @override
  void initState() {
    super.initState();

    final auth = Supabase.instance.client.auth;
    _observedUserId = auth.currentUser?.id;

    _authSubscription = auth.onAuthStateChange.listen(_handleAuthStateChange);

    _profileCreatedSubscription = AuthProfileCreationGate.profileCreated.listen(
      (_) {
        if (!mounted || Supabase.instance.client.auth.currentUser == null) {
          return;
        }

        setState(_invalidateProfileCache);
      },
    );
  }

  void _handleAuthStateChange(AuthState state) {
    final nextUserId = state.session?.user.id;
    final previousUserId = _observedUserId;

    if (previousUserId == nextUserId) return;

    _observedUserId = nextUserId;
    _invalidateProfileCache();

    // Clear the previous user's persistent role after sign-out
    // or when switching to another account.
    if (previousUserId != null) {
      unawaited(AuthRoleCache.clear(previousUserId));
    }

    if (mounted) {
      setState(() {});
    }
  }

  void _invalidateProfileCache() {
    _profileGeneration++;
    _cachedUserId = null;
    _cachedProfile = null;
  }

  bool _isCurrentRequest(String userId, int generation) {
    return generation == _profileGeneration &&
        Supabase.instance.client.auth.currentUser?.id == userId;
  }

  Future<Map<String, dynamic>?> _profileFor(String userId) {
    if (_cachedUserId != userId || _cachedProfile == null) {
      _cachedUserId = userId;
      final generation = _profileGeneration;
      _cachedProfile = _loadProfile(userId, generation);
    }

    return _cachedProfile!;
  }

  Future<Map<String, dynamic>?> _loadProfile(
    String userId,
    int generation,
  ) async {
    // Wait until signup finishes creating the resident profile.
    await AuthProfileCreationGate.waitForCompletion();

    if (!_isCurrentRequest(userId, generation)) {
      return null;
    }
    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        final profile = await Supabase.instance.client
            .from('profiles')
            .select('role')
            .eq('id', userId)
            .maybeSingle();

        if (!_isCurrentRequest(userId, generation)) {
          return null;
        }

        if (profile != null) {
          final role = profile['role'] as String? ?? 'resident';

          await AuthRoleCache.save(userId, role);

          if (!_isCurrentRequest(userId, generation)) {
            await AuthRoleCache.clear(userId);
            return null;
          }
          return profile;
        }

        // Allow time for a newly created profile to become available.
        if (attempt < 2) {
          await Future<void>.delayed(const Duration(milliseconds: 700));
        }
      }

      return null;
    } catch (_) {
      if (!_isCurrentRequest(userId, generation)) {
        return null;
      }

      // Use the cached role only when the profile query fails.
      final cachedRole = await AuthRoleCache.read(userId);

      if (!_isCurrentRequest(userId, generation)) {
        return null;
      }

      if (cachedRole != null) {
        return <String, dynamic>{'role': cachedRole};
      }

      rethrow;
    }
  }

  void _retryProfile() {
    setState(_invalidateProfileCache);
  }

  Future<void> _signOut() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;

    if (userId != null) {
      await AuthRoleCache.clear(userId);
    }

    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    _profileCreatedSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;

    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _SplashScreen();
        }

        final session = snapshot.data?.session ?? auth.currentSession;

        if (session == null) {
          return FutureBuilder<bool>(
            future: BiometricService().canUnlockWithBiometrics(),
            builder: (context, bioSnapshot) {
              if (bioSnapshot.connectionState == ConnectionState.waiting) {
                return const _SplashScreen();
              }
              if (bioSnapshot.data == true) {
                return const BiometricUnlockScreen();
              }
              return const WelcomeScreen();
            },
          );
        }

        return FutureBuilder<Map<String, dynamic>?>(
          key: ValueKey('${session.user.id}-$_profileGeneration'),
          future: _profileFor(session.user.id),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.connectionState == ConnectionState.waiting) {
              return const _SplashScreen();
            }

            if (profileSnapshot.hasError) {
              return _AuthErrorScreen(
                onRetry: _retryProfile,
                onSignOut: _signOut,
              );
            }

            final profile = profileSnapshot.data;

            if (profile == null) {
              return NoProfileScreen(
                phone: session.user.phone ?? '',
                onRetry: _retryProfile,
                onUseAnotherNumber: _signOut,
              );
            }

            final role = profile['role'] as String? ?? 'resident';

            switch (role) {
              case 'first_responder':
                return const ResponderShell();
              case 'shelter_manager':
                return _RolePlaceholder(role: role, onSignOut: _signOut);
              default:
                return const ResidentShell();
            }
          },
        );
      },
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class _AuthErrorScreen extends StatelessWidget {
  const _AuthErrorScreen({required this.onRetry, required this.onSignOut});

  final VoidCallback onRetry;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 56),
              const SizedBox(height: 16),
              const Text(
                'We could not load your profile. Check your connection and try again.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
              TextButton(onPressed: onSignOut, child: const Text('Sign out')),
            ],
          ),
        ),
      ),
    );
  }
}

class NoProfileScreen extends StatelessWidget {
  const NoProfileScreen({
    super.key,
    required this.phone,
    required this.onRetry,
    required this.onUseAnotherNumber,
  });

  final String phone;
  final VoidCallback onRetry;
  final Future<void> Function() onUseAnotherNumber;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('No account found')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.person_search, size: 64),
            const SizedBox(height: 24),
            Text(
              phone.isEmpty
                  ? 'This phone number is not registered yet.'
                  : 'No account found for $phone.',
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            const Text(
              'Create an account to start using ResQFlood.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
            TextButton(
              onPressed: () {
                Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: (_) => const SignUpScreen()));
              },
              child: const Text('Sign up'),
            ),
            TextButton(
              onPressed: onUseAnotherNumber,
              child: const Text('Use a different number'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RolePlaceholder extends StatelessWidget {
  const _RolePlaceholder({required this.role, required this.onSignOut});

  final String role;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          role == 'shelter_manager' ? 'Shelter Manager' : 'Responder',
        ),
        actions: [
          IconButton(
            tooltip: 'Sign out',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: Text(
          '${role.replaceAll('_', ' ')} home is coming soon.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
