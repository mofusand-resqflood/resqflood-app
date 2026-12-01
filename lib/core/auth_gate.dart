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
import '../services/auth_profile_creation_gate.dart';
import '../services/auth_role_cache.dart';
import '../services/biometric_service.dart';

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
  StreamSubscription<void>? _profileSubscription;
  String? _observedUserId;
  int _generation = 0;

  String? get _activeUserId =>
      widget.sessionOverride?.user.id ??
      Supabase.instance.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();

    _observedUserId = _activeUserId;

    if (widget.sessionOverride == null) {
      _authSubscription =
          Supabase.instance.client.auth.onAuthStateChange.listen((state) {
        final nextId = state.session?.user.id;
        if (_observedUserId == nextId) return;

        final previousId = _observedUserId;
        _observedUserId = nextId;
        _invalidate();

        if (previousId != null) {
          unawaited(AuthRoleCache.clear(previousId));
        }

        if (mounted) setState(() {});
      });
    }

    _profileSubscription =
        AuthProfileCreationGate.profileCreated.listen((_) {
      if (mounted && _activeUserId != null) {
        setState(_invalidate);
      }
    });
  }

  void _invalidate() {
    _generation++;
    _cachedUserId = null;
    _cachedProfile = null;
  }

  bool _isCurrent(String id, int generation) =>
      mounted &&
      generation == _generation &&
      _activeUserId == id;

  Future<ProfileData?> _profileFor(String id) {
    if (_cachedUserId != id || _cachedProfile == null) {
      _cachedUserId = id;
      _cachedProfile = widget.profileLoader != null
          ? widget.profileLoader!(id)
          : _loadProfile(id, _generation);
    }

    return _cachedProfile!;
  }

  Future<ProfileData?> _loadProfile(
    String id,
    int generation,
  ) async {
    await AuthProfileCreationGate.waitForCompletion();
    if (!_isCurrent(id, generation)) return null;

    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        // Pending/rejected managers cannot SELECT profiles or
        // shelter_managers. This returns only self-status metadata.
        final dynamic result = await Supabase.instance.client.rpc(
          'my_account_status',
        );

        if (!_isCurrent(id, generation)) return null;

        if (result != null) {
          if (result is! Map) {
            throw const FormatException('Invalid account status');
          }

          final profile = ProfileData.from(result);
          final role = profile['role'] as String? ?? 'resident';

          await AuthRoleCache.save(id, role);

          if (!_isCurrent(id, generation)) {
            await AuthRoleCache.clear(id);
            return null;
          }

          return profile;
        }

        if (attempt < 2) {
          await Future<void>.delayed(
            const Duration(milliseconds: 700),
          );
        }
      }

      return null;
    } catch (error) {
      if (!_isCurrent(id, generation)) return null;

      // Do not turn authorization/server errors into offline approval.
      if (error is PostgrestException ||
          error is AuthException ||
          error is FormatException) {
        rethrow;
      }

      final cachedRole = await AuthRoleCache.read(id);
      if (!_isCurrent(id, generation)) return null;

      if (cachedRole == 'resident') {
        return {'role': 'resident'};
      }

      if (cachedRole == 'shelter_manager') {
        return {
          'role': 'shelter_manager',
          'approval_status': 'pending',
        };
      }

      // Activation cannot be established from a responder role cache.
      rethrow;
    }
  }

  void _retryProfile() {
    if (mounted) setState(_invalidate);
  }

  Future<void> _signOut() async {
    if (widget.onSignOutOverride != null) {
      await widget.onSignOutOverride!();
    } else {
      await Supabase.instance.client.auth.signOut(
        scope: SignOutScope.local,
      );
    }
  }

  Widget _destination(Session session, ProfileData profile) {
    switch (profile['role'] as String? ?? 'resident') {
      case 'first_responder':
        if (profile['is_active'] == false) {
          return _AuthErrorScreen(
            message:
                'This responder account is inactive. Contact your administrator.',
            onRetry: _retryProfile,
            onSignOut: _signOut,
          );
        }

        return const ResponderShell();

      case 'shelter_manager':
        final status =
            profile['approval_status'] as String? ?? 'pending';

        if (status == 'approved' &&
            profile['is_active'] != false) {
          return const ShelterShell();
        }

        return ManagerPendingApprovalScreen(
          approvalStatus: status == 'approved' ? 'pending' : status,
          phone: profile['phone'] as String? ?? session.user.phone,
          organisation: profile['organisation'] as String?,
          rejectionReason: profile['rejection_reason'] as String?,
          onCheckStatus: _retryProfile,
          onSignOut: _signOut,
        );

      case 'resident':
        return const ResidentShell();

      default:
        return _AuthErrorScreen(
          onRetry: _retryProfile,
          onSignOut: _signOut,
        );
    }
  }

  Widget _signedIn(Session session) {
    return FutureBuilder<ProfileData?>(
      key: ValueKey('${session.user.id}-$_generation'),
      future: _profileFor(session.user.id),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _SplashScreen();
        }

        if (snapshot.hasError) {
          return _AuthErrorScreen(
            onRetry: _retryProfile,
            onSignOut: _signOut,
          );
        }

        final profile = snapshot.data;

        if (profile == null) {
          return NoProfileScreen(
            phone: session.user.phone ?? '',
            onRetry: _retryProfile,
            onUseAnotherNumber: _signOut,
          );
        }

        return _destination(session, profile);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sessionOverride != null) {
      return _signedIn(widget.sessionOverride!);
    }

    final auth = Supabase.instance.client.auth;

    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _SplashScreen();
        }

        final session = snapshot.data?.session ?? auth.currentSession;

        if (session != null) return _signedIn(session);

        return FutureBuilder<bool>(
          future: BiometricService().canUnlockWithBiometrics(),
          builder: (context, biometric) {
            if (biometric.connectionState ==
                ConnectionState.waiting) {
              return const _SplashScreen();
            }

            return biometric.data == true
                ? const BiometricUnlockScreen()
                : const WelcomeScreen();
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _profileSubscription?.cancel();
    super.dispose();
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
}

class _AuthErrorScreen extends StatelessWidget {
  const _AuthErrorScreen({
    required this.onRetry,
    required this.onSignOut,
    this.message =
        'We could not load your profile. Check your connection and try again.',
  });

  final VoidCallback onRetry;
  final Future<void> Function() onSignOut;
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off, size: 56),
                const SizedBox(height: 16),
                Text(message, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: onRetry,
                  child: const Text('Try again'),
                ),
                TextButton(
                  onPressed: onSignOut,
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      );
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
  Widget build(BuildContext context) => Scaffold(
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
              FilledButton(
                onPressed: onRetry,
                child: const Text('Try again'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SignUpScreen(),
                  ),
                ),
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
