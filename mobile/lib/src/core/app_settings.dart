import 'product_photos.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_cache.dart';
import 'strings.dart';

class AppSettings {
  const AppSettings({
    this.reduceMotion = false,
    this.notifications = true,
    this.cacheThumbnails = true,
    this.rememberSearches = true,
    this.languageCode = 'fa',
    this.themeMode = ThemeMode.system,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    reduceMotion: json['reduce_motion'] as bool? ?? false,
    notifications: json['notifications'] as bool? ?? true,
    cacheThumbnails: json['cache_thumbnails'] as bool? ?? true,
    rememberSearches: json['remember_searches'] as bool? ?? true,
    languageCode: DariStrings.sanitizeLanguageCode(
      json['language_code']?.toString(),
    ),
    themeMode: switch (json['theme_mode']) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    },
  );

  final bool reduceMotion;
  final bool notifications;
  final bool cacheThumbnails;
  final bool rememberSearches;
  final String languageCode;
  final ThemeMode themeMode;

  Map<String, dynamic> toJson() => {
    'reduce_motion': reduceMotion,
    'notifications': notifications,
    'cache_thumbnails': cacheThumbnails,
    'remember_searches': rememberSearches,
    'language_code': languageCode,
    'theme_mode': themeMode.name,
  };

  AppSettings copyWith({
    bool? reduceMotion,
    bool? notifications,
    bool? cacheThumbnails,
    bool? rememberSearches,
    String? languageCode,
    ThemeMode? themeMode,
  }) => AppSettings(
    reduceMotion: reduceMotion ?? this.reduceMotion,
    notifications: notifications ?? this.notifications,
    cacheThumbnails: cacheThumbnails ?? this.cacheThumbnails,
    rememberSearches: rememberSearches ?? this.rememberSearches,
    languageCode: languageCode ?? this.languageCode,
    themeMode: themeMode ?? this.themeMode,
  );
}

final localCacheProvider = Provider<LocalCacheStore>(
  (ref) => LocalCacheStore(),
);

final appSettingsProvider =
    AsyncNotifierProvider<AppSettingsController, AppSettings>(
      AppSettingsController.new,
    );

class AppSettingsController extends AsyncNotifier<AppSettings> {
  LocalCacheStore get _cache => ref.read(localCacheProvider);

  @override
  Future<AppSettings> build() async =>
      AppSettings.fromJson(await _cache.readSettings());

  Future<void> _pending = Future.value();
  Future<void> save(AppSettings next) async {
    state = AsyncData(next);
    final cache = _cache;
    final write = _pending.then((_) => cache.writeSettings(next.toJson()));
    // Preserve selection order even if storage callbacks finish out of order.
    _pending = write.catchError((Object _) {});
    await write;
    if (!next.cacheThumbnails) await ProductPhotos.clear();
  }

  Future<void> clearPublicCache() async {
    await _cache.clearPublicCache();
    await ProductPhotos.clear();
  }
}
