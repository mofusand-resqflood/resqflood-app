import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/role_selection_screen.dart';
import '../features/resident/auth/sign_up_screen.dart';
import '../features/resident/resident_shell.dart';
import '../features/responder/responder_shell.dart';
import '../features/shelter/auth/manager_pending_approval_screen.dart';
import '../features/shelter/shelter_shell.dart';
import '../services/auth_profile_creation_gate.dart';
import 'responder_roles.dart';
import '../services/auth_role_cache.dart';
import '../services/session_service.dart';
import '../services/sync_service.dart';
import 'app_routes.dart';

typedef ProfileData = Map<String, dynamic>;
typedef AuthProfileLoader = Future<ProfileData?> Function(String userId);

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    this.requiredRole,
    this.child,
    this.profileLoader,
    this.sessionOverride,
    this.sessionListenable,
    this.onSignOutOverride,
  }) : assert(child == null || requiredRole != null),
       assert(sessionOverride == null || sessionListenable == null);

  final String? requiredRole;
  final Widget? child;
  final AuthProfileLoader? profileLoader;
  final Session? sessionOverride;
  final ValueListenable<Session?>? sessionListenable;
  final Future<void> Function()? onSignOutOverride;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _authSubscription;
  StreamSubscription<void>? _profileSubscription;
  Future<ProfileData?>? _profile;
  String? _profileUser;
  int _generation = 0;
  bool _overrideSignedOut = false;

  // RQF-385: the profile that is on screen now, so a window refocus can
  // re-check the account quietly instead of rebuilding the whole shell.
  ProfileData? _shownProfile;
  String? _shownUser;

  bool get _externalSession =>
      widget.sessionOverride != null || widget.sessionListenable != null;

  Session? get _session {
    if (_overrideSignedOut) return null;
    if (widget.sessionListenable != null) {
      return widget.sessionListenable!.value;
    }
    if (widget.sessionOverride != null) return widget.sessionOverride;
    return Supabase.instance.client.auth.currentSession;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.sessionListenable?.addListener(_externalSessionChanged);
    _subscribeToAuth();

    _profileSubscription =
        AuthProfileCreationGate.profileCreated.listen((_) {
      if (mounted && _session != null) _retry();
    });
  }

  void _subscribeToAuth() {
    if (_externalSession) return;

    _authSubscription =
        Supabase.instance.client.auth.onAuthStateChange.listen(
      (state) {
        if (!mounted) return;

        // RQF-385: the same account is still signed in (for example the
        // token was refreshed). Re-check quietly, keep the screen.
        final userId = state.session?.user.id;
        if (userId != null &&
            userId == _shownUser &&
            state.event != AuthChangeEvent.signedOut) {
          unawaited(_recheckQuietly());
          return;
        }

        setState(_invalidate);
      },
      onError: (Object _, StackTrace _) {
        if (!mounted) return;

        // RQF-385: the token refresh failed because there is no signal.
        // That is not a sign-out, so keep the screen that is open.
        if (_shownProfile != null && _shownUser == _session?.user.id) {
          unawaited(_recheckQuietly());
          return;
        }

        setState(_invalidate);
      },
    );
  }

  void _externalSessionChanged() {
    if (!mounted) return;
    setState(() {
      _overrideSignedOut = false;
      _invalidate();
    });
  }

  @override
  void didUpdateWidget(covariant AuthGate oldWidget) {
    super.didUpdateWidget(oldWidget);

    final wasExternal = oldWidget.sessionOverride != null ||
        oldWidget.sessionListenable != null;

    if (oldWidget.sessionListenable != widget.sessionListenable) {
      oldWidget.sessionListenable?.removeListener(_externalSessionChanged);
      widget.sessionListenable?.addListener(_externalSessionChanged);
    }

    if (wasExternal != _externalSession) {
      unawaited(_authSubscription?.cancel());
      _authSubscription = null;
      _subscribeToAuth();
    }

    if (oldWidget.sessionOverride != widget.sessionOverride ||
        oldWidget.sessionListenable != widget.sessionListenable ||
        oldWidget.profileLoader != widget.profileLoader) {
      _overrideSignedOut = false;
      _invalidate();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        _session != null) {
      unawaited(_recheckQuietly());
    }
  }

  /// RQF-385: re-checks the account when the app or browser window comes
  /// back to the front. While the check is running, and when it cannot
  /// reach the server, the current screen stays (the responder keeps the
  /// tab and the queue). The screen is rebuilt only when the account
  /// really changed (for example it was deactivated).
  Future<void> _recheckQuietly() async {
    final session = _session;
    final shown = _shownProfile;

    if (session == null || shown == null || _shownUser != session.user.id) {
      _retry();
      return;
    }

    final id = session.user.id;
    final generation = _generation;

    try {
      final fresh = widget.profileLoader != null
          ? await widget.profileLoader!(id)
          : await _loadProfile(id, generation);

      if (!_current(id, generation)) return;

      // Offline fallback copy: nothing new was learned, keep the screen.
      if (fresh != null && fresh['_rqf_offline'] == true) return;

      if (fresh != null && !_accountChanged(shown, fresh)) return;

      setState(() {
        _generation++;
        _profile = Future<ProfileData?>.value(fresh);
        _profileUser = id;
      });
    } catch (_) {
      // No connection or a server error: keep what is on screen.
    }
  }

  static bool _accountChanged(ProfileData before, ProfileData after) {
    const keys = [
      'role',
      'is_active',
      'approval_status',
      'organisation_id',
      'shelter_id',
    ];

    for (final key in keys) {
      if (before[key] != after[key]) return true;
    }
    return false;
  }

  void _invalidate() {
    _generation++;
    _profile = null;
    _profileUser = null;
    _shownProfile = null;
    _shownUser = null;
  }

  void _retry() {
    if (mounted) setState(_invalidate);
  }

  bool _current(String id, int generation) =>
      mounted &&
      generation == _generation &&
      _session?.user.id == id;

  Future<ProfileData?> _profileFor(String id) {
    if (_profile == null || _profileUser != id) {
      _profileUser = id;
      _profile = widget.profileLoader != null
          ? widget.profileLoader!(id)
          : _loadProfile(id, _generation);
    }

    return _profile!;
  }

  Future<ProfileData?> _loadProfile(String id, int generation) async {
    await AuthProfileCreationGate.waitForCompletion();
    if (!_current(id, generation)) return null;

    try {
      for (var attempt = 0; attempt < 3; attempt++) {
        final dynamic result =
            await Supabase.instance.client.rpc('my_account_status');

        if (!_current(id, generation)) return null;

        if (result != null) {
          if (result is! Map || result['id'] != id) {
            throw const FormatException('Invalid self-account status.');
          }

          final profile = ProfileData.from(result);
          final role = profile['role'];

          if (role is String &&
              (role == 'resident' ||
                  role == 'shelter_manager' ||
                  isResponderRole(role))) {
            await AuthRoleCache.save(id, role);
          }

          if (!_current(id, generation)) return null;

          if (role == 'resident') {
            SyncService.instance.authorizeResident(id);
          } else if (isResponderRole(role) &&
              profile['is_active'] == true) {
            // RQF-385: active responders sync their offline queue too.
            SyncService.instance.authorizeResponder(id);
          } else if (role == 'shelter_manager' &&
              profile['is_active'] == true &&
              profile['approval_status'] == 'approved') {
            // RQF-437: approved managers sync their offline check-ins.
            SyncService.instance.authorizeShelterManager(id);
          } else if (role == 'shelter_manager' &&
              profile['is_active'] == true) {
            // Their own SOS must still be sent while they wait for approval.
            SyncService.instance.authorizeResident(id);
          } else {
            unawaited(
              SyncService.instance
                  .pauseForLogout()
                  .catchError((Object _) {}),
            );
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
      if (!_current(id, generation)) return null;

      final networkFailure = error is SocketException ||
          error is TimeoutException ||
          error is AuthRetryableFetchException ||
          (error is! PostgrestException &&
              error is! AuthException &&
              error.toString().toLowerCase().contains('clientexception'));

      // Retain resident offline behavior, never privileged offline access.
      if (networkFailure &&
          await AuthRoleCache.read(id) == 'resident' &&
          _current(id, generation)) {
        return {'id': id, 'role': 'resident', '_rqf_offline': true};
      }

      // RQF-385: a first responder who already signed in on this phone may
      // keep working with weak signal. Only the screens open (cached cases
      // and the offline queue). Nothing is sent until the account is
      // verified online again, and the server still checks every request.
      if (networkFailure &&
          isResponderRole(await AuthRoleCache.read(id)) &&
          _current(id, generation)) {
        return {
          'id': id,
          'role': 'first_responder',
          'is_active': true,
          '_rqf_offline': true,
        };
      }

      rethrow;
    }
  }

  Future<void> _signOut() async {
    try {
      if (widget.onSignOutOverride != null) {
        await widget.onSignOutOverride!();

        if (mounted) {
          setState(() {
            _overrideSignedOut = true;
            _invalidate();
          });
        }
      } else {
        await SessionService.instance.signOut();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Sign out could not finish. Please retry.'),
          ),
        );
      }
    }
  }

  Future<void> _useAsResident() async {
    try {
      await Supabase.instance.client.rpc('cancel_manager_application');
      _retry();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not switch to Resident. Please retry.'),
          ),
        );
      }
    }
  }

  Widget _denied(String message) => _AuthErrorScreen(
    message: message,
    onRetry: _retry,
    onSignOut: _signOut,
  );

  Widget _destination(Session session, ProfileData profile) {
    final role = profile['role'];

    if (!(role == 'resident' ||
        role == 'shelter_manager' ||
        isResponderRole(role))) {
      return _denied(
        'This account does not have a supported role. '
        'Contact an administrator.',
      );
    }

    // The responder routes ask for 'first_responder'; dispatchers and team
    // leads belong to the same responder app.
    // A person waiting for Shelter Manager approval keeps the rescue screens.
    final ownRescue = widget.requiredRole == 'resident' &&
        role == 'shelter_manager' &&
        profile['is_active'] == true;
    final roleMatches = widget.requiredRole == role ||
        ownRescue ||
        (widget.requiredRole == 'first_responder' && isResponderRole(role));
    if (widget.requiredRole != null && !roleMatches) {
      return _denied(
        'This screen is not available to your account role.',
      );
    }

    if (role != 'resident' && profile['is_active'] != true) {
      return _denied(
        'This account is inactive or its activation could not be verified. '
        'Contact an administrator or retry online.',
      );
    }

    if (ownRescue && widget.child != null) return widget.child!;

    if (role == 'shelter_manager') {
      final status = profile['approval_status'] as String? ?? 'pending';
      final scoped = profile['organisation_id'] is String &&
          (profile['organisation_id'] as String).isNotEmpty &&
          profile['shelter_id'] is String &&
          (profile['shelter_id'] as String).isNotEmpty;

      if (status != 'approved' || !scoped) {
        return ManagerPendingApprovalScreen(
          approvalStatus: status == 'rejected' ? 'rejected' : 'pending',
          phone: profile['phone'] as String? ?? session.user.phone,
          organisation: profile['organisation'] as String?,
          rejectionReason: profile['rejection_reason'] as String?,
          onCheckStatus: _retry,
          onSignOut: _signOut,
          onSos: () => Navigator.of(context).pushNamed(AppRoutes.sosForm),
          onUseAsResident: _useAsResident,
        );
      }
    }

    if (widget.child != null) return widget.child!;

    switch (role) {
      case 'first_responder':
      case 'dispatcher':
      case 'team_lead':
        return ResponderShell(onSignOut: _signOut);
      case 'shelter_manager':
        return ShelterShell(onSignOut: _signOut);
      default:
        return const ResidentShell();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session == null) return const RoleSelectionScreen();

    return FutureBuilder<ProfileData?>(
      key: ValueKey('${session.user.id}-$_generation'),
      future: _profileFor(session.user.id),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError) {
          return _denied(
            'Account access could not be verified. '
            'Connect to the internet and retry.',
          );
        }

        final profile = snapshot.data;
        if (profile == null) {
          return NoProfileScreen(
            phone: session.user.phone ?? '',
            onRetry: _retry,
            onUseAnotherNumber: _signOut,
          );
        }

        _shownProfile = profile;
        _shownUser = session.user.id;

        return _destination(session, profile);
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.sessionListenable?.removeListener(_externalSessionChanged);
    unawaited(_authSubscription?.cancel());
    unawaited(_profileSubscription?.cancel());
    super.dispose();
  }
}

class _AuthErrorScreen extends StatelessWidget {
  const _AuthErrorScreen({
    required this.message,
    required this.onRetry,
    required this.onSignOut,
  });

  final String message;
  final VoidCallback onRetry;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 56),
            const SizedBox(height: 16),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
            TextButton(
              key: const Key('auth_sign_out_button'),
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