// RQF-417: search, categories, Low Stock Only toggle and LOW STOCK tag.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/stock/stock_screen.dart';
import 'package:resqflood_app/features/shelter/stock/widgets/inventory_item_tile.dart';
import 'package:resqflood_app/models/stock_item.dart';
import 'package:resqflood_app/services/stock_service.dart';

class _FakeStockService extends StockService {
  _FakeStockService(this.items);
  final List<StockItem> items;

  @override
  Stream<List<StockItem>> getStockStream() => Stream.value(items);
}

StockItem _item(String name, String category, int qty, int min) => StockItem(
  id: name,
  name: name,
  category: category,
  quantity: qty,
  minimumThreshold: min,
  unit: 'pcs',
);

// A small version of the 20 sample items: 3 are below the minimum.
final _items = [
  _item('Rice', 'Food and Water', 500, 100),
  _item('Canned Food', 'Food and Water', 50, 200), // low
  _item('Baby Formula', 'Infant Care', 80, 30),
  _item('Diapers (Baby)', 'Infant Care', 10, 50), // low
  _item('First Aid Kits', 'Medical', 40, 10),
  _item('Blankets', 'Shelter', 250, 100),
  _item('Soap', 'Hygiene', 50, 100), // low
  _item('Flashlights', 'Power and Light', 80, 20),
];

Future<void> _open(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StockScreen(stockService: _FakeStockService(_items)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('RQF-417 StockItem', () {
    test('is low only when the quantity is below the minimum', () {
      expect(_item('a', 'x', 9, 10).isLowStock, isTrue);
      expect(_item('a', 'x', 10, 10).isLowStock, isFalse);
      expect(_item('a', 'x', 11, 10).isLowStock, isFalse);
    });

    test('reads the real database column low_threshold', () {
      final item = StockItem.fromJson({
        'id': '1',
        'name': 'Soap',
        'category': 'Hygiene',
        'quantity': 50,
        'low_threshold': 100,
        'minimum_threshold': 0, // old copy, must not win
        'unit': 'bars',
      });
      expect(item.minimumThreshold, 100);
      expect(item.isLowStock, isTrue);
    });

    test('falls back to minimum_threshold, and numeric values from the DB', () {
      final item = StockItem.fromJson({
        'id': '1',
        'name': 'Soap',
        'quantity': 50.000,
        'minimum_threshold': 60,
      });
      expect(item.quantity, 50);
      expect(item.minimumThreshold, 60);
      expect(item.category, 'Other');
    });
  });

  group('RQF-417 inventory tile', () {
    testWidgets('shows the LOW STOCK tag only for low items', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                InventoryItemTile(item: _item('Low one', 'Medical', 1, 5)),
                InventoryItemTile(item: _item('Fine one', 'Medical', 9, 5)),
              ],
            ),
          ),
        ),
      );

      expect(find.text('LOW STOCK'), findsOneWidget);
      expect(find.text('Min: 5'), findsNWidgets(2));
    });
  });

  group('RQF-417 stock screen filters', () {
    testWidgets('lists every item and 3 LOW STOCK tags', (tester) async {
      await _open(tester);
      expect(find.byType(InventoryItemTile), findsNWidgets(8));
      expect(find.text('LOW STOCK'), findsNWidgets(3));
    });

    testWidgets('search by name ignores letter case', (tester) async {
      await _open(tester);
      await tester.enterText(find.byType(TextField), 'RICE');
      await tester.pumpAndSettle();
      expect(find.byType(InventoryItemTile), findsOneWidget);
      expect(find.text('Rice'), findsOneWidget);
    });

    testWidgets('a category chip shows only that category', (tester) async {
      await _open(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Infant Care'));
      await tester.pumpAndSettle();
      expect(find.byType(InventoryItemTile), findsNWidgets(2));
      expect(find.text('Rice'), findsNothing);
    });

    testWidgets('Low Stock Only keeps the 3 low items', (tester) async {
      await _open(tester);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.byType(InventoryItemTile), findsNWidgets(3));
      expect(find.text('Canned Food'), findsOneWidget);
      expect(find.text('Diapers (Baby)'), findsOneWidget);
      expect(find.text('Soap'), findsOneWidget);
    });

    testWidgets('category and Low Stock Only work together', (tester) async {
      await _open(tester);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Food and Water'));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.byType(InventoryItemTile), findsOneWidget);
      expect(find.text('Canned Food'), findsOneWidget);
    });

    testWidgets('shows a message when nothing matches', (tester) async {
      await _open(tester);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(
        find.text('No items found matching your filters.'),
        findsOneWidget,
      );
    });
  });
}
