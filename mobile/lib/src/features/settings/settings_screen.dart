import '../../presentation/v2/workflow_header.dart';
import '../../presentation/v2/tokens.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_settings.dart';
import '../../core/design_system.dart';
import '../../core/localized_text.dart';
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                DariStrings.t('زبان برنامه', 'App language'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              ListTile(
                title: const Text('دری'),
                subtitle: const Text('Dari'),
                trailing: current.languageCode == 'fa'
                    ? const Icon(
                        Icons.check_circle,
                        color: DarmaltonColors.teal,
                      )
                    : null,
                onTap: () => Navigator.pop(context, 'fa'),
              ),
              ListTile(
                title: const Text('English'),
                subtitle: const Text('انگلیسی'),
                trailing: current.languageCode == 'en'
                    ? const Icon(
                        Icons.check_circle,
                        color: DarmaltonColors.teal,
                      )
                    : null,
                onTap: () => Navigator.pop(context, 'en'),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected == null || selected == current.languageCode) return;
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
                color: V2.ice,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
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
                      onChanged: (v) => _update(
                        ref,
                        current,
                        current.copyWith(rememberSearches: v),
                      ),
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
