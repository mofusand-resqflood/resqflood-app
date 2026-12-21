import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ShelterQrPassScreen extends StatefulWidget {
  const ShelterQrPassScreen({super.key, this.fetchPass, this.currentUserId});

  /// Replaces the get_my_shelter_qr_pass call. The app leaves it empty and
  /// tests pass a fake.
  final Future<Map<String, dynamic>> Function()? fetchPass;

  /// Replaces the signed-in user lookup. The app leaves it empty.
  final String? Function()? currentUserId;

  @override
  State<ShelterQrPassScreen> createState() => _ShelterQrPassScreenState();
}

class _ShelterQrPassScreenState extends State<ShelterQrPassScreen> {
  Map<String, dynamic>? _pass;
  String? _error;
  bool _loading = true;
  bool _offlineCache = false;
  bool _isSosPass = false;
  String? _sosToken;
  bool _routeChecked = false;

  String? get _userId {
    final custom = widget.currentUserId;
    if (custom != null) return custom();
    return Supabase.instance.client.auth.currentUser?.id;
  }

  String get _cacheKey => 'rqf321.resident_shelter_qr.$_userId';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_routeChecked) return;
    _routeChecked = true;

    final argument = ModalRoute.of(context)?.settings.arguments;
    if (argument is String && argument.isNotEmpty) {
      // Existing SOS one-time pass. Do not change its token or behaviour.
      _isSosPass = true;
      _sosToken = argument;
      _loading = false;
    } else {
      _loadPersonalPass();
    }
  }

  Future<void> _loadPersonalPass() async {
    try {
      if (_userId == null) {
        throw Exception('Please sign in to access your shelter pass.');
      }

      final fetch = widget.fetchPass;
      final Map<String, dynamic> pass;
      if (fetch != null) {
        pass = Map<String, dynamic>.from(await fetch());
      } else {
        final result = await Supabase.instance.client.rpc(
          'get_my_shelter_qr_pass',
        );
        pass = Map<String, dynamic>.from(result as Map);
      }
      final token = pass['token'] as String?;

      if (token == null || token.length != 64) {
        throw Exception('The server returned an invalid shelter pass.');
      }

      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_cacheKey, jsonEncode(pass));

      if (!mounted) return;
      setState(() {
        _pass = pass;
        _offlineCache = false;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      await _loadCachedPass(error.toString());
    }
  }

  Future<void> _loadCachedPass(String errorMessage) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final cached = preferences.getString(_cacheKey);

      if (cached != null) {
        final pass = Map<String, dynamic>.from(jsonDecode(cached) as Map);
        final token = pass['token'] as String?;

        if (token != null && token.length == 64) {
          if (!mounted) return;
          setState(() {
            _pass = pass;
            _offlineCache = true;
            _loading = false;
            _error = null;
          });
          return;
        }
      }
    } catch (_) {
      // Invalid local cache is not treated as a valid pass.
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = errorMessage;
    });
  }

  Future<void> _retry() async {
    setState(() {
      _loading = true;
      _error = null;
      _offlineCache = false;
    });
    await _loadPersonalPass();
  }

  @override
  Widget build(BuildContext context) {
    if (_isSosPass) {
      return _buildSosPass(context);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('PPS Shelter QR Pass')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: _buildPersonalPass(context),
        ),
      ),
    );
  }

  Widget _buildSosPass(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PPS Shelter QR Pass')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle, color: Colors.green, size: 56),
              const SizedBox(height: 16),
              Text(
                'You have confirmed your arrival',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Show this QR pass to the PPS registration team.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              QrImageView(
                key: ValueKey(_sosToken!),
                data: _sosToken!,
                version: QrVersions.auto,
                size: 240,
              ),
              const SizedBox(height: 16),
              const Text(
                'Keep this pass available for shelter check-in.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPersonalPass(BuildContext context) {
    if (_loading) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Preparing your personal shelter pass...'),
        ],
      );
    }

    if (_pass == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.qr_code_2, size: 64),
          const SizedBox(height: 16),
          const Text(
            'Your personal shelter pass is unavailable.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            _error ?? 'Please check your connection and try again.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      );
    }

    final pass = _pass!;
    final token = pass['token'] as String;
    final name = (pass['full_name'] as String? ?? '').trim();
    final peopleCount = (pass['people_count'] as num?)?.toInt() ?? 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          _offlineCache ? Icons.cloud_off : Icons.verified_user,
          color: _offlineCache ? Colors.orange : Colors.green,
          size: 52,
        ),
        const SizedBox(height: 12),
        Text(
          'Personal Shelter Pass',
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        if (_offlineCache)
          const Text(
            'Offline cached pass — online verification is required '
            'before shelter check-in.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.deepOrange),
          )
        else
          const Text(
            'Show this QR code to the shelter registration team.',
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: 20),
        QrImageView(
          // The key is the token, so the QR always matches the current pass.
          key: ValueKey(token),
          data: token,
          version: QrVersions.auto,
          size: 240,
        ),
        const SizedBox(height: 20),
        if (name.isNotEmpty)
          Text(
            name,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
        const SizedBox(height: 6),
        Text('Household size: $peopleCount'),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: _retry,
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh pass'),
        ),
        const SizedBox(height: 8),
        const Text(
          'This pass identifies your resident account. '
          'It does not mean you have been checked in.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }
}
