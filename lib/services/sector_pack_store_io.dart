// ResQFlood | First Responder | Offline
//
// RQF-386: sector pack storage on a phone or desktop (files).

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'sector_pack_store.dart';

SectorPackStore createSectorPackStore({
  Future<Directory> Function()? baseDirectory,
}) => FileSectorPackStore(baseDirectory ?? getApplicationDocumentsDirectory);

class FileSectorPackStore implements SectorPackStore {
  FileSectorPackStore(this.baseDirectory);

  final Future<Directory> Function() baseDirectory;

  Future<Directory> _folder(String folder) async =>
      Directory(p.join((await baseDirectory()).path, folder));

  @override
  Future<Uint8List?> read(String folder, String path) async {
    final file = File(p.join((await _folder(folder)).path, path));
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> write(String folder, String path, List<int> bytes) async {
    final file = File(p.join((await _folder(folder)).path, path));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  @override
  Future<void> clear(String folder) async {
    final dir = await _folder(folder);
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // Nothing more to do; the next download cleans up.
    }
  }

  @override
  Future<int> size(String folder) async {
    final dir = await _folder(folder);
    if (!await dir.exists()) return 0;
    var size = 0;
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) size += await entity.length();
    }
    return size;
  }

  @override
  Future<void> replace(String from, String to) async {
    await clear(to);
    await (await _folder(from)).rename((await _folder(to)).path);
  }
}
