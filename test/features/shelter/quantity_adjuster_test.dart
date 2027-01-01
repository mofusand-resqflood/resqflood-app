// RQF-418: -10 / +10 / typed stock quantity, no negatives, LOW STOCK tag.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/stock/widgets/inventory_item_tile.dart';
import 'package:resqflood_app/features/shelter/stock/widgets/quantity_adjuster.dart';
import 'package:resqflood_app/models/stock_item.dart';
import 'package:resqflood_app/services/stock_service.dart';

/// Acts like the database function: it keeps the quantity, refuses a
/// negative result and records each movement with its reason.
class _FakeStockService extends StockService {
  _FakeStockService(this.quantity);

  int quantity;
  final movements = <({int delta, String reason})>[];

  @override
  Future<int> adjustStockQuantity({
    required StockItem item,
    required int delta,
  }) async {
    if (quantity + delta < 0) throw Exception('Quantity cannot be negative.');
    quantity += delta;
    movements.add((delta: delta, reason: delta > 0 ? 'received' : 'issued'));
    return quantity;
  }

  @override
  Future<int> setStockQuantity({
    required StockItem item,
    required int newQuantity,
  }) async {
    if (newQuantity < 0) throw Exception('Quantity cannot be negative.');
    final delta = newQuantity - quantity;
    quantity = newQuantity;
    if (delta != 0) movements.add((delta: delta, reason: 'adjustment'));
    return quantity;
  }
}

StockItem _item(int quantity, {int min = 10}) => StockItem(
  id: 'rice',
  name: 'Rice',
  category: 'Food and Water',
  quantity: quantity,
  minimumThreshold: min,
  unit: 'kg',
);

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

void main() {
  group('StockService.parseQuantity', () {
    test('accepts whole numbers from 0 up', () {
      expect(StockService.parseQuantity('0'), 0);
      expect(StockService.parseQuantity(' 75 '), 75);
    });

    test('refuses empty, text, decimals, negatives and huge numbers', () {
      for (final bad in ['', '  ', 'abc', '12.5', '-1', '-100', '2000000']) {
        expect(
          () => StockService.parseQuantity(bad),
          throwsException,
          reason: bad,
        );
      }
    });
  });

  group('QuantityAdjuster', () {
    testWidgets('the buttons send -10 and +10', (tester) async {
      final steps = <int>[];
      await _pump(
        tester,
        QuantityAdjuster(
          quantity: 25,
          unit: 'kg',
          onStep: (d) async => steps.add(d),
          onSet: (_) async {},
        ),
      );

      await tester.tap(find.byKey(const Key('quantity_adjuster_plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quantity_adjuster_minus')));
      await tester.pumpAndSettle();

      expect(steps, [10, -10]);
    });

    testWidgets('-10 is off when it would go below zero', (tester) async {
      await _pump(
        tester,
        QuantityAdjuster(
          quantity: 5,
          unit: 'kg',
          onStep: (_) async {},
          onSet: (_) async {},
        ),
      );

      final minus = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('-10'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(minus.onPressed, isNull);
    });

    testWidgets('a typed number is sent when it is valid', (tester) async {
      final sets = <int>[];
      await _pump(
        tester,
        QuantityAdjuster(
          quantity: 25,
          unit: 'kg',
          onStep: (_) async {},
          onSet: (v) async => sets.add(v),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('quantity_adjuster_field')),
        '75',
      );
      await tester.tap(find.byKey(const Key('quantity_adjuster_set_button')));
      await tester.pumpAndSettle();

      expect(sets, [75]);
    });

    testWidgets('a negative, empty or text value is blocked', (tester) async {
      final sets = <int>[];
      await _pump(
        tester,
        QuantityAdjuster(
          quantity: 25,
          unit: 'kg',
          onStep: (_) async {},
          onSet: (v) async => sets.add(v),
        ),
      );
      final field = find.byKey(const Key('quantity_adjuster_field'));
      final set = find.byKey(const Key('quantity_adjuster_set_button'));

      await tester.enterText(field, '-5');
      await tester.tap(set);
      await tester.pumpAndSettle();
      expect(find.text('Quantity cannot be negative.'), findsOneWidget);

      await tester.enterText(field, '');
      await tester.tap(set);
      await tester.pumpAndSettle();
      expect(find.text('Enter a quantity.'), findsOneWidget);

      await tester.enterText(field, 'abc');
      await tester.tap(set);
      await tester.pumpAndSettle();
      expect(find.text('Enter a whole number.'), findsOneWidget);

      expect(sets, isEmpty);
    });

    testWidgets('an error from saving is shown', (tester) async {
      await _pump(
        tester,
        QuantityAdjuster(
          quantity: 25,
          unit: 'kg',
          onStep: (_) async => throw Exception('You cannot change stock.'),
          onSet: (_) async {},
        ),
      );

      await tester.tap(find.byKey(const Key('quantity_adjuster_plus')));
      await tester.pumpAndSettle();

      expect(find.text('You cannot change stock.'), findsOneWidget);
    });
  });

  group('Stock item tile and LOW STOCK', () {
    testWidgets('the list tag follows the quantity from the stock stream', (
      tester,
    ) async {
      await _pump(tester, InventoryItemTile(item: _item(12)));
      expect(find.text('LOW STOCK'), findsNothing);

      await _pump(tester, InventoryItemTile(item: _item(2)));
      expect(find.text('LOW STOCK'), findsOneWidget);
    });

    testWidgets('-10 and +10 change the quantity and the LOW STOCK tag', (
      tester,
    ) async {
      final service = _FakeStockService(12);
      await _pump(
        tester,
        InventoryItemTile(item: _item(12), stockService: service),
      );

      await tester.tap(find.text('Rice'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stock_sheet_low_stock')), findsNothing);
      expect(find.text('Current: 12 kg'), findsOneWidget);

      // 12 - 10 = 2, below the minimum of 10.
      await tester.tap(find.byKey(const Key('quantity_adjuster_minus')));
      await tester.pumpAndSettle();
      expect(find.text('Current: 2 kg'), findsOneWidget);
      expect(find.byKey(const Key('stock_sheet_low_stock')), findsOneWidget);

      // 2 + 10 = 12, back above the minimum.
      await tester.tap(find.byKey(const Key('quantity_adjuster_plus')));
      await tester.pumpAndSettle();
      expect(find.text('Current: 12 kg'), findsOneWidget);
      expect(find.byKey(const Key('stock_sheet_low_stock')), findsNothing);

      expect(service.movements.map((m) => m.delta), [-10, 10]);
      expect(service.movements.map((m) => m.reason), ['issued', 'received']);
    });

    testWidgets('a typed total is saved as an adjustment', (tester) async {
      final service = _FakeStockService(50);
      await _pump(
        tester,
        InventoryItemTile(item: _item(50), stockService: service),
      );

      await tester.tap(find.text('Rice'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('quantity_adjuster_field')),
        '4',
      );
      await tester.tap(find.byKey(const Key('quantity_adjuster_set_button')));
      await tester.pumpAndSettle();

      expect(find.text('Current: 4 kg'), findsOneWidget);
      expect(find.byKey(const Key('stock_sheet_low_stock')), findsOneWidget);
      expect(service.movements.single.delta, -46);
      expect(service.movements.single.reason, 'adjustment');
    });

    testWidgets('a negative total saves nothing', (tester) async {
      final service = _FakeStockService(50);
      await _pump(
        tester,
        InventoryItemTile(item: _item(50), stockService: service),
      );

      await tester.tap(find.text('Rice'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('quantity_adjuster_field')),
        '-3',
      );
      await tester.tap(find.byKey(const Key('quantity_adjuster_set_button')));
      await tester.pumpAndSettle();

      expect(find.text('Quantity cannot be negative.'), findsOneWidget);
      expect(service.quantity, 50);
      expect(service.movements, isEmpty);
    });
  });
}
