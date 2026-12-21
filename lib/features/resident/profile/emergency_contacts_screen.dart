import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/emergency_contact.dart';
import '../../../services/offline_queue_service.dart';
import '../../../services/session_work.dart';
import '../../../services/share_link_service.dart';

// ===========================================================================
// RQF-334: As a resident, I can manage my emergency contacts.
// RQF-339: Batch safe check-in & low-battery last-known GPS alert.
//
// This file holds:
//   1. Data layer: Supabase table access + local cache + repository.
//   2. EmergencyContactsScreen: the list (add, edit, delete, select & alert).
//   3. The add / edit form (bottom sheet).
// ===========================================================================

// ---------------------------------------------------------------------------
// 1. Data layer
// ---------------------------------------------------------------------------

/// Remote storage for emergency contacts (Supabase in the app, a fake in
/// tests).
abstract interface class EmergencyContactsRemote {
  Future<List<EmergencyContact>> fetchAll(String residentId);
  Future<EmergencyContact> insert(EmergencyContact contact);
  Future<EmergencyContact> update(EmergencyContact contact);
  Future<void> delete({required String residentId, required String id});
}

/// Reads and writes `public.emergency_contacts`. Row Level Security makes
/// sure a resident can only see and change their own contacts.
class SupabaseEmergencyContactsRemote implements EmergencyContactsRemote {
  SupabaseEmergencyContactsRemote([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  static const String table = 'emergency_contacts';
  static const String _columns =
      'id, resident_id, name, phone, relationship, created_at, updated_at';

  @override
  Future<List<EmergencyContact>> fetchAll(String residentId) async {
    final rows = await _client
        .from(table)
        .select(_columns)
        .eq('resident_id', residentId)
        .order('created_at', ascending: true);

    return rows
        .map<EmergencyContact>(
          (row) => EmergencyContact.fromJson(Map<String, dynamic>.from(row)),
    )
        .toList();
  }

  @override
  Future<EmergencyContact> insert(EmergencyContact contact) async {
    final row = await _client
        .from(table)
        .insert(contact.toInsertJson())
        .select(_columns)
        .single();

    return EmergencyContact.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<EmergencyContact> update(EmergencyContact contact) async {
    final id = contact.id;
    if (id == null) {
      throw ArgumentError('Only a saved contact can be updated.');
    }

    final row = await _client
        .from(table)
        .update(contact.toWriteJson())
        .eq('id', id)
        .eq('resident_id', contact.residentId)
        .select(_columns)
        .maybeSingle();

    if (row == null) {
      throw StateError('This contact no longer exists.');
    }

    return EmergencyContact.fromJson(Map<String, dynamic>.from(row));
  }

  @override
  Future<void> delete({required String residentId, required String id}) async {
    await _client
        .from(table)
        .delete()
        .eq('id', id)
        .eq('resident_id', residentId);
  }
}

/// Local copy of the contact list, so it can be shown offline.
abstract interface class EmergencyContactsCacheStore {
  Future<List<EmergencyContact>?> read(String residentId);
  Future<void> write(String residentId, List<EmergencyContact> contacts);
}

/// Stores the list in SharedPreferences, one key per resident.
///
/// The key starts with `resident_last_`, so
/// `SessionService.clearAccountCaches()` already removes it on sign out.
class EmergencyContactsCache implements EmergencyContactsCacheStore {
  const EmergencyContactsCache();

  static String cacheKey(String residentId) =>
      'resident_last_emergency_contacts.v1.$residentId';

  @override
  Future<List<EmergencyContact>?> read(String residentId) async {
    final generation = SessionWork.generation;
    if (!SessionWork.allows(generation, userId: residentId)) return null;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(cacheKey(residentId));
    if (raw == null) return null;

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map(
            (item) => EmergencyContact.fromJson(
          Map<String, dynamic>.from(item as Map),
        ),
      )
      // Never show contacts that belong to another account.
          .where((contact) => contact.residentId == residentId)
          .toList();
    } catch (_) {
      // Broken cache: remove it and fall back to "no cache".
      try {
        await prefs.remove(cacheKey(residentId));
      } catch (_) {}
      return null;
    }
  }

  @override
  Future<void> write(String residentId, List<EmergencyContact> contacts) async {
    final generation = SessionWork.generation;

    await SessionWork.write(generation, () async {
      final prefs = await SharedPreferences.getInstance();
      final json = jsonEncode(contacts.map((c) => c.toJson()).toList());
      await prefs.setString(cacheKey(residentId), json);
    }, userId: residentId);
  }
}

/// Result of loading the list.
class EmergencyContactsLoadResult {
  const EmergencyContactsLoadResult({
    required this.contacts,
    required this.fromCache,
  });

  final List<EmergencyContact> contacts;

  /// `true` when Supabase could not be reached and the saved copy is shown.
  final bool fromCache;
}

/// Saves contacts to Supabase first, then updates the local cache.
class EmergencyContactsRepository {
  EmergencyContactsRepository({
    required this.remote,
    required this.cache,
    required this.currentUserId,
  });

  /// Repository used by the real app.
  factory EmergencyContactsRepository.supabase() {
    final client = Supabase.instance.client;
    return EmergencyContactsRepository(
      remote: SupabaseEmergencyContactsRemote(client),
      cache: const EmergencyContactsCache(),
      currentUserId: () => client.auth.currentUser?.id,
    );
  }

  final EmergencyContactsRemote remote;
  final EmergencyContactsCacheStore cache;

  /// Returns the signed-in user's ID, or `null` when signed out.
  final String? Function() currentUserId;

  List<EmergencyContact> _contacts = const [];

  /// Current list, in the order it was added.
  List<EmergencyContact> get contacts => List.unmodifiable(_contacts);

  String _requireUserId() {
    final userId = currentUserId();
    if (userId == null || userId.isEmpty) {
      throw StateError('Please sign in to manage emergency contacts.');
    }
    return userId;
  }

  /// Loads from Supabase. If that fails (for example, no internet), shows
  /// the cached list instead. Throws only when there is no cached list.
  Future<EmergencyContactsLoadResult> load() async {
    final userId = _requireUserId();

    try {
      final rows = await remote.fetchAll(userId);
      _contacts = rows;
      await _saveCache(userId);
      return EmergencyContactsLoadResult(contacts: contacts, fromCache: false);
    } catch (_) {
      final cached = await cache.read(userId);
      if (cached == null) rethrow;
      _contacts = cached;
      return EmergencyContactsLoadResult(contacts: contacts, fromCache: true);
    }
  }

  /// Adds a new contact. Returns the saved contact (with its database ID).
  Future<EmergencyContact> add({
    required String name,
    required String phone,
    String relationship = '',
  }) async {
    final userId = _requireUserId();
    _checkInput(name: name, phone: phone, relationship: relationship);
    _checkDuplicatePhone(phone);

    final saved = await remote.insert(
      EmergencyContact(
        residentId: userId,
        name: name.trim(),
        phone: EmergencyContact.normalizePhone(phone),
        relationship: relationship.trim(),
      ),
    );

    _contacts = [..._contacts, saved];
    await _saveCache(userId);
    return saved;
  }

  /// Changes an existing contact. Returns the updated contact.
  Future<EmergencyContact> edit(
      EmergencyContact contact, {
        required String name,
        required String phone,
        String relationship = '',
      }) async {
    final userId = _requireUserId();
    if (contact.id == null || contact.residentId != userId) {
      throw StateError('This contact cannot be edited.');
    }
    _checkInput(name: name, phone: phone, relationship: relationship);
    _checkDuplicatePhone(phone, ignoreId: contact.id);

    final saved = await remote.update(
      contact.copyWith(
        name: name.trim(),
        phone: EmergencyContact.normalizePhone(phone),
        relationship: relationship.trim(),
      ),
    );

    _contacts = [
      for (final item in _contacts) item.id == saved.id ? saved : item,
    ];
    await _saveCache(userId);
    return saved;
  }

  /// Deletes a contact.
  Future<void> delete(EmergencyContact contact) async {
    final userId = _requireUserId();
    final id = contact.id;
    if (id == null || contact.residentId != userId) {
      throw StateError('This contact cannot be deleted.');
    }

    await remote.delete(residentId: userId, id: id);

    _contacts = _contacts.where((item) => item.id != id).toList();
    await _saveCache(userId);
  }

  void _checkInput({
    required String name,
    required String phone,
    required String relationship,
  }) {
    final error =
        EmergencyContact.validateName(name) ??
            EmergencyContact.validatePhone(phone) ??
            EmergencyContact.validateRelationship(relationship);
    if (error != null) throw ArgumentError(error);
  }

  void _checkDuplicatePhone(String phone, {String? ignoreId}) {
    final normalized = EmergencyContact.normalizePhone(phone);
    final exists = _contacts.any(
          (c) => c.id != ignoreId && c.phone == normalized,
    );
    if (exists) {
      throw ArgumentError('This phone number is already in your contacts.');
    }
  }

  /// The cache is a copy. A failed cache write must not undo a save that
  /// already reached Supabase.
  Future<void> _saveCache(String userId) async {
    try {
      await cache.write(userId, _contacts);
    } catch (_) {}
  }
}

// ---------------------------------------------------------------------------
// 2. Screen
// ---------------------------------------------------------------------------

class EmergencyContactsScreen extends StatefulWidget {
  const EmergencyContactsScreen({super.key, this.repository});

  /// Leave `null` in the app. Tests pass a repository with fakes.
  final EmergencyContactsRepository? repository;

  @override
  State<EmergencyContactsScreen> createState() =>
      _EmergencyContactsScreenState();
}

class _EmergencyContactsScreenState extends State<EmergencyContactsScreen> {
  late final EmergencyContactsRepository _repository =
      widget.repository ?? EmergencyContactsRepository.supabase();

  List<EmergencyContact> _contacts = const [];
  bool _loading = true;
  bool _busy = false;
  bool _fromCache = false;
  String? _loadError;

  final Set<String> _selectedIds = <String>{};
  final ShareLinkService _shareLinkService = ShareLinkService();
  int? _mockBatteryPercent;

  List<EmergencyContact> get _selectedContacts => _contacts
      .where((c) => c.id != null && _selectedIds.contains(c.id))
      .toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toggleSelection(EmergencyContact contact) {
    final id = contact.id;
    if (id == null) return;
    setState(() {
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
    });
  }

  void _toggleSelectAll() {
    setState(() {
      if (_selectedIds.length == _contacts.length) {
        _selectedIds.clear();
      } else {
        _selectedIds
          ..clear()
          ..addAll(_contacts.map((c) => c.id).whereType<String>());
      }
    });
  }

  Future<void> _sendSafeCheckIn() async {
    final selected = _selectedContacts;
    if (selected.isEmpty) {
      _showMessage('Select at least one emergency contact first.');
      return;
    }

    setState(() => _busy = true);
    try {
      final linkResult = await _shareLinkService.createShareLink();
      if (!linkResult.isSuccess || linkResult.mapLink == null) {
        if (!mounted) return;
        _showMessage(
          linkResult.issue == ShareLinkIssue.sharingDisabled
              ? 'Location Sharing is turned off in Settings.'
              : 'Could not get your location right now.',
        );
        return;
      }

      final message = ShareLinkService.buildSafeCheckInMessage(
        mapLink: linkResult.mapLink!,
        source: linkResult.source ?? ShareLocationSource.lastKnown,
        capturedAt: linkResult.capturedAt,
      );
      final phones = selected.map((c) => c.phone).toList();
      final names = selected.map((c) => c.name).toList();

      if (_fromCache) {
        await OfflineQueueService.instance.queueSafeCheckIn(
          recipientPhones: phones,
          recipientNames: names,
          message: message,
        );
        if (!mounted) return;
        _showMessage(
          'Offline: Safe Check-In queued for ${selected.length} contact(s).',
        );
        return;
      }

      final launched = await ShareLinkService.launchBatchSms(
        phoneNumbers: phones,
        message: message,
      );
      if (!mounted) return;
      if (launched) {
        _showMessage(
          'Opening Safe Check-In for ${selected.length} contact(s).',
        );
      } else {
        await OfflineQueueService.instance.queueSafeCheckIn(
          recipientPhones: phones,
          recipientNames: names,
          message: message,
        );
        if (!mounted) return;
        _showMessage(
          'SMS app unavailable — Safe Check-In queued in offline storage.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not send Safe Check-In. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _triggerLowBatteryAlert({int batteryPercent = 10}) async {
    final targets = _selectedContacts.isNotEmpty
        ? _selectedContacts
        : _contacts;
    if (targets.isEmpty) {
      _showMessage('Add at least one emergency contact first.');
      return;
    }

    setState(() {
      _busy = true;
      _mockBatteryPercent = batteryPercent;
    });

    try {
      final linkResult = await _shareLinkService.createShareLink();
      if (!linkResult.isSuccess || linkResult.mapLink == null) {
        if (!mounted) return;
        _showMessage('Could not get last-known location for battery alert.');
        return;
      }

      final message = ShareLinkService.buildLowBatteryAlertMessage(
        batteryPercent: batteryPercent,
        mapLink: linkResult.mapLink!,
        source: linkResult.source ?? ShareLocationSource.lastKnown,
        capturedAt: linkResult.capturedAt,
      );
      final phones = targets.map((c) => c.phone).toList();

      await OfflineQueueService.instance.queueLowBatteryAlert(
        batteryPercent: batteryPercent,
        recipientPhones: phones,
        message: message,
      );

      if (!_fromCache) {
        await ShareLinkService.launchBatchSms(
          phoneNumbers: phones,
          message: message,
        );
      }

      if (!mounted) return;
      _showMessage(
        'Low-battery ($batteryPercent%) alert queued for '
            '${targets.length} contact(s).',
      );
    } catch (_) {
      if (!mounted) return;
      _showMessage('Could not queue low-battery alert.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final result = await _repository.load();
      if (!mounted) return;
      setState(() {
        _contacts = result.contacts;
        _fromCache = result.fromCache;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError =
        'Could not load your emergency contacts. '
            'Check your internet connection and try again.';
      });
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String _errorText(Object error, String fallback) {
    if (error is ArgumentError && error.message is String) {
      return error.message as String;
    }
    if (error is PostgrestException && error.code == '23505') {
      return 'This phone number is already in your contacts.';
    }
    return fallback;
  }

  Future<void> _addContact() async {
    final input = await showEmergencyContactForm(context);
    if (input == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final saved = await _repository.add(
        name: input.name,
        phone: input.phone,
        relationship: input.relationship,
      );
      if (!mounted) return;
      setState(() => _contacts = _repository.contacts);
      _showMessage('${saved.name} added.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        _errorText(
          error,
          'Could not add the contact. Check your internet connection '
              'and try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editContact(EmergencyContact contact) async {
    final input = await showEmergencyContactForm(context, initial: contact);
    if (input == null || !mounted) return;

    setState(() => _busy = true);
    try {
      final saved = await _repository.edit(
        contact,
        name: input.name,
        phone: input.phone,
        relationship: input.relationship,
      );
      if (!mounted) return;
      setState(() => _contacts = _repository.contacts);
      _showMessage('${saved.name} updated.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        _errorText(
          error,
          'Could not save your changes. Check your internet connection '
              'and try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteContact(EmergencyContact contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text('${contact.name} will be removed from your list.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('emergencyContactConfirmDelete'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await _repository.delete(contact);
      if (!mounted) return;
      setState(() => _contacts = _repository.contacts);
      _showMessage('${contact.name} deleted.');
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        _errorText(
          error,
          'Could not delete the contact. Check your internet connection '
              'and try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = !_loading && !_busy && _loadError == null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency contacts'),
        bottom: _busy
            ? const PreferredSize(
          preferredSize: Size.fromHeight(4),
          child: LinearProgressIndicator(),
        )
            : null,
      ),
      floatingActionButton: canAdd
          ? FloatingActionButton.extended(
        key: const Key('emergencyContactsAddButton'),
        onPressed: _addContact,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add contact'),
      )
          : null,
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48),
              const SizedBox(height: 12),
              Text(_loadError!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          if (_fromCache)
            Card(
              key: const Key('emergencyContactsOfflineBanner'),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: const ListTile(
                leading: Icon(Icons.cloud_off),
                title: Text('Showing your saved copy'),
                subtitle: Text(
                  'You seem to be offline. Pull down to refresh. '
                      'Changes need an internet connection.',
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 4, 4, 12),
            child: Text(
              'People we should contact about you during a flood '
                  'emergency.',
            ),
          ),
          if (_contacts.isNotEmpty) ...[
            Card(
              key: const Key('safeCheckInActionCard'),
              color: Colors.green.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.green.shade200),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_selectedIds.length} of ${_contacts.length} selected',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _toggleSelectAll,
                          child: Text(
                            _selectedIds.length == _contacts.length
                                ? 'Clear all'
                                : 'Select all',
                          ),
                        ),
                      ],
                    ),
                    FilledButton.icon(
                      key: const Key('sendSafeCheckInButton'),
                      onPressed: _busy ? null : _sendSafeCheckIn,
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Send Safe Check-In'),
                    ),
                    const SizedBox(height: 6),
                    OutlinedButton.icon(
                      key: const Key('testLowBatteryAlertButton'),
                      onPressed: _busy
                          ? null
                          : () => _triggerLowBatteryAlert(batteryPercent: 10),
                      icon: const Icon(Icons.battery_alert),
                      label: Text(
                        _mockBatteryPercent != null &&
                            _mockBatteryPercent! <=
                                ShareLinkService.lowBatteryThresholdPercent
                            ? 'Low-battery alert sent ($_mockBatteryPercent%)'
                            : 'Low-Battery Alert (10%)',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (_contacts.isEmpty)
            const Padding(
              key: Key('emergencyContactsEmpty'),
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(Icons.contact_phone_outlined, size: 48),
                  SizedBox(height: 12),
                  Text(
                    'No emergency contacts yet.\n'
                        'Tap "Add contact" to add one.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          for (final contact in _contacts) _buildContactTile(contact),
        ],
      ),
    );
  }

  Widget _buildContactTile(EmergencyContact contact) {
    final subtitle = contact.relationship.isEmpty
        ? contact.phone
        : '${contact.relationship} · ${contact.phone}';
    final isSelected = contact.id != null && _selectedIds.contains(contact.id);

    return Card(
      key: Key('emergencyContact_${contact.id}'),
      child: ListTile(
        leading: Checkbox(
          value: isSelected,
          onChanged: _busy ? null : (_) => _toggleSelection(contact),
        ),
        title: Text(contact.name),
        subtitle: Text(subtitle),
        onTap: _busy ? null : () => _editContact(contact),
        trailing: PopupMenuButton<String>(
          key: Key('emergencyContactMenu_${contact.id}'),
          enabled: !_busy,
          tooltip: 'More options',
          onSelected: (value) {
            if (value == 'edit') _editContact(contact);
            if (value == 'delete') _deleteContact(contact);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'edit',
              child: ListTile(
                leading: Icon(Icons.edit_outlined),
                title: Text('Edit'),
              ),
            ),
            PopupMenuItem(
              value: 'delete',
              child: ListTile(
                leading: Icon(Icons.delete_outline),
                title: Text('Delete'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Add / edit form
// ---------------------------------------------------------------------------

/// Values typed in the form.
class EmergencyContactInput {
  const EmergencyContactInput({
    required this.name,
    required this.phone,
    required this.relationship,
  });

  final String name;
  final String phone;
  final String relationship;
}

/// Opens the form. Returns `null` when the resident cancels.
Future<EmergencyContactInput?> showEmergencyContactForm(
    BuildContext context, {
      EmergencyContact? initial,
    }) {
  return showModalBottomSheet<EmergencyContactInput>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => EmergencyContactForm(initial: initial),
  );
}

class EmergencyContactForm extends StatefulWidget {
  const EmergencyContactForm({super.key, this.initial});

  /// The contact being edited, or `null` to add a new one.
  final EmergencyContact? initial;

  @override
  State<EmergencyContactForm> createState() => _EmergencyContactFormState();
}

class _EmergencyContactFormState extends State<EmergencyContactForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.initial?.phone ?? '',
  );
  late final TextEditingController _relationship = TextEditingController(
    text: widget.initial?.relationship ?? '',
  );

  bool get _isEdit => widget.initial != null;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _relationship.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      EmergencyContactInput(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        relationship: _relationship.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + bottomInset),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEdit ? 'Edit contact' : 'Add contact',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('emergencyContactNameField'),
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                maxLength: EmergencyContact.maxNameLength,
                validator: EmergencyContact.validateName,
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('emergencyContactPhoneField'),
                controller: _phone,
                decoration: const InputDecoration(
                  labelText: 'Phone number',
                  hintText: 'e.g. 012-345 6789',
                  prefixIcon: Icon(Icons.phone_outlined),
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                validator: EmergencyContact.validatePhone,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('emergencyContactRelationshipField'),
                controller: _relationship,
                decoration: const InputDecoration(
                  labelText: 'Relationship (optional)',
                  prefixIcon: Icon(Icons.group_outlined),
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                maxLength: EmergencyContact.maxRelationshipLength,
                validator: EmergencyContact.validateRelationship,
                onFieldSubmitted: (_) => _submit(),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final option in EmergencyContact.relationshipSuggestions)
                    ActionChip(
                      label: Text(option),
                      onPressed: () =>
                          setState(() => _relationship.text = option),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const Key('emergencyContactSaveButton'),
                      onPressed: _submit,
                      child: const Text('Save'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}