import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';

class MedicalPreferences extends ConsumerStatefulWidget {
  const MedicalPreferences({super.key, required this.owner});
  final String owner;
  @override
  ConsumerState<MedicalPreferences> createState() => _MedicalState();
}

class _MedicalState extends ConsumerState<MedicalPreferences> {
  final note = TextEditingController(), entry = TextEditingController();
  final allergies = <String>[];
  bool ready = false, busy = false, expanded = false, dirty = false;
  String? feedback;
  bool get owned =>
      mounted && ref.read(authProvider).asData?.value?.id == widget.owner;
  Future<void> load() async {
    if (busy || ready || !owned) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      final d =
          (await ref
                  .read(apiClientProvider)
                  .get<Map<String, dynamic>>('/auth/me/medical-profile/'))
              .data!;
      if (!owned) return;
      setState(() {
        allergies
          ..clear()
          ..addAll((d['allergies'] as List).cast<String>());
        note.text = d['medical_notes'] as String? ?? '';
        ready = true;
      });
    } catch (_) {
      if (owned) {
        setState(
          () => feedback = DariStrings.t(
            'معلومات دریافت نشد.',
            'Unable to load your information.',
          ),
        );
      }
    } finally {
      if (owned) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy || !ready || !owned) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      await ref
          .read(apiClientProvider)
          .patch(
            '/auth/me/medical-profile/',
            data: {'allergies': allergies, 'medical_notes': note.text.trim()},
          );
      if (owned) {
        setState(() {
          dirty = false;
          feedback = DariStrings.t('ذخیره شد.', 'Saved.');
        });
      }
    } catch (_) {
      if (owned) {
        setState(
          () => feedback = DariStrings.t(
            'ذخیره نشد. دوباره تلاش کنید.',
            'Could not save. Try again.',
          ),
        );
      }
    } finally {
      if (owned) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    note.dispose();
    entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Subscribe before the first expansion, and hide private fields immediately
    // when the authenticated account changes or signs out.
    final id = ref.watch(authProvider).asData?.value?.id;
    if (id == null || id != widget.owner) return const SizedBox.shrink();
    final t = DariStrings.t;
    return Card(
      color: V2.surface,
      child: ExpansionTile(
        key: const Key('profile-medical'),
        title: Text(
          t('معلومات صحی (اختیاری)', 'Health information (optional)'),
          style: V2.text(14, weight: FontWeight.bold),
        ),
        onExpansionChanged: (open) {
          expanded = open;
          if (open) load();
        },
        childrenPadding: const EdgeInsets.all(12),
        children: [
          Text(
            t(
              'تنها معلوماتی را که می‌خواهید با داروخانه شریک کنید بنویسید. این بخش اختیاری است.',
              'Share only what you want the pharmacy to know. These details are optional.',
            ),
            style: V2.text(12),
          ),
          if (!ready && busy) const LinearProgressIndicator(),
          if (!ready && !busy)
            TextButton(
              onPressed: load,
              child: Text(t('دوباره تلاش کنید', 'Retry')),
            ),
          if (ready) ...[
            Wrap(
              spacing: 4,
              children: [
                for (final a in allergies)
                  InputChip(
                    label: Text(a),
                    onDeleted: busy
                        ? null
                        : () => setState(() {
                            allergies.remove(a);
                            dirty = true;
                          }),
                  ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: entry,
                    maxLength: 120,
                    enabled: !busy,
                    decoration: InputDecoration(
                      labelText: t('حساسیت‌های شناخته‌شده', 'Known allergies'),
                      counterText: '',
                    ),
                  ),
                ),
                IconButton(
                  onPressed: busy
                      ? null
                      : () {
                          final a = entry.text.trim();
                          if (a.isEmpty || allergies.length >= 50) return;
                          setState(() {
                            if (!allergies.contains(a)) allergies.add(a);
                            entry.clear();
                            dirty = true;
                          });
                        },
                  tooltip: t('افزودن', 'Add'),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            TextField(
              controller: note,
              minLines: 2,
              maxLines: 4,
              maxLength: 2000,
              enabled: !busy,
              onChanged: (_) => setState(() => dirty = true),
              decoration: InputDecoration(
                labelText: t(
                  'یادداشت برای فارمسست',
                  'Notes for the pharmacist',
                ),
              ),
            ),
            OutlinedButton(
              onPressed: dirty && !busy ? save : null,
              child: Text(t('ذخیره معلومات صحی', 'Save health information')),
            ),
          ],
          if (feedback != null) Text(feedback!, style: V2.text(12)),
        ],
      ),
    );
  }
}
