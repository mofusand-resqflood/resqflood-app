// ResQFlood | First Responder | Offline
//
// RQF-386: where the sector pack is kept.
//  * phone and desktop: files in the app's documents folder
//    (sector_pack_store_io.dart)
//  * web (Chrome): the browser's Cache Storage (sector_pack_store_web.dart)

import 'dart:typed_data';

export 'sector_pack_store_io.dart'
    if (dart.library.js_interop) 'sector_pack_store_web.dart';

/// A tiny file store. A "folder" holds files named by a relative path.
abstract class SectorPackStore {
  Future<Uint8List?> read(String folder, String path);

  Future<void> write(String folder, String path, List<int> bytes);

  /// Removes the folder and everything in it.
  Future<void> clear(String folder);

  /// Bytes used by the folder.
  Future<int> size(String folder);

  /// Replaces folder [to] with folder [from].
  Future<void> replace(String from, String to);
}
