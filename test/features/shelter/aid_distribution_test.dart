// ResQFlood | Shelter Manager | RQF-440: Aid distribution logging tests
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/checkin/widgets/aid_distribution_sheet.dart';
import 'package:resqflood_app/models/stock_item.dart';
import 'package:resqflood_app/services/aid_distribution_service.dart';
import 'package:resqflood_app/services/stock_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

class _FakeStockService extends StockService {
  _FakeStockService(this.items);

  final List<StockItem> items;
  final List<({String itemId, int delta})> adjustments = [];

  @override
  Stream<List<StockItem>> getStockStream() => Stream.value(items);

  @override
  Future<int> adjustStockQuantity({
    required StockItem item,
    required int delta,
  }) async {
    adjustments.add((itemId: item.id, delta: delta));
    return item.quantity + delta;
  }
}

class _FakeAidDistributionService extends AidDistributionService {
  _FakeAidDistributionService({required StockService stockService})
    : _stock = stockService;

  final StockService _stock;
  final Map<String, List<AidDistribution>> _byHousehold = {};
  int _nextId = 1;

  @override
  Future<List<AidDistribution>> getRecentForHousehold(
    String householdCode, {
    int limit = 20,
  }) async {
    final entries = _byHousehold[householdCode] ?? const <AidDistribution>[];
    return entries.take(limit).toList();
  }

  @override
  Future<AidDistribution> logDistribution({
    required String householdCode,
    required String itemName,
    required int quantity,
    StockItem? stockItem,
    String? notes,
  }) async {
    if (stockItem != null) {
      await _stock.adjustStockQuantity(item: stockItem, delta: -quantity);
    }

    final entry = AidDistribution(
      id: 'dist-${_nextId++}',
      householdCode: householdCode,
      itemName: itemName,
      quantity: quantity,
      distributedAt: DateTime(2026, 12, 31, 10, _nextId),
      stockItemId: stockItem?.id,
      notes: notes,
    );

    _byHousehold.putIfAbsent(householdCode, () => []).insert(0, entry);
    return entry;
  }
}

void main() {
  testWidgets(
    'RQF-440 logs handouts separately across multiple anonymous households',
    (tester) async {
      final stock = _FakeStockService(const []);
      final distributions = _FakeAidDistributionService(stockService: stock);

      // Household 1: HH-8402
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AidDistributionSheet(
              householdCode: 'HH-8402',
              distributionService: distributions,
              stockService: stock,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No aid items logged for this household yet.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Aid item name'),
        'Hygiene kit',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Quantity'), '2');
      await tester.tap(find.text('Log Aid Handout'));
      await tester.pumpAndSettle();

      expect(find.text('2 × Hygiene kit'), findsOneWidget);

      // Household 2: HH-9105 should not see HH-8402's handout
      await tester.pumpWidget(
        MaterialApp(
          key: const ValueKey('second-household'),
          home: Scaffold(
            body: AidDistributionSheet(
              householdCode: 'HH-9105',
              distributionService: distributions,
              stockService: stock,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No aid items logged for this household yet.'),
        findsOneWidget,
      );
      expect(find.text('2 × Hygiene kit'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Aid item name'),
        'Baby formula',
      );
      await tester.enterText(find.widgetWithText(TextField, 'Quantity'), '1');
      await tester.tap(find.text('Log Aid Handout'));
      await tester.pumpAndSettle();

      expect(find.text('1 × Baby formula'), findsOneWidget);
      expect(find.text('2 × Hygiene kit'), findsNothing);
    },
  );

  testWidgets('RQF-440 rejects zero quantity', (tester) async {
    final stock = _FakeStockService(const []);
    final distributions = _FakeAidDistributionService(stockService: stock);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AidDistributionSheet(
            householdCode: 'HH-8402',
            distributionService: distributions,
            stockService: stock,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Aid item name'),
      'Water pack',
    );
    await tester.enterText(find.widgetWithText(TextField, 'Quantity'), '0');
    await tester.tap(find.text('Log Aid Handout'));
    await tester.pumpAndSettle();

    expect(find.text('Enter a valid quantity (1 or more).'), findsOneWidget);
  });

  testWidgets('RQF-440 shows why the database refused a handout', (
    tester,
  ) async {
    final stock = _FakeStockService(const []);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AidDistributionSheet(
            householdCode: 'HH-8402',
            distributionService: _RefusingAidService(stockService: stock),
            stockService: stock,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Aid item name'),
      'Blankets',
    );
    await tester.tap(find.text('Log Aid Handout'));
    await tester.pumpAndSettle();

    expect(find.text('Only 3 left in stock for Blankets.'), findsOneWidget);
  });
}

class _RefusingAidService extends _FakeAidDistributionService {
  _RefusingAidService({required super.stockService});

  @override
  Future<AidDistribution> logDistribution({
    required String householdCode,
    required String itemName,
    required int quantity,
    StockItem? stockItem,
    String? notes,
  }) async {
    throw const PostgrestException(
      message: 'Only 3 left in stock for Blankets.',
    );
  }
}
