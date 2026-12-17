import '../../presentation/v2/workflow_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_settings.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static Future<void> _update(
    WidgetRef ref,
    AppSettings current,
    AppSettings next,
  ) => ref.read(appSettingsProvider.notifier).save(next);

  static Future<void> selectLanguage(
    BuildContext context,
    WidgetRef ref,
    AppSettings current,
  ) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(
                DariStrings.t('زبان برنامه', 'App language'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final entry in const {
                'fa': 'دری',
                'ps': 'پښتو',
                'en': 'English',
              }.entries)
                ListTile(
                  key: Key('settings-language-${entry.key}'),
                  title: Text(entry.value),
                  subtitle: entry.key == current.languageCode
                      ? null
                      : Text(switch (entry.key) {
                          'fa' => DariStrings.t('دری', 'Dari', pashto: 'دري'),
                          'ps' => DariStrings.t(
                            'پشتو',
                            'Pashto',
                            pashto: 'پښتو',
                          ),
                          _ => DariStrings.t(
                            'انگلیسی',
                            'English',
                            pashto: 'انګلیسي',
                          ),
                        }),
                  selected: current.languageCode == entry.key,
                  trailing: current.languageCode == entry.key
                      ? const Icon(Icons.check_circle)
                      : null,
                  onTap: () => Navigator.pop(context, entry.key),
                ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted ||
        selected == null ||
        selected == current.languageCode) {
      return;
    }
    await _update(ref, current, current.copyWith(languageCode: selected));
    try {
      await ref.read(authProvider.notifier).updatePreferredLanguage(selected);
    } on Object {
      // The local preference remains valid offline and will be synchronized
      // after the authenticated account is reachable again.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    String t(String fa, String en) => DariStrings.t(fa, en);
    final themes = <ThemeMode, String>{
      ThemeMode.system: DariStrings.t(
        'مطابق دستگاه',
        'Use device setting',
        pashto: 'د وسیلې په څېر',
      ),
      ThemeMode.light: DariStrings.t('روشن', 'Light', pashto: 'روښانه'),
      ThemeMode.dark: DariStrings.t('تیره', 'Dark', pashto: 'تیاره'),
    };
    final appearance = DariStrings.t(
      'نمای برنامه',
      'Appearance',
      pashto: 'بڼه',
    );
    return MainScaffold(
      destination: CustomerDestination.account,
      child: Scaffold(
        appBar: WorkflowHeader(
          t('تنظیمات دستگاه', 'Device preferences'),
          fallback: '/profile',
        ),
        body: settings.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => AsyncMessage(
            message: t('تنظیمات باز نشد.', 'Could not load preferences.'),
            onRetry: () => ref.invalidate(appSettingsProvider),
          ),
          data: (current) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Material(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      key: const Key('settings-language'),
                      leading: const Icon(Icons.language),
                      title: Text(t('زبان برنامه', 'App language')),
                      trailing: const Icon(Icons.chevron_right),
                      subtitle: Text(switch (current.languageCode) {
                        'ps' => 'پښتو',
                        'en' => 'English',
                        _ => 'دری',
                      }),
                      onTap: () => selectLanguage(context, ref, current),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('settings-appearance'),
                      leading: const Icon(Icons.contrast),
                      title: Text(appearance),
                      subtitle: Text(themes[current.themeMode]!),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        final selected = await showModalBottomSheet<ThemeMode>(
                          context: context,
                          showDragHandle: true,
                          builder: (context) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                ListTile(
                                  title: Text(
                                    appearance,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleLarge,
                                  ),
                                ),
                                for (final item in themes.entries)
                                  ListTile(
                                    key: Key('settings-theme-${item.key.name}'),
                                    leading: Icon(switch (item.key) {
                                      ThemeMode.dark =>
                                        Icons.dark_mode_outlined,
                                      ThemeMode.light =>
                                        Icons.light_mode_outlined,
                                      ThemeMode.system =>
                                        Icons.settings_brightness_outlined,
                                    }),
                                    title: Text(item.value),
                                    selected: current.themeMode == item.key,
                                    trailing: current.themeMode == item.key
                                        ? const Icon(Icons.check_circle)
                                        : null,
                                    onTap: () =>
                                        Navigator.pop(context, item.key),
                                  ),
                              ],
                            ),
                          ),
                        );
                        if (selected != null && context.mounted) {
                          await _update(
                            ref,
                            current,
                            current.copyWith(themeMode: selected),
                          );
                        }
                      },
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.motion_photos_off_outlined),
                      title: Text(t('کاهش حرکت', 'Reduce motion')),
                      value: current.reduceMotion,
                      onChanged: (v) => _update(
                        ref,
                        current,
                        current.copyWith(reduceMotion: v),
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.image_outlined),
                      title: Text(
                        t('ذخیرهٔ تصویرهای کوچک', 'Cache thumbnails'),
                      ),
                      value: current.cacheThumbnails,
                      onChanged: (v) => _update(
                        ref,
                        current,
                        current.copyWith(cacheThumbnails: v),
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.history_rounded),
                      title: Text(
                        t('ذخیرهٔ جستجوهای اخیر', 'Remember searches'),
                      ),
                      value: current.rememberSearches,
                      onChanged: (v) async {
                        final update = _update(
                          ref,
                          current,
                          current.copyWith(rememberSearches: v),
                        );
                        if (!v) {
                          await ref
                              .read(recentSearchesProvider.notifier)
                              .clear();
                        }
                        await update;
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.history_toggle_off),
                      title: Text(
                        DariStrings.t(
                          'پاک کردن جستجوها و محصولات تازه دیده‌شده',
                          'Clear searches and recently viewed products',
                          pashto: 'لټونونه او وروستي لیدل شوي توکي پاک کړئ',
                        ),
                      ),
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await Future.wait([
                            ref.read(recentSearchesProvider.notifier).clear(),
                            ref.read(recentlyViewedProvider.notifier).clear(),
                          ]);
                          if (context.mounted) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  DariStrings.t(
                                    'تاریخچه پاک شد.',
                                    'History cleared.',
                                    pashto: 'تاریخچه پاکه شوه.',
                                  ),
                                ),
                              ),
                            );
                          }
                        } catch (_) {
                          if (context.mounted) {
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  DariStrings.t(
                                    'تاریخچه پاک نشد. دوباره تلاش کنید.',
                                    'Unable to clear history. Try again.',
                                    pashto:
                                        'تاریخچه پاکه نه شوه. بیا هڅه وکړئ.',
                                  ),
                                ),
                              ),
                            );
                          }
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.cleaning_services_outlined),
                      title: Text(
                        t(
                          'پاک‌کردن محتوای عمومی ذخیره‌شده',
                          'Clear cached catalog content',
                        ),
                      ),
                      onTap: () async {
                        await ref
                            .read(appSettingsProvider.notifier)
                            .clearPublicCache();
                        ref.invalidate(categoriesProvider);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                t(
                                  'محتوای ذخیره‌شده پاک شد.',
                                  'Cached catalog content cleared.',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
