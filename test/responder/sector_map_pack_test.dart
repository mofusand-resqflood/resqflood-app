// ResQFlood | First Responder | Testing
//
// RQF-386: download my sector's offline map.
//  * the sector comes from the responder's station
//  * tiles for zoom 10 to 15, within the tile server limit
//  * shelters and road status are saved on the phone, with progress
//  * the pack can be deleted, and a failed download keeps the old pack
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:resqflood_app/features/responder/offline/sector_map_pack_screen.dart';
import 'package:resqflood_app/models/road_status.dart';
import 'package:resqflood_app/models/shelter.dart';
import 'package:resqflood_app/services/sector_pack_service.dart';

const _station = SectorStation(
  id: 'st-1',
  name: 'Balai Bomba Shah Alam',
  code: 'BBSA',
  latitude: 3.0738,
  longitude: 101.5183,
);

SectorArea _area({double radiusKm = 5}) => SectorArea(
  stationId: _station.id,
  stationName: _station.name,
  centerLat: _station.latitude!,
  centerLng: _station.longitude!,
  radiusKm: radiusKm,
);

class FakeRemote implements SectorPackRemote {
  FakeRemote({this.station = _station, this.failTiles = false});

  SectorStation? station;
  bool failTiles;
  int tileCalls = 0;
  bool stationFails = false;
  bool badKey = false;

  @override
  Duration? get tileCacheTime => null;

  @override
  Future<SectorStation?> fetchMyStation() async {
    if (stationFails) throw const SocketException('offline');
    return station;
  }

  @override
  Future<List<Shelter>> fetchShelters(SectorArea area) async => [
    Shelter(
      id: 'sh-1',
      name: 'Dewan Seri Muda',
      address: 'Seksyen 25',
      latitude: 3.07,
      longitude: 101.52,
      capacity: 200,
      currentOccupancy: 50,
      status: 'open',
    ),
  ];

  @override
  Future<List<RoadStatus>> fetchRoads(SectorArea area) async => [
    const RoadStatus(
      id: 'rd-1',
      roadName: 'Jalan Kebun',
      status: 'verified',
      waterLevel: 'High (Impassable)',
      latitude: 3.06,
      longitude: 101.51,
    ),
    const RoadStatus(
      id: 'rd-2',
      roadName: 'Persiaran Sukan',
      status: 'pending',
      latitude: 3.08,
      longitude: 101.53,
    ),
  ];

  @override
  Future<Uint8List> downloadTile(SectorTile tile) async {
    tileCalls++;
    if (badKey) throw const SectorTileKeyException();
    if (failTiles) throw const SocketException('offline');
    return Uint8List.fromList([137, 80, 78, 71, tile.z, tile.x % 256]);
  }
}

void main() {
  group('tile plan', () {
    test('tile numbers match the slippy map formula', () {
      // Shah Alam at zoom 10.
      expect(SectorTile.xFor(101.5183, 10), 800);
      expect(SectorTile.yFor(3.0738, 10), 503);
    });

    test('covers zoom 10 to 15', () {
      final plan = SectorPackService.plan(_area());
      final zooms = plan.tiles.map((t) => t.z).toSet();
      expect(zooms, {10, 11, 12, 13, 14, 15});
      expect(plan.minZoom, 10);
      expect(plan.maxZoom, 15);
    });

    test('keeps zoom 13+ within the tile limit', () {
      for (final km in SectorPackService.radiusChoicesKm) {
        final plan = SectorPackService.plan(
          _area(radiusKm: km),
          highZoomLimit: 250,
        );
        expect(plan.highZoomTileCount, lessThanOrEqualTo(250), reason: '$km');
        expect(plan.tiles.toSet().length, plan.tiles.length);
      }
    });

    test('a big sector trims only the detailed zooms', () {
      final plan = SectorPackService.plan(
        _area(radiusKm: 15),
        highZoomLimit: 250,
      );
      expect(plan.detailTrimmed, isTrue);
      expect(plan.detailRadiusKm, lessThan(15));
      // Zoom 10 to 12 still cover the whole sector.
      final z12 = plan.tiles.where((t) => t.z == 12).length;
      expect(z12, SectorTile.forArea(_area(radiusKm: 15), 12).length);
    });
  });

  group('download and delete', () {
    late Directory base;

    setUp(() async {
      base = await Directory.systemTemp.createTemp('sector_pack_test');
    });

    tearDown(() async {
      if (await base.exists()) await base.delete(recursive: true);
    });

    var clock = DateTime(2026, 12, 21, 14, 30);
    setUp(() => clock = DateTime(2026, 12, 21, 14, 30));

    SectorPackService service(FakeRemote remote, {String key = 'test-key'}) =>
        SectorPackService(
          remote: remote,
          baseDirectory: () async => base,
          now: () => clock,
          apiKey: key,
        );

    test('saves tiles, shelters and roads with progress', () async {
      final remote = FakeRemote();
      final s = service(remote);
      final progress = <SectorPackProgress>[];

      final manifest = await s.download(_area(), onProgress: progress.add);
      final plan = SectorPackService.plan(_area());

      expect(manifest.tileCount, plan.tiles.length);
      expect(manifest.failedTileCount, 0);
      expect(manifest.shelterCount, 1);
      expect(manifest.roadCount, 2);
      expect(manifest.minZoom, 10);
      expect(manifest.maxZoom, 15);

      // Progress goes up to 100%.
      expect(progress, isNotEmpty);
      expect(progress.last.fraction, 1.0);
      expect(
        progress.map((p) => p.step),
        containsAll(['Shelters', 'Road status', 'Map tiles']),
      );

      // Tiles are saved.
      expect(await s.readTile(plan.tiles.first), isNotNull);
      expect((await s.loadTiles()).length, plan.tiles.length);

      final loaded = await s.loadManifest();
      expect(loaded!.area.stationName, _station.name);
      expect((await s.loadShelters()).single.name, 'Dewan Seri Muda');
      final roads = await s.loadRoads();
      expect(roads.length, 2);
      expect(roads.first.isImpassable, isTrue);
      expect(await s.packSizeBytes(), greaterThan(0));
    });

    test('updating reuses saved tiles instead of downloading again', () async {
      final remote = FakeRemote();
      final s = service(remote);
      await s.download(_area());
      final firstCalls = remote.tileCalls;

      await s.download(_area());
      expect(remote.tileCalls, firstCalls);
    });

    test('tiles older than 7 days are downloaded again', () async {
      final remote = FakeRemote();
      final s = service(remote);
      final first = await s.download(_area());
      final firstCalls = remote.tileCalls;

      clock = clock.add(const Duration(days: 8));
      expect(first.tilesExpired(clock), isTrue);
      final second = await s.download(_area());
      expect(remote.tileCalls, firstCalls * 2);
      expect(second.tilesExpired(clock), isFalse);
    });

    test('reused tiles keep their first download date', () async {
      final s = service(FakeRemote());
      final first = await s.download(_area());

      clock = clock.add(const Duration(days: 3));
      final second = await s.download(_area());
      expect(second.tilesFetchedAt, first.tilesFetchedAt);
    });

    test('no API key means no tile download', () async {
      final remote = FakeRemote();
      await expectLater(
        service(remote, key: '').download(_area()),
        throwsA(isA<SectorPackException>()),
      );
      expect(remote.tileCalls, 0);
    });

    test('a refused API key stops the download at once', () async {
      final remote = FakeRemote()..badKey = true;
      final s = service(remote);
      await expectLater(
        s.download(_area()),
        throwsA(isA<SectorTileKeyException>()),
      );
      expect(remote.tileCalls, lessThanOrEqualTo(2));
      expect(await s.packSizeBytes(), 0);
    });

    test('delete removes the pack', () async {
      final s = service(FakeRemote());
      await s.download(_area());

      final freed = await s.deletePack();
      expect(freed, greaterThan(0));
      expect(await s.packSizeBytes(), 0);
      expect(await s.loadManifest(), isNull);
      expect(await s.loadShelters(), isEmpty);
    });

    test('a failed download keeps the old pack', () async {
      final remote = FakeRemote();
      final s = service(remote);
      await s.download(_area());

      remote.failTiles = true;
      await expectLater(
        s.download(_area(radiusKm: 10)),
        throwsA(isA<SectorPackException>()),
      );

      final manifest = await s.loadManifest();
      expect(manifest!.area.radiusKm, 5);
    });

    test('cancel stops and keeps no half pack', () async {
      final s = service(FakeRemote());
      var calls = 0;
      await expectLater(
        s.download(_area(), isCancelled: () => ++calls > 5),
        throwsA(isA<SectorPackCancelled>()),
      );
      expect(await s.packSizeBytes(), 0);
    });
  });

  group('sector map pack screen', () {
    Future<void> pumpScreen(WidgetTester tester, SectorPackService s) async {
      // A tall screen so the whole list fits.
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(home: SectorMapPackScreen(service: s)),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the station sector and no pack yet', (tester) async {
      await pumpScreen(tester, FakeScreenService());

      expect(
        find.text('Station: Balai Bomba Shah Alam (BBSA)'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sector_plan_summary')), findsOneWidget);
      expect(find.byKey(const Key('sector_no_pack')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('sector_download_button')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('no API key disables download', (tester) async {
      await pumpScreen(tester, FakeScreenService(key: ''));

      expect(find.byKey(const Key('sector_no_key')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('sector_download_button')),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('no station shows a clear message', (tester) async {
      await pumpScreen(tester, FakeScreenService(station: null));

      expect(find.byKey(const Key('sector_station_error')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('sector_download_button')),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets('download shows progress, then the saved pack', (tester) async {
      final s = FakeScreenService();
      await pumpScreen(tester, s);

      await tester.tap(find.byKey(const Key('sector_download_button')));
      await tester.pump();
      expect(find.byKey(const Key('sector_progress_card')), findsOneWidget);
      expect(find.text('Downloading...  Map tiles 50 of 100'), findsOneWidget);

      s.finishDownload();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sector_progress_card')), findsNothing);
      expect(find.byKey(const Key('sector_saved_pack')), findsOneWidget);
      expect(
        find.text('100 map tiles  •  1 shelters  •  2 road reports'),
        findsOneWidget,
      );
    });

    testWidgets('a saved pack can be deleted', (tester) async {
      final s = FakeScreenService(saved: true);
      await pumpScreen(tester, s);
      expect(find.byKey(const Key('sector_saved_pack')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sector_delete_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sector_confirm_delete')));
      await tester.pumpAndSettle();

      expect(s.deleted, isTrue);
      expect(find.byKey(const Key('sector_no_pack')), findsOneWidget);
    });
  });
}

SectorPackManifest _manifest() => SectorPackManifest(
  area: _area(),
  downloadedAt: DateTime(2026, 12, 21, 14, 30),
  minZoom: 10,
  maxZoom: 15,
  detailRadiusKm: 5,
  tileCount: 100,
  failedTileCount: 0,
  shelterCount: 1,
  roadCount: 2,
  tileSource: SectorPackService.tileUrlTemplate,
);

/// No files and no network: everything is kept in memory.
class FakeScreenService extends SectorPackService {
  FakeScreenService({this.station = _station, bool saved = false, String? key})
    : _saved = saved ? _manifest() : null,
      super(apiKey: key ?? 'test-key');

  final SectorStation? station;
  SectorPackManifest? _saved;
  bool deleted = false;
  Completer<SectorPackManifest>? _download;

  void finishDownload() => _download!.complete(_saved = _manifest());

  @override
  Future<SectorStation?> loadMyStation() async => station;

  @override
  Future<SectorPackManifest?> loadManifest() async => _saved;

  @override
  Future<int> packSizeBytes() async => _saved == null ? 0 : 1500000;

  @override
  Future<int> deletePack() async {
    deleted = true;
    _saved = null;
    return 1500000;
  }

  @override
  Future<SectorPackManifest> download(
    SectorArea area, {
    void Function(SectorPackProgress progress)? onProgress,
    bool Function()? isCancelled,
  }) {
    onProgress?.call(
      const SectorPackProgress(
        step: 'Map tiles',
        done: 52,
        total: 102,
        tilesDone: 50,
        tilesTotal: 100,
      ),
    );
    return (_download = Completer<SectorPackManifest>()).future;
  }
}
