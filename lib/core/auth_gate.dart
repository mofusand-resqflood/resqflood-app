import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/resident/auth/sign_up_screen.dart';
import '../features/resident/auth/welcome_screen.dart';
import '../features/resident/resident_shell.dart';
import '../features/responder/auth/biometric_unlock_screen.dart';
import '../features/responder/responder_shell.dart';
import '../features/shelter/auth/manager_pending_approval_screen.dart';
import '../features/shelter/shelter_shell.dart';
import '../services/biometric_service.dart';
import '../services/auth_role_cache.dart';
import '../services/auth_profile_creation_gate.dart';

typedef ProfileData = Map<String, dynamic>;
typedef AuthProfileLoader = Future<ProfileData?> Function(String userId);

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    this.profileLoader,
    this.sessionOverride,
    this.onSignOutOverride,
  });

  final AuthProfileLoader? profileLoader;
  final Session? sessionOverride;
  final Future<void> Function()? onSignOutOverride;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  String? _cachedUserId;
  Future<ProfileData?>? _cachedProfile;

  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<void>? _profileCreatedSubscription;
  String? _observedUserId;
  int _profileGeneration = 0;

  @override
  void initState() {
    super.initState();

    if (widget.sessionOverride == null) {
      final auth = Supabase.instance.client.auth;
      _observedUserId = auth.currentUser?.id;

      _authSubscription = auth.onAuthStateChange.listen(_handleAuthStateChange);
    } else {
      _observedUserId = widget.sessionOverride!.user.id;
    }

    _profileCreatedSubscription = AuthProfileCreationGate.profileCreated.listen(
      (_) {
        final activeUserId =
            widget.sessionOverride?.user.id ??
            Supabase.instance.client.auth.currentUser?.id;
        if (!mounted || activeUserId == null) {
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
    final activeUserId =
        widget.sessionOverride?.user.id ??
        Supabase.instance.client.auth.currentUser?.id;
    return generation == _profileGeneration && activeUserId == userId;
  }

  Future<ProfileData?> _profileFor(String userId) {
    if (_cachedUserId != userId || _cachedProfile == null) {
      _cachedUserId = userId;
      final generation = _profileGeneration;
      _cachedProfile = widget.profileLoader != null
          ? widget.profileLoader!(userId)
          : _loadProfile(userId, generation);
    }

    return _cachedProfile!;
  }

  Future<ProfileData?> _loadProfile(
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
            .select('role, phone')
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

          if (role == 'shelter_manager') {
            final managerRecord = await Supabase.instance.client
                .from('shelter_managers')
                .select(
                  'approval_status, organisation, authorised_zones, rejection_reason',
                )
                .eq('id', userId)
                .maybeSingle();

            if (!_isCurrentRequest(userId, generation)) {
              return null;
            }

            return ProfileData.of({
              ...profile,
              'approval_status':
                  managerRecord?['approval_status'] as String? ?? 'pending',
              'organisation': managerRecord?['organisation'] as String?,
              'authorised_zones':
                  managerRecord?['authorised_zones'] as List<dynamic>? ??
                  const <String>[],
              'rejection_reason':
                  managerRecord?['rejection_reason'] as String?,
            });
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
      // Never assume shelter_manager approval from offline cache.
      final cachedRole = await AuthRoleCache.read(userId);

      if (!_isCurrentRequest(userId, generation)) {
        return null;
      }

      if (cachedRole != null) {
        return ProfileData.of({
          'role': cachedRole,
          if (cachedRole == 'shelter_manager') 'approval_status': 'pending',
        });
      }

      rethrow;
    }
  }

  void _retryProfile() {
    setState(_invalidateProfileCache);
  }

  Future<void> _signOut() async {
    if (widget.onSignOutOverride != null) {
      await widget.onSignOutOverride!();
      return;
    }

    final userId = Supabase.instance.client.auth.currentUser?.id;

    if (userId != null) {
      await AuthRoleCache.clear(userId);
    }

    await Supabase.instance.client.auth.signOut(scope: SignOutScope.local);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _profileCreatedSubscription?.cancel();
    super.dispose();
  }

  Widget _buildRoleDestination(
    Session session,
    ProfileData profile,
  ) {
    final role = profile['role'] as String? ?? 'resident';

    switch (role) {
      case 'first_responder':
        return const ResponderShell();
      case 'shelter_manager':
        final approvalStatus =
            profile['approval_status'] as String? ?? 'pending';
        if (approvalStatus == 'approved') {
          return const ShelterShell();
        }
        return ManagerPendingApprovalScreen(
          approvalStatus: approvalStatus,
          phone: (profile['phone'] as String?) ?? session.user.phone,
          organisation: profile['organisation'] as String?,
          rejectionReason: profile['rejection_reason'] as String?,
          onCheckStatus: _retryProfile,
          onSignOut: _signOut,
        );
      default:
        return const ResidentShell();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sessionOverride != null) {
      final session = widget.sessionOverride!;
      return FutureBuilder<ProfileData?>(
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

          return _buildRoleDestination(session, profile);
        },
      );
    }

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

        return FutureBuilder<ProfileData?>(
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

            return _buildRoleDestination(session, profile);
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
