// ResQFlood | First Responder | Offline
//
// RQF-386: sector pack storage on the web. A browser has no app folder, so
// each "folder" is one Cache Storage cache. It works on localhost and https.

import 'dart:io';
import 'dart:js_interop';
import 'dart:typed_data';

import 'sector_pack_store.dart';

/// [baseDirectory] is only used on phones and desktop.
SectorPackStore createSectorPackStore({
  Future<Directory> Function()? baseDirectory,
}) => BrowserSectorPackStore();

@JS('caches')
external _CacheStorage get _caches;

extension type _CacheStorage(JSObject _) implements JSObject {
  external JSPromise<_Cache> open(String name);
  @JS('delete')
  external JSPromise<JSBoolean> remove(String name);
}

extension type _Cache(JSObject _) implements JSObject {
  external JSPromise<JSAny?> put(String url, _Response response);
  external JSPromise<_Response?> match(String url);
  external JSPromise<JSArray<_Request>> keys();
}

extension type _Request(JSObject _) implements JSObject {
  external String get url;
}

@JS('Response')
extension type _Response._(JSObject _) implements JSObject {
  external factory _Response(JSUint8Array body);
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

class BrowserSectorPackStore implements SectorPackStore {
  static const String _root = 'https://sector-pack.local/';
  static const String _lastFile = 'manifest.json';

  Future<_Cache> _open(String folder) => _caches.open(folder).toDart;

  Future<Uint8List?> _get(_Cache cache, String url) async {
    final response = await cache.match(url).toDart;
    if (response == null) return null;
    return (await response.arrayBuffer().toDart).toDart.asUint8List();
  }

  Future<List<String>> _urls(_Cache cache) async => [
    for (final request in (await cache.keys().toDart).toDart) request.url,
  ];

  @override
  Future<Uint8List?> read(String folder, String path) async =>
      _get(await _open(folder), '$_root$path');

  @override
  Future<void> write(String folder, String path, List<int> bytes) async {
    final cache = await _open(folder);
    final body = Uint8List.fromList(bytes).toJS;
    await cache.put('$_root$path', _Response(body)).toDart;
  }

  @override
  Future<void> clear(String folder) async {
    await _caches.remove(folder).toDart;
  }

  @override
  Future<int> size(String folder) async {
    final cache = await _open(folder);
    var size = 0;
    for (final url in await _urls(cache)) {
      size += (await _get(cache, url))?.length ?? 0;
    }
    return size;
  }

  @override
  Future<void> replace(String from, String to) async {
    await clear(to);
    final source = await _open(from);
    final target = await _open(to);
    final urls = await _urls(source);
    // The manifest goes last, so a half copy never looks like a saved pack.
    urls.sort(
      (a, b) => a.endsWith(_lastFile) ? 1 : (b.endsWith(_lastFile) ? -1 : 0),
    );
    for (final url in urls) {
      final bytes = await _get(source, url);
      if (bytes == null) continue;
      await target.put(url, _Response(bytes.toJS)).toDart;
    }
    await clear(from);
  }
}
