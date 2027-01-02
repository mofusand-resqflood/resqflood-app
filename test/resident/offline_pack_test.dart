// RQF-332: Download my area for offline use.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:resqflood_app/features/resident/offline/download_my_area_screen.dart';
import 'package:resqflood_app/models/blocked_road.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/offline_pack_service.dart';

const _center = LatLng(3.0738, 101.5183);

Shelter _shelter(String id, double lat, double lng) => Shelter(
      id: id,
      name: 'Shelter $id',
      address: 'Address $id',
      latitude: lat,
      longitude: lng,
      capacity: 100,
      currentOccupancy: 40,
      status: 'open',
    );

BlockedRoad _road(String id, double lat, double lng) => BlockedRoad(
      id: id,
      roadName: 'Road $id',
      note: 'Flooded',
      latitude: lat,
      longitude: lng,
      status: 'verified',
    );

/// In-memory stand-in for Supabase and the tile server.
class FakeRemote implements OfflinePackRemote {
  bool offline = false;
  bool failShelters = false;
  Uint8List? serverModel;
  int tileCalls = 0;
  Completer<void>? holdTiles;

  final shelters = [
    _shelter('near', 3.075, 101.52),
    _shelter('far', 3.5, 101.9), // outside every radius we test
  ];
  final roads = [_road('r1', 3.07, 101.515)];

  void _check() {
    if (offline) throw const SocketException('No internet');
  }

  @override
  Future<List<Shelter>> fetchShelters(OfflineArea area) async {
    _check();
    if (failShelters) throw Exception('server error');
    return shelters;
  }

  @override
  Future<List<BlockedRoad>> fetchBlockedRoads(OfflineArea area) async {
    _check();
    return roads;
  }

  @override
  Future<Uint8List> downloadTile(OfflineTile tile) async {
    tileCalls++;
    if (holdTiles != null) await holdTiles!.future;
    _check();
    return Uint8List.fromList(List.filled(100, 1));
  }

  @override
  Future<Uint8List?> downloadDepthModel() async {
    _check();
    return serverModel;
  }
}

OfflinePackService _service(Directory dir, FakeRemote remote) =>
    OfflinePackService(
      remote: remote,
      baseDirectory: () async => dir,
      safetyTipsBuilder: () => [
        {'id': 'tip1', 'category': 'general', 'textEn': 'A', 'textMs': 'A'},
        {'id': 'tip2', 'category': 'general', 'textEn': 'B', 'textMs': 'B'},
      ],
      topicsLoader: () async => [
        {'id': 'pets', 'title_en': 'Pets'},
      ],
      bundledModelLoader: () async => Uint8List(0), // placeholder asset
    );

const _area = OfflineArea(center: _center, radiusKm: 2, label: 'Test area');

void main() {
  late Directory dir;
  late FakeRemote remote;
  late OfflinePackService service;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rqf332_');
    remote = FakeRemote();
    service = _service(dir, remote);
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  group('planFor', () {
    test('covers the area for every zoom level', () {
      final plan = service.planFor(_area);
      expect(plan.minZoom, 12);
      expect(plan.maxZoom, 15);
      expect(plan.tiles, isNotEmpty);
      expect(plan.tiles.map((t) => t.z).toSet(), {12, 13, 14, 15});
      expect(plan.estimatedBytes, greaterThan(0));
    });

    test('large area drops detail to stay under the tile limit', () {
      const big = OfflineArea(center: _center, radiusKm: 40, label: 'Big');
      final plan = service.planFor(big);
      expect(plan.tiles.length, lessThanOrEqualTo(OfflinePackService.maxTiles));
      expect(plan.maxZoom, lessThan(15));
    });
  });

  group('download', () {
    test('saves map, shelters, roads, tips, topics and model', () async {
      final plan = service.planFor(_area);
      final progress = <OfflinePackProgress>[];

      final manifest =
          await service.download(plan, onProgress: progress.add);

      // Progress goes up and ends at 100%.
      expect(progress.first.fraction, 0);
      expect(progress.last.fraction, 1);
      expect(progress.last.stage, OfflinePackStage.done);
      expect(
        progress.map((p) => p.stage),
        containsAll([
          OfflinePackStage.mapTiles,
          OfflinePackStage.shelters,
          OfflinePackStage.blockedRoads,
          OfflinePackStage.safetyTips,
          OfflinePackStage.topics,
          OfflinePackStage.depthModel,
        ]),
      );

      expect(manifest.tileCount, plan.tiles.length);
      expect(manifest.failedTileCount, 0);
      expect(manifest.shelterCount, 1, reason: 'far shelter is filtered');
      expect(manifest.blockedRoadCount, 1);
      expect(manifest.safetyTipCount, 2);
      expect(manifest.topicCount, 1);
      expect(manifest.depthModelSource, DepthModelSource.bundled);
      expect(manifest.depthModelValid, isFalse);
      expect(manifest.totalBytes, greaterThan(0));
      expect(await service.packSizeBytes(), manifest.totalBytes);

      final tile = plan.tiles.first;
      final pack = (await service.packDirectory())!;
      expect(
        File('${pack.path}/tiles/${tile.z}/${tile.x}/${tile.y}.png')
            .existsSync(),
        isTrue,
      );
      expect(Directory('${dir.path}/offline_pack_tmp').existsSync(), isFalse);
    });

    test('saved pack can be read with no internet', () async {
      await service.download(service.planFor(_area));
      remote.offline = true;

      final manifest = await service.loadManifest();
      expect(manifest, isNotNull);
      expect(manifest!.area.label, 'Test area');
      expect((await service.loadShelters()).single.id, 'near');
      expect((await service.loadBlockedRoads()).single.roadName, 'Road r1');
      expect((await service.loadSafetyTips()).length, 2);
      expect((await service.loadTopics()).single['id'], 'pets');
      expect(await service.depthModelFile(), isNotNull);
    });

    test('uses the server depth model when there is one', () async {
      remote.serverModel = Uint8List.fromList(
        [0, 0, 0, 0, 0x54, 0x46, 0x4C, 0x33, 1, 2, 3],
      );
      final manifest = await service.download(service.planFor(_area));
      expect(manifest.depthModelSource, DepthModelSource.server);
      expect(manifest.depthModelValid, isTrue);
      expect(manifest.depthModelBytes, 11);
    });

    test('a failed download keeps the old pack', () async {
      final first = await service.download(service.planFor(_area));

      remote.failShelters = true;
      await expectLater(
        service.download(service.planFor(_area)),
        throwsA(isA<OfflinePackException>()),
      );

      final manifest = await service.loadManifest();
      expect(manifest!.createdAt, first.createdAt);
      expect(Directory('${dir.path}/offline_pack_tmp').existsSync(), isFalse);
    });

    test('no internet gives a friendly error and saves nothing', () async {
      remote.offline = true;
      await expectLater(
        service.download(service.planFor(_area)),
        throwsA(isA<OfflinePackException>()),
      );
      expect(await service.loadManifest(), isNull);
    });

    test('cancel stops the download and saves nothing', () async {
      remote.holdTiles = Completer<void>();
      final future = service.download(service.planFor(_area));
      await Future<void>.delayed(Duration.zero);
      expect(service.isDownloading, isTrue);

      service.cancel();
      remote.holdTiles!.complete();

      await expectLater(future, throwsA(isA<OfflinePackCancelled>()));
      expect(await service.loadManifest(), isNull);
      expect(service.isDownloading, isFalse);
    });
  });

  group('delete', () {
    test('removes the pack and reports the freed size', () async {
      final manifest = await service.download(service.planFor(_area));
      final freed = await service.deletePack();

      expect(freed, manifest.totalBytes);
      expect(await service.loadManifest(), isNull);
      expect(await service.packDirectory(), isNull);
      expect(await service.packSizeBytes(), 0);
    });

    test('deleting when nothing is saved is safe', () async {
      expect(await service.deletePack(), 0);
    });
  });

  group('DownloadMyAreaScreen', () {
    /// Lets real file work run until [done] is true (or about 10 s).
    Future<void> settle(WidgetTester tester, bool Function() done) async {
      for (var i = 0; i < 1000 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    bool shows(String key) => find.byKey(Key(key)).evaluate().isNotEmpty;

    Widget app() => MaterialApp(
          home: DownloadMyAreaScreen(
            service: service,
            locate: () async => _center,
          ),
        );

    testWidgets('downloads, shows size, then deletes', (tester) async {
      await tester.pumpWidget(app());
      await settle(tester, () => shows('downloadAreaChooseCard'));

      expect(find.byKey(const Key('downloadAreaChooseCard')), findsOneWidget);
      expect(find.byKey(const Key('downloadAreaEstimate')), findsOneWidget);
      expect(find.byKey(const Key('downloadAreaSavedCard')), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('downloadAreaStartButton')),
      );
      await tester.tap(find.byKey(const Key('downloadAreaStartButton')));
      await settle(tester, () => shows('downloadAreaSavedCard'));

      expect(find.byKey(const Key('downloadAreaSavedCard')), findsOneWidget);
      expect(find.byKey(const Key('downloadAreaSavedSize')), findsOneWidget);
      expect(find.textContaining('Area saved'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('downloadAreaDeleteButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('downloadAreaDeleteButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('downloadAreaConfirmDelete')));
      await settle(tester, () => !shows('downloadAreaSavedCard'));

      expect(find.byKey(const Key('downloadAreaSavedCard')), findsNothing);
      expect(find.textContaining('Downloaded area deleted'), findsOneWidget);
      expect(await tester.runAsync(service.loadManifest), isNull);
    });

    testWidgets('shows progress while downloading and can cancel',
        (tester) async {
      remote.holdTiles = Completer<void>();
      await tester.pumpWidget(app());
      await settle(tester, () => shows('downloadAreaChooseCard'));

      await tester.ensureVisible(
        find.byKey(const Key('downloadAreaStartButton')),
      );
      await tester.tap(find.byKey(const Key('downloadAreaStartButton')));
      await settle(
        tester,
        () => find.text('Downloading map tiles').evaluate().isNotEmpty,
      );

      expect(find.byKey(const Key('downloadAreaProgressCard')), findsOneWidget);
      expect(find.textContaining('Downloading map tiles'), findsOneWidget);
      expect(find.textContaining('saved'), findsWidgets);

      await tester.tap(find.byKey(const Key('downloadAreaCancelButton')));
      remote.holdTiles!.complete();
      await settle(tester, () => shows('downloadAreaNotice'));

      expect(find.textContaining('Download cancelled'), findsOneWidget);
      expect(find.byKey(const Key('downloadAreaSavedCard')), findsNothing);
    });

    testWidgets('shows an error when there is no internet', (tester) async {
      remote.offline = true;
      await tester.pumpWidget(app());
      await settle(tester, () => shows('downloadAreaChooseCard'));

      await tester.ensureVisible(
        find.byKey(const Key('downloadAreaStartButton')),
      );
      await tester.tap(find.byKey(const Key('downloadAreaStartButton')));
      await settle(tester, () => shows('downloadAreaError'));

      expect(find.byKey(const Key('downloadAreaError')), findsOneWidget);
      expect(find.byKey(const Key('downloadAreaSavedCard')), findsNothing);
    });
  });
}