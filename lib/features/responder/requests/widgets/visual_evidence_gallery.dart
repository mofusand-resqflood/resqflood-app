// ResQFlood | First Responder | Requests: Victim photos with cache & full-screen zoom (RQF-371)
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
 
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
 
typedef IncidentPhotoLoader = Future<Uint8List> Function(String storagePath);
 
/// In-memory + temporary-disk cache for Supabase Storage incident evidence photos.
class IncidentPhotoCache {
  IncidentPhotoCache._();
 
  static final IncidentPhotoCache instance = IncidentPhotoCache._();
 
  final Map<String, Uint8List> _memoryCache = <String, Uint8List>{};
 
  @visibleForTesting
  void clearMemory() => _memoryCache.clear();
 
  @visibleForTesting
  void putMemory(String key, Uint8List bytes) => _memoryCache[key] = bytes;
 
  Uint8List? getFromMemory(String key) => _memoryCache[key];
 
  Future<Uint8List?> getFromDisk(String key) async {
    try {
      final file = await _cacheFileFor(key);
      if (file != null && await file.exists()) {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          _memoryCache[key] = bytes;
          return bytes;
        }
      }
    } catch (_) {
      // Ignore disk cache read errors in restricted/test environments.
    }
    return null;
  }
 
  Future<void> save(String key, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    _memoryCache[key] = bytes;
    try {
      final file = await _cacheFileFor(key);
      if (file == null) return;
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
    } catch (_) {
      // Ignore disk cache write errors in restricted/test environments.
    }
  }
 
  /// Optional override for disk directory (set in tests to avoid platform channels).
  Future<Directory?> Function()? diskDirectoryProvider;
 
  Future<File?> _cacheFileFor(String key) async {
    final provider = diskDirectoryProvider;
    final Directory? dir;
    if (provider != null) {
      dir = await provider();
    } else {
      dir = await getTemporaryDirectory().timeout(
        const Duration(milliseconds: 250),
        onTimeout: () => throw TimeoutException('No platform temp dir'),
      );
    }
    if (dir == null) return null;
    final safeName = base64Url.encode(utf8.encode(key));
    return File('${dir.path}/incident_evidence_cache/$safeName.bin');
  }
}
 
class VisualEvidenceGallery extends StatelessWidget {
  const VisualEvidenceGallery({
    super.key,
    required this.photoPaths,
    this.bucketName = 'incident-photos',
    this.photoLoader,
    this.loadTimeout = const Duration(seconds: 20),
    this.cache,
  });
 
  final List<String> photoPaths;
  final String bucketName;
  final IncidentPhotoLoader? photoLoader;
  final Duration loadTimeout;
  final IncidentPhotoCache? cache;
 
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final validPaths = photoPaths
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
 
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.photo_library_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Photo Evidence',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (validPaths.isNotEmpty)
                  Text(
                    '${validPaths.length} ${validPaths.length == 1 ? 'photo' : 'photos'}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (validPaths.isEmpty)
              _EmptyEvidenceState(theme: theme)
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: validPaths.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: validPaths.length == 1 ? 1 : 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: validPaths.length == 1 ? 16 / 10 : 1.15,
                ),
                itemBuilder: (context, index) {
                  return _EvidenceThumbnailTile(
                    storagePath: validPaths[index],
                    bucketName: bucketName,
                    photoLoader: photoLoader,
                    loadTimeout: loadTimeout,
                    cache: cache ?? IncidentPhotoCache.instance,
                    onTapLoaded: (bytes) {
                      _openFullScreen(
                        context,
                        paths: validPaths,
                        initialIndex: index,
                        initialBytes: bytes,
                      );
                    },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
 
  void _openFullScreen(
    BuildContext context, {
    required List<String> paths,
    required int initialIndex,
    required Uint8List initialBytes,
  }) {
    final activeCache = cache ?? IncidentPhotoCache.instance;
    activeCache.putMemory('$bucketName:${paths[initialIndex]}', initialBytes);
 
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => FullScreenEvidenceViewer(
          photoPaths: paths,
          initialIndex: initialIndex,
          bucketName: bucketName,
          photoLoader: photoLoader,
          loadTimeout: loadTimeout,
          cache: activeCache,
        ),
      ),
    );
  }
}
 
class _EmptyEvidenceState extends StatelessWidget {
  const _EmptyEvidenceState({required this.theme});
 
  final ThemeData theme;
 
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.no_photography_outlined,
            size: 32,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 8),
          Text(
            'No photo evidence attached for this incident.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
 
class _EvidenceThumbnailTile extends StatefulWidget {
  const _EvidenceThumbnailTile({
    required this.storagePath,
    required this.bucketName,
    required this.photoLoader,
    required this.loadTimeout,
    required this.cache,
    required this.onTapLoaded,
  });
 
  final String storagePath;
  final String bucketName;
  final IncidentPhotoLoader? photoLoader;
  final Duration loadTimeout;
  final IncidentPhotoCache cache;
  final ValueChanged<Uint8List> onTapLoaded;
 
  @override
  State<_EvidenceThumbnailTile> createState() => _EvidenceThumbnailTileState();
}
 
class _EvidenceThumbnailTileState extends State<_EvidenceThumbnailTile> {
  Uint8List? _bytes;
  bool _isLoading = true;
  bool _isSlowNetwork = false;
  String? _errorMessage;
  Timer? _slowTimer;
 
  String get _cacheKey => '${widget.bucketName}:${widget.storagePath}';
 
  @override
  void initState() {
    super.initState();
    _loadPhoto();
  }
 
  @override
  void didUpdateWidget(covariant _EvidenceThumbnailTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storagePath != widget.storagePath ||
        oldWidget.bucketName != widget.bucketName) {
      _loadPhoto();
    }
  }
 
  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }
 
  Future<void> _loadPhoto() async {
    _slowTimer?.cancel();
 
    final memHit = widget.cache.getFromMemory(_cacheKey);
    if (memHit != null) {
      setState(() {
        _bytes = memHit;
        _isLoading = false;
        _isSlowNetwork = false;
        _errorMessage = null;
      });
      return;
    }
 
    setState(() {
      _bytes = null;
      _isLoading = true;
      _isSlowNetwork = false;
      _errorMessage = null;
    });
 
    final diskHit = await widget.cache.getFromDisk(_cacheKey);
    if (!mounted) return;
    if (diskHit != null) {
      setState(() {
        _bytes = diskHit;
        _isLoading = false;
        _isSlowNetwork = false;
      });
      return;
    }
 
    _slowTimer = Timer(const Duration(seconds: 2), () {
      if (mounted && _isLoading) {
        setState(() => _isSlowNetwork = true);
      }
    });
 
    try {
      final fetched = await _fetchBytesFromStorage(
        storagePath: widget.storagePath,
        bucketName: widget.bucketName,
        customLoader: widget.photoLoader,
      ).timeout(widget.loadTimeout);
 
      await widget.cache.save(_cacheKey, fetched);
      _slowTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _bytes = fetched;
        _isLoading = false;
        _isSlowNetwork = false;
        _errorMessage = null;
      });
    } on TimeoutException {
      _slowTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSlowNetwork = false;
        _errorMessage = 'Slow network timeout. Tap to retry.';
      });
    } catch (_) {
      _slowTimer?.cancel();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSlowNetwork = false;
        _errorMessage = 'Unable to load photo. Tap to retry.';
      });
    }
  }
 
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
 
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: _buildBody(theme),
      ),
    );
  }
 
  Widget _buildBody(ThemeData theme) {
    if (_bytes != null) {
      return InkWell(
        onTap: () => widget.onTapLoaded(_bytes!),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              _bytes!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const Center(
                child: Icon(Icons.broken_image_outlined, size: 32),
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.fullscreen_rounded, size: 16, color: Colors.white),
                    SizedBox(width: 4),
                    Text(
                      'Zoom',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }
 
    if (_isLoading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(height: 8),
              Text(
                _isSlowNetwork
                    ? 'Slow connection... still loading photo'
                    : 'Loading photo...',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }
 
    return InkWell(
      onTap: _loadPhoto,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.refresh_rounded,
                size: 26,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 6),
              Text(
                _errorMessage ?? 'Tap to retry',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
 
Future<Uint8List> _fetchBytesFromStorage({
  required String storagePath,
  required String bucketName,
  IncidentPhotoLoader? customLoader,
}) async {
  if (customLoader != null) {
    return customLoader(storagePath);
  }
 
  if (storagePath.startsWith('http://') || storagePath.startsWith('https://')) {
    final response = await http.get(Uri.parse(storagePath));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
    throw HttpException('HTTP ${response.statusCode}');
  }
 
  final client = Supabase.instance.client;
  final bucket = client.storage.from(bucketName);
  try {
    final signedUrl = await bucket.createSignedUrl(storagePath, 3600);
    final response = await http.get(Uri.parse(signedUrl));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response.bodyBytes;
    }
  } catch (_) {
    // Fallback to direct authenticated download if signed URL fails.
  }
  return bucket.download(storagePath);
}
 
class FullScreenEvidenceViewer extends StatefulWidget {
  const FullScreenEvidenceViewer({
    super.key,
    required this.photoPaths,
    required this.initialIndex,
    required this.bucketName,
    this.photoLoader,
    this.loadTimeout = const Duration(seconds: 20),
    this.cache,
  });
 
  final List<String> photoPaths;
  final int initialIndex;
  final String bucketName;
  final IncidentPhotoLoader? photoLoader;
  final Duration loadTimeout;
  final IncidentPhotoCache? cache;
 
  @override
  State<FullScreenEvidenceViewer> createState() =>
      _FullScreenEvidenceViewerState();
}
 
class _FullScreenEvidenceViewerState extends State<FullScreenEvidenceViewer> {
  late final PageController _pageController;
  late int _currentIndex;
 
  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }
 
  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }
 
  @override
  Widget build(BuildContext context) {
    final total = widget.photoPaths.length;
 
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          total > 1
              ? 'Photo Evidence (${_currentIndex + 1} of $total)'
              : 'Photo Evidence',
        ),
        actions: [
          IconButton(
            tooltip: 'Close full screen',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: total,
        onPageChanged: (index) => setState(() => _currentIndex = index),
        itemBuilder: (context, index) {
          return _ZoomableFullScreenPage(
            storagePath: widget.photoPaths[index],
            bucketName: widget.bucketName,
            photoLoader: widget.photoLoader,
            loadTimeout: widget.loadTimeout,
            cache: widget.cache ?? IncidentPhotoCache.instance,
          );
        },
      ),
    );
  }
}
 
class _ZoomableFullScreenPage extends StatefulWidget {
  const _ZoomableFullScreenPage({
    required this.storagePath,
    required this.bucketName,
    required this.photoLoader,
    required this.loadTimeout,
    required this.cache,
  });
 
  final String storagePath;
  final String bucketName;
  final IncidentPhotoLoader? photoLoader;
  final Duration loadTimeout;
  final IncidentPhotoCache cache;
 
  @override
  State<_ZoomableFullScreenPage> createState() =>
      _ZoomableFullScreenPageState();
}
 
class _ZoomableFullScreenPageState extends State<_ZoomableFullScreenPage> {
  final TransformationController _transformController =
      TransformationController();
  Uint8List? _bytes;
  bool _isLoading = true;
  String? _error;
 
  String get _cacheKey => '${widget.bucketName}:${widget.storagePath}';
 
  @override
  void initState() {
    super.initState();
    _load();
  }
 
  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }
 
  Future<void> _load() async {
    final memHit = widget.cache.getFromMemory(_cacheKey);
    if (memHit != null) {
      setState(() {
        _bytes = memHit;
        _isLoading = false;
      });
      return;
    }
 
    setState(() {
      _isLoading = true;
      _error = null;
    });
 
    try {
      final diskHit = await widget.cache.getFromDisk(_cacheKey);
      final bytes = diskHit ??
          await _fetchBytesFromStorage(
            storagePath: widget.storagePath,
            bucketName: widget.bucketName,
            customLoader: widget.photoLoader,
          ).timeout(widget.loadTimeout);
 
      await widget.cache.save(_cacheKey, bytes);
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Failed to load full-screen photo.';
      });
    }
  }
 
  void _toggleDoubleTapZoom() {
    final currentScale = _transformController.value.getMaxScaleOnAxis();
    if (currentScale > 1.2) {
      _transformController.value = Matrix4.identity();
    } else {
      _transformController.value = Matrix4.diagonal3Values(2.5, 2.5, 1.0);
    }
  }
 
  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return GestureDetector(
        onDoubleTap: _toggleDoubleTapZoom,
        child: InteractiveViewer(
          transformationController: _transformController,
          minScale: 1.0,
          maxScale: 5.0,
          child: Center(
            child: Image.memory(
              _bytes!,
              fit: BoxFit.contain,
            ),
          ),
        ),
      );
    }
 
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }
 
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _error ?? 'Unable to load image.',
            style: const TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            label: const Text('Retry', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
 