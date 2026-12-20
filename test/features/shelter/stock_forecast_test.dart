import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/shelter/stock/widgets/emergency_restock_sheet.dart';
import 'package:resqflood_app/features/shelter/stock/widgets/stock_forecast_card.dart';
import 'package:resqflood_app/services/stock_forecast_service.dart';

/// 5 sample items, as the Edge Function returns them (soonest first).
List<Map<String, dynamic>> _sampleRows() => [
  for (final (i, name, qty, burn) in [
    (1, 'Rice', 50, 10.0),
    (2, 'Bottled Water', 100, 12.5),
    (3, 'Baby Formula', 40, 4.0),
    (4, 'Blankets', 60, 5.0),
    (5, 'First Aid Kits', 30, 2.8),
  ])
    {
      'stock_item_id': 'item-$i',
      'name': name,
      'category': 'Food and Water',
      'quantity': qty,
      'minimum_threshold': 10,
      'unit': 'pcs',
      'shelter_id': 'shelter-1',
      'organisation_id': 'org-1',
      'consumed_last_window': burn * 24,
      'burn_rate_per_hour': burn,
      'hours_left': qty / burn,
    },
];

class _Calls {
  int loads = 0;
  final List<Map<String, dynamic>> orders = [];
}

StockForecastService _service(
  _Calls calls, {
  List<Map<String, dynamic>>? rows,
  bool failLoad = false,
}) {
  return StockForecastService(
    forecastLoader: ({shelterId, windowHours = 24, thresholdHours = 12}) async {
      calls.loads++;
      if (failLoad) throw Exception('offline');
      return rows ?? _sampleRows();
    },
    orderWriter: (row) async {
      calls.orders.add(row);
      return 'order-${calls.orders.length}';
    },
  );
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('RQF-419 StockForecast model and service', () {
    test('reads one forecast row', () {
      final f = StockForecast.fromJson(_sampleRows().first);

      expect(f.stockItemId, 'item-1');
      expect(f.name, 'Rice');
      expect(f.quantity, 50);
      expect(f.burnRatePerHour, 10);
      expect(f.hoursLeft, 5);
      expect(f.isCritical, isTrue);
    });

    test('suggests 24 hours of use, at least 1', () {
      final f = StockForecast.fromJson(_sampleRows().first);
      expect(f.suggestedRestockQuantity(), 240);

      final tiny = StockForecast.fromJson({
        ..._sampleRows().first,
        'burn_rate_per_hour': 0.01,
      });
      expect(tiny.suggestedRestockQuantity(), 1);
    });

    test('fetchForecast returns all 5 sample items', () async {
      final calls = _Calls();
      final items = await _service(calls).fetchForecast(shelterId: 'shelter-1');

      expect(items.length, 5);
      expect(items.first.name, 'Rice');
      expect(calls.loads, 1);
    });

    test('the saved order never claims that anyone was notified', () {
      final forecast = StockForecast.fromJson(_sampleRows().first);
      final row = StockForecastService.buildOrderRow(
        forecast: forecast,
        quantity: 240,
        unit: 'kg',
        supplierContact: ' 0123456789 ',
        notes: ' Urgent ',
        userId: 'user-1',
      );

      expect(row['status'], 'dispatched');
      expect(row['item_name'], 'Rice');
      expect(row['quantity'], 240);
      expect(row['supplier_contact'], '0123456789');
      expect(row['notes'], 'Urgent');
      expect(row['supplier_notified'], isFalse);
      expect(row['command_notified'], isFalse);
      expect(row['notification_method'], 'pending');
      expect(row['created_by'], 'user-1');
      expect(row['organisation_id'], 'org-1');
      expect(row['shelter_id'], 'shelter-1');
      expect(row['stock_item_id'], 'item-1');
    });

    test('an empty supplier contact is saved as null', () {
      final row = StockForecastService.buildOrderRow(
        forecast: StockForecast.fromJson(_sampleRows().first),
        quantity: 5,
        unit: 'kg',
        supplierContact: '   ',
      );
      expect(row['supplier_contact'], isNull);
    });

    test('dispatch saves the order and rejects a quantity of 0', () async {
      final calls = _Calls();
      final service = _service(calls);
      final forecast = StockForecast.fromJson(_sampleRows().first);

      final id = await service.dispatchEmergencyRestockOrder(
        forecast: forecast,
        quantity: 100,
        unit: 'kg',
      );

      expect(id, 'order-1');
      expect(calls.orders.single['quantity'], 100);

      await expectLater(
        () => service.dispatchEmergencyRestockOrder(
          forecast: forecast,
          quantity: 0,
          unit: 'kg',
        ),
        throwsArgumentError,
      );
      expect(calls.orders.length, 1);
    });
  });

  group('RQF-419 StockForecastCard', () {
    testWidgets('lists 5 items with burn rate per hour and hours left', (
      tester,
    ) async {
      final calls = _Calls();
      await _pump(tester, StockForecastCard(service: _service(calls)));

      expect(find.text('5 critical (<12h)'), findsOneWidget);
      for (var i = 1; i <= 5; i++) {
        expect(find.byKey(Key('stock_forecast_row_item-$i')), findsOneWidget);
      }
      expect(find.text('Rice'), findsOneWidget);
      expect(find.text('5.0h left'), findsOneWidget);
      expect(
        find.text('In stock: 50 pcs · Burn rate: 10.00 pcs/hour'),
        findsOneWidget,
      );
    });

    testWidgets('says so when nothing is predicted to run out', (tester) async {
      await _pump(
        tester,
        StockForecastCard(service: _service(_Calls(), rows: const [])),
      );

      expect(find.byKey(const Key('stock_forecast_empty')), findsOneWidget);
    });

    testWidgets('shows a retry button when the forecast fails', (tester) async {
      final calls = _Calls();
      await _pump(
        tester,
        StockForecastCard(service: _service(calls, failLoad: true)),
      );

      expect(find.byKey(const Key('stock_forecast_error')), findsOneWidget);
      await tester.tap(find.byKey(const Key('stock_forecast_retry')));
      await tester.pumpAndSettle();
      expect(calls.loads, 2);
    });

    testWidgets('a parent rebuild does not ask for the forecast again', (
      tester,
    ) async {
      final calls = _Calls();
      final service = _service(calls);
      late StateSetter rebuild;

      await _pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return StockForecastCard(service: service);
          },
        ),
      );
      expect(calls.loads, 1);

      rebuild(() {});
      await tester.pumpAndSettle();
      rebuild(() {});
      await tester.pumpAndSettle();

      expect(calls.loads, 1);
    });
  });

  group('RQF-419 EmergencyRestockSheet', () {
    testWidgets('Dispatch saves the order and tells the truth about notices', (
      tester,
    ) async {
      final calls = _Calls();
      var dispatched = 0;
      await _pump(
        tester,
        StockForecastCard(
          service: _service(calls),
          onDispatched: () => dispatched++,
        ),
      );

      await tester.tap(find.byKey(const Key('stock_forecast_dispatch_item-1')));
      await tester.pumpAndSettle();

      expect(find.byType(EmergencyRestockSheet), findsOneWidget);
      // 10 per hour for 24 hours is suggested.
      expect(find.widgetWithText(TextField, '240'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('restock_supplier_field')),
        '0123456789',
      );
      await tester.tap(find.byKey(const Key('restock_dispatch_button')));
      await tester.pumpAndSettle();

      expect(calls.orders.length, 1);
      final order = calls.orders.single;
      expect(order['item_name'], 'Rice');
      expect(order['quantity'], 240);
      expect(order['supplier_contact'], '0123456789');
      expect(order['status'], 'dispatched');
      expect(order['command_notified'], isFalse);
      expect(order['supplier_notified'], isFalse);

      expect(dispatched, 1);
      expect(find.byType(EmergencyRestockSheet), findsNothing);
      expect(
        find.textContaining('not contacted automatically'),
        findsOneWidget,
      );
      // The card asked for a fresh forecast after the order.
      expect(calls.loads, 2);
    });

    testWidgets('a quantity of 0 is refused and nothing is saved', (
      tester,
    ) async {
      final calls = _Calls();
      await _pump(tester, StockForecastCard(service: _service(calls)));

      await tester.tap(find.byKey(const Key('stock_forecast_dispatch_item-1')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('restock_qty_field')), '0');
      await tester.tap(find.byKey(const Key('restock_dispatch_button')));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid quantity.'), findsOneWidget);
      expect(calls.orders, isEmpty);
      expect(find.byType(EmergencyRestockSheet), findsOneWidget);
    });
  });
}
