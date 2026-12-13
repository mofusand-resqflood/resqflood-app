import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/models/offline_item.dart';
import 'package:resqflood_app/services/sos_service.dart';

SosService _service({String? userId = 'resident-123'}) {
  return SosService.forTesting(
    currentUserId: () => userId,
    addToQueue: ({
      required String requestType,
      required String payload,
      String? clientId,
    }) async => 1,
    getAllItems: () async => <OfflineItem>[],
    syncPendingItems: () async {},
  );
}

void main() {
  group('RQF-317 closeActiveRequest', () {
    test(
      'Safe at Home sends home, expects cancelled, returns no token',
      () async {
        String? calledFunction;
        Map<String, dynamic>? calledParams;

        final token = await _service().closeActiveRequest(
          requestId: 'req-1',
          arrivedAtPps: false,
          rpc: (function, params) async {
            calledFunction = function;
            calledParams = params;
            return {'request_id': 'req-1', 'status': 'cancelled'};
          },
        );

        expect(token, isNull);
        expect(calledFunction, 'resident_close_request');
        expect(calledParams, {
          'p_request_id': 'req-1',
          'p_destination': 'home',
        });
      },
    );

    test(
      'Arrived at PPS sends pps, expects closed, returns the token',
      () async {
        Map<String, dynamic>? calledParams;

        final token = await _service().closeActiveRequest(
          requestId: 'req-2',
          arrivedAtPps: true,
          rpc: (function, params) async {
            calledParams = params;
            return {
              'request_id': 'req-2',
              'status': 'closed',
              'pass_token': 'token-abc',
            };
          },
        );

        expect(token, 'token-abc');
        expect(calledParams?['p_destination'], 'pps');
      },
    );

    test('throws when the server returns the wrong status', () async {
      expect(
        _service().closeActiveRequest(
          requestId: 'req-3',
          arrivedAtPps: false,
          rpc: (_, _) async => {'status': 'closed'},
        ),
        throwsStateError,
      );
    });

    test('throws when the PPS pass token is missing', () async {
      expect(
        _service().closeActiveRequest(
          requestId: 'req-4',
          arrivedAtPps: true,
          rpc: (_, _) async => {'status': 'closed', 'pass_token': null},
        ),
        throwsStateError,
      );
    });

    test('throws when the user is signed out', () async {
      var rpcCalled = false;

      await expectLater(
        _service(userId: null).closeActiveRequest(
          requestId: 'req-5',
          arrivedAtPps: false,
          rpc: (_, _) async {
            rpcCalled = true;
            return {'status': 'cancelled'};
          },
        ),
        throwsStateError,
      );

      expect(rpcCalled, isFalse);
    });

    test('throws when the request ID is empty', () async {
      expect(
        _service().closeActiveRequest(
          requestId: '  ',
          arrivedAtPps: false,
          rpc: (_, _) async => {'status': 'cancelled'},
        ),
        throwsArgumentError,
      );
    });
  });
}
