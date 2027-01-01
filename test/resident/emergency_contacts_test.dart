import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/resident/profile/emergency_contacts_screen.dart';
import 'package:resqflood_app/models/emergency_contact.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _userId = 'resident-1';

/// In-memory stand-in for the Supabase table.
class FakeRemote implements EmergencyContactsRemote {
  final Map<String, EmergencyContact> rows = {};
  bool offline = false;
  int _nextId = 1;

  void _check() {
    if (offline) throw Exception('No internet');
  }

  @override
  Future<List<EmergencyContact>> fetchAll(String residentId) async {
    _check();
    return rows.values.where((c) => c.residentId == residentId).toList();
  }

  @override
  Future<EmergencyContact> insert(EmergencyContact contact) async {
    _check();
    final saved = contact.copyWith(id: 'c${_nextId++}');
    rows[saved.id!] = saved;
    return saved;
  }

  @override
  Future<EmergencyContact> update(EmergencyContact contact) async {
    _check();
    rows[contact.id!] = contact;
    return contact;
  }

  @override
  Future<void> delete({required String residentId, required String id}) async {
    _check();
    rows.remove(id);
  }
}

EmergencyContactsRepository _repo(FakeRemote remote) {
  return EmergencyContactsRepository(
    remote: remote,
    cache: const EmergencyContactsCache(),
    currentUserId: () => _userId,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('EmergencyContact model', () {
    test('validates name', () {
      expect(EmergencyContact.validateName(''), isNotNull);
      expect(EmergencyContact.validateName('   '), isNotNull);
      expect(EmergencyContact.validateName('A' * 81), isNotNull);
      expect(EmergencyContact.validateName('Aminah'), isNull);
    });

    test('validates phone', () {
      expect(EmergencyContact.validatePhone(''), isNotNull);
      expect(EmergencyContact.validatePhone('abc123'), isNotNull);
      expect(EmergencyContact.validatePhone('12345'), isNotNull);
      expect(EmergencyContact.validatePhone('012-345 6789'), isNull);
      expect(EmergencyContact.validatePhone('+60123456789'), isNull);
      expect(EmergencyContact.validatePhone('07-5531234'), isNull);
    });

    test('normalizes phone', () {
      expect(EmergencyContact.normalizePhone(' 012-345 6789 '), '0123456789');
      expect(
        EmergencyContact.normalizePhone('+60 12-345 6789'),
        '+60123456789',
      );
    });

    test('JSON round trip', () {
      final contact = EmergencyContact(
        id: 'x',
        residentId: _userId,
        name: 'Aminah',
        phone: '0123456789',
        relationship: 'Mother',
        createdAt: DateTime.utc(2026, 12, 1),
      );
      final copy = EmergencyContact.fromJson(contact.toJson());
      expect(copy, contact);
      expect(copy.createdAt, contact.createdAt);
      expect(contact.toInsertJson()['resident_id'], _userId);
      expect(contact.toWriteJson().containsKey('resident_id'), isFalse);
    });
  });

  group('EmergencyContactsRepository', () {
    test('add, edit and delete save to remote and cache', () async {
      final remote = FakeRemote();
      final repo = _repo(remote);
      await repo.load();

      final added = await repo.add(
        name: ' Aminah ',
        phone: '012-345 6789',
        relationship: 'Mother',
      );
      expect(added.id, isNotNull);
      expect(added.name, 'Aminah');
      expect(added.phone, '0123456789');
      expect(remote.rows, hasLength(1));

      final edited = await repo.edit(
        added,
        name: 'Aminah Ali',
        phone: '0129999999',
        relationship: 'Parent',
      );
      expect(remote.rows[added.id]!.name, 'Aminah Ali');
      expect(repo.contacts.single, edited);

      var cached = await const EmergencyContactsCache().read(_userId);
      expect(cached!.single.name, 'Aminah Ali');

      await repo.delete(edited);
      expect(remote.rows, isEmpty);
      expect(repo.contacts, isEmpty);
      cached = await const EmergencyContactsCache().read(_userId);
      expect(cached, isEmpty);
    });

    test('rejects a duplicate phone number', () async {
      final repo = _repo(FakeRemote());
      await repo.load();
      await repo.add(name: 'A', phone: '0123456789');
      expect(
        () => repo.add(name: 'B', phone: '012-345 6789'),
        throwsArgumentError,
      );
    });

    test('shows cached list when offline', () async {
      final remote = FakeRemote();
      final repo = _repo(remote);
      await repo.load();
      await repo.add(name: 'Aminah', phone: '0123456789');

      remote.offline = true;
      final result = await _repo(remote).load();
      expect(result.fromCache, isTrue);
      expect(result.contacts.single.name, 'Aminah');
    });

    test('load fails when offline and nothing cached', () async {
      final remote = FakeRemote()..offline = true;
      expect(() => _repo(remote).load(), throwsException);
    });

    test('cache key is cleared on sign out (resident_last_ prefix)', () {
      expect(
        EmergencyContactsCache.cacheKey(_userId).startsWith('resident_last_'),
        isTrue,
      );
    });
  });

  group('EmergencyContactsScreen', () {
    Future<FakeRemote> pumpScreen(WidgetTester tester) async {
      final remote = FakeRemote();
      await tester.pumpWidget(
        MaterialApp(home: EmergencyContactsScreen(repository: _repo(remote))),
      );
      await tester.pumpAndSettle();
      return remote;
    }

    testWidgets('add, edit and delete a contact', (tester) async {
      final remote = await pumpScreen(tester);
      expect(find.byKey(const Key('emergencyContactsEmpty')), findsOneWidget);

      // Add.
      await tester.tap(find.byKey(const Key('emergencyContactsAddButton')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('emergencyContactNameField')),
        'Aminah',
      );
      await tester.enterText(
        find.byKey(const Key('emergencyContactPhoneField')),
        '012-345 6789',
      );
      await tester.tap(find.text('Spouse'));
      await tester.tap(find.byKey(const Key('emergencyContactSaveButton')));
      await tester.pumpAndSettle();

      expect(remote.rows, hasLength(1));
      expect(find.text('Aminah'), findsOneWidget);
      expect(find.text('Spouse · 0123456789'), findsOneWidget);

      // Edit (tap the tile).
      await tester.tap(find.text('Aminah'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('emergencyContactNameField')),
        'Aminah Ali',
      );
      await tester.tap(find.byKey(const Key('emergencyContactSaveButton')));
      await tester.pumpAndSettle();

      expect(find.text('Aminah Ali'), findsOneWidget);
      expect(remote.rows.values.single.name, 'Aminah Ali');

      // Delete (menu, then confirm).
      final id = remote.rows.keys.single;
      await tester.tap(find.byKey(Key('emergencyContactMenu_$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emergencyContactConfirmDelete')));
      await tester.pumpAndSettle();

      expect(remote.rows, isEmpty);
      expect(find.byKey(const Key('emergencyContactsEmpty')), findsOneWidget);
    });

    testWidgets('form shows errors for empty fields', (tester) async {
      final remote = await pumpScreen(tester);
      await tester.tap(find.byKey(const Key('emergencyContactsAddButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emergencyContactSaveButton')));
      await tester.pumpAndSettle();

      expect(find.text('Please enter a name.'), findsOneWidget);
      expect(find.text('Please enter a phone number.'), findsOneWidget);
      expect(remote.rows, isEmpty);
    });
  });
}
