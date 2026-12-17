import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/file.dart' as fs;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';

/// For public catalogue pack images only. Private uploads never use this cache.
/// Keep downloaded packs across OS temp-directory cleanup, without preloading
/// an entire catalogue on metered mobile connections.
final class ProductPhotos extends CacheManager with ImageCacheManager {
  static const _key = 'public_packs_v1';
  static ProductPhotos? _cache;
  static BaseCacheManager get shared {
    // Respect the host's injected image store (e.g. hermetic fixture photos).
    final override = CachedNetworkImageProvider.defaultCacheManager;
    if (override is! DefaultCacheManager) return override;
    return _cache ??= ProductPhotos._();
  }

  ProductPhotos._()
    : super(
        Config(
          _key,
          stalePeriod: const Duration(days: 60),
          maxNrOfCacheObjects: 320,
          fileSystem: _PackFiles(),
        ),
      );

  static Future<void> clear() async {
    try {
      await shared.emptyCache();
    } catch (_) {
      // A platform may have already reclaimed the backing store.
    }
  }
}

final class _PackFiles implements FileSystem {
  @override
  Future<fs.File> createFile(String name) async {
    final root = await getApplicationSupportDirectory();
    final folder = const LocalFileSystem()
        .directory(root.path)
        .childDirectory(ProductPhotos._key);
    await folder.create(recursive: true);
    return folder.childFile(name);
  }
}
