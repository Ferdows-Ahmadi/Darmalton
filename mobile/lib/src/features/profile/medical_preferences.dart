import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/phone_number.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/stitch_symbols.dart';
import '../../presentation/v2/tokens.dart';

class MedicalPreferences extends ConsumerStatefulWidget {
  const MedicalPreferences({super.key, required this.owner});
  final String owner;
  @override
  ConsumerState<MedicalPreferences> createState() => _MedicalState();
}

class _MedicalState extends ConsumerState<MedicalPreferences> {
  final note = TextEditingController();
  final allergyEntry = TextEditingController();
  final conditionEntry = TextEditingController();
  final emergencyPhone = TextEditingController();
  final allergies = <String>[], conditions = <String>[];
  static const bloodGroups = ['O+', 'O-', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-'];
  String bloodGroup = '';
  bool ready = false, busy = false, dirty = false;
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
        conditions
          ..clear()
          ..addAll((d['chronic_conditions'] as List? ?? []).cast<String>());
        bloodGroup = d['blood_group'] as String? ?? '';
        emergencyPhone.text = d['emergency_phone'] as String? ?? '';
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
    final String phone;
    try {
      phone = normalizeAfghanPhone(emergencyPhone.text, allowBlank: true);
    } on FormatException {
      setState(() {
        feedback = DariStrings.t(
          'شماره تماس اضطراری معتبر وارد کنید.',
          'Enter a valid emergency contact number.',
        );
      });
      return;
    }
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      await ref
          .read(apiClientProvider)
          .patch(
            '/auth/me/medical-profile/',
            data: {
              'allergies': List.of(allergies),
              'blood_group': bloodGroup,
              'chronic_conditions': List.of(conditions),
              'emergency_phone': phone,
              'medical_notes': note.text.trim(),
            },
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
    allergyEntry.dispose();
    conditionEntry.dispose();
    emergencyPhone.dispose();
    super.dispose();
  }

  InputDecoration fieldStyle(String label, {IconData? icon}) => InputDecoration(
    hintText: label,
    hintStyle: V2.text(12, color: V2.of(context).muted),
    counterText: '',
    suffixIcon: icon == null ? null : Icon(icon, size: 18),
    filled: true,
    fillColor: V2.of(context).panel,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: V2.of(context).line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: BorderSide(color: V2.of(context).line),
    ),
  );

  Widget sectionLabel(String label) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(label, style: V2.of(context).text(12, weight: FontWeight.w600)),
  );

  Widget entries({
    required String title,
    required String hint,
    required List<String> selected,
    required List<String> suggestions,
    required TextEditingController input,
  }) {
    final values = {...suggestions, ...selected};
    void add() {
      final value = input.text.trim();
      if (value.isEmpty || selected.length >= 50) return;
      setState(() {
        if (!selected.contains(value)) selected.add(value);
        input.clear();
        dirty = true;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        sectionLabel(title),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final value in values)
              chip(
                text: value,
                selected: selected.contains(value),
                onTap: (active) {
                  if (active && selected.length >= 50) return;
                  setState(() {
                    if (active) {
                      selected.add(value);
                    } else {
                      selected.remove(value);
                    }
                    dirty = true;
                  });
                },
              ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: input,
                enabled: !busy,
                maxLength: 120,
                onSubmitted: (_) => add(),
                style: V2.of(context).text(13),
                decoration: fieldStyle(hint),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton(
              onPressed: busy ? null : add,
              style: OutlinedButton.styleFrom(
                foregroundColor: V2.of(context).deepTintInk,
                backgroundColor: V2.of(context).panel,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(48, 42),
                side: BorderSide(color: V2.of(context).line),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              child: Text(DariStrings.t('افزودن', 'Add')),
            ),
          ],
        ),
      ],
    );
  }

  Widget chip({
    required String text,
    required bool selected,
    required ValueChanged<bool> onTap,
    bool latin = false,
  }) => FilterChip(
    label: Text(text, textDirection: latin ? TextDirection.ltr : null),
    labelStyle: V2.of(context).text(12, weight: FontWeight.w600),
    selected: selected,
    showCheckmark: false,
    onSelected: busy ? null : onTap,
    backgroundColor: V2.of(context).panel,
    selectedColor: V2.of(context).tint,
    side: BorderSide(
      color: selected ? V2.of(context).brand : V2.of(context).line,
    ),
    shape: const StadiumBorder(),
    visualDensity: VisualDensity.compact,
  );

  @override
  Widget build(BuildContext context) {
    // Subscribe before the first expansion, and hide private fields immediately
    // when the authenticated account changes or signs out.
    final id = ref.watch(authProvider).asData?.value?.id;
    if (id == null || id != widget.owner) return const SizedBox.shrink();
    final t = DariStrings.t;
    final edge = RoundedRectangleBorder(
      borderRadius: V2.cardRadius,
      side: BorderSide(color: V2.of(context).line),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: ClipRRect(
        borderRadius: V2.cardRadius,
        child: ExpansionTile(
          key: const Key('profile-medical'),
          shape: edge,
          collapsedShape: edge,
          backgroundColor: V2.of(context).surface,
          collapsedBackgroundColor: V2
              .of(context)
              .adapt(const Color(0xfff3f5f6), V2.of(context).tint),
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          leading: CircleAvatar(
            radius: 16,
            backgroundColor: V2.of(context).panel,
            foregroundColor: V2.of(context).brand,
            child: Icon(Icons.medical_services_outlined, size: 18),
          ),
          title: Text(
            t('معلومات صحی (اختیاری)', 'Health information (optional)'),
            style: V2.of(context).text(14, weight: FontWeight.bold),
          ),
          subtitle: Text(
            t(
              'گروپ خون، حساسیت‌ها و تماس اضطراری',
              'Blood group, allergies and emergency contact',
            ),
            style: V2.text(11, color: V2.of(context).muted),
          ),
          onExpansionChanged: (open) {
            if (open) load();
          },
          childrenPadding: const EdgeInsets.all(12),
          children: [
            if (!ready && busy) const LinearProgressIndicator(),
            if (!ready && !busy)
              TextButton(
                onPressed: load,
                child: Text(t('دوباره تلاش کنید', 'Retry')),
              ),
            if (ready)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  sectionLabel(t('گروپ خون', 'Blood group')),
                  Wrap(
                    spacing: 5,
                    children: [
                      for (final value in [...bloodGroups, 'unknown'])
                        chip(
                          text: value == 'unknown'
                              ? t('نامشخص', 'Unknown')
                              : value,
                          selected: bloodGroup == value,
                          latin: value != 'unknown',
                          onTap: (selected) => setState(() {
                            bloodGroup = selected ? value : '';
                            dirty = true;
                          }),
                        ),
                    ],
                  ),
                  entries(
                    title: t(
                      'حساسیت‌های دوایی شناخته‌شده',
                      'Known medicine allergies',
                    ),
                    hint: t('افزودن حساسیت دیگر…', 'Add another allergy…'),
                    selected: allergies,
                    suggestions: [
                      t('پنی‌سیلین', 'Penicillin'),
                      t('آسپرین', 'Aspirin'),
                      t('سولفونامید', 'Sulfonamides'),
                      t('ایبوپروفن', 'Ibuprofen'),
                    ],
                    input: allergyEntry,
                  ),
                  entries(
                    title: t(
                      'سوابق و بیماری‌های موجود',
                      'Existing health conditions',
                    ),
                    hint: t('افزودن وضعیت صحی دیگر…', 'Add another condition…'),
                    selected: conditions,
                    suggestions: [
                      t('فشار خون', 'High blood pressure'),
                      t('دیابت', 'Diabetes'),
                      t('آسم', 'Asthma'),
                    ],
                    input: conditionEntry,
                  ),
                  sectionLabel(
                    t(
                      'شماره تماس اضطراری (اختیاری)',
                      'Emergency contact (optional)',
                    ),
                  ),
                  TextField(
                    controller: emergencyPhone,
                    maxLength: 32,
                    enabled: !busy,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    style: V2.of(context).text(13),
                    onChanged: (_) => setState(() => dirty = true),
                    decoration: fieldStyle(
                      '+93',
                      icon: Icons.emergency_outlined,
                    ),
                  ),
                  sectionLabel(
                    t('یادداشت برای فارمسست', 'Notes for the pharmacist'),
                  ),
                  TextField(
                    controller: note,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 2000,
                    enabled: !busy,
                    onChanged: (_) => setState(() => dirty = true),
                    style: V2.of(context).text(13),
                    decoration: fieldStyle(
                      t('یادداشت اختیاری…', 'Optional notes…'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: V2
                          .of(context)
                          .adapt(const Color(0xfff3f5f6), V2.of(context).tint),
                      borderRadius: V2.cardRadius,
                      border: Border.all(color: V2.of(context).tint),
                    ),
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          StitchSymbols.verifiedUser,
                          size: 17,
                          color: V2.of(context).deepTintInk,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t(
                              'این بخش اختیاری است. معلومات در حساب شما خصوصی می‌ماند. برای مشوره طبی با یک متخصص صحی تماس بگیرید.',
                              'These details are optional and remain private to your account. Contact a health professional for medical advice.',
                            ),
                            style: V2.text(
                              12,
                              color: V2.of(context).deepTintInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: dirty && !busy ? save : null,
                    child: Text(
                      t('ذخیره معلومات صحی', 'Save health information'),
                    ),
                  ),
                ],
              ),
            if (feedback != null)
              Text(feedback!, style: V2.of(context).text(12)),
          ],
        ),
      ),
    );
  }
}
