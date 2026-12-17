import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/customer_demo.dart';
import '../../core/design_system.dart';
import '../../core/localized_text.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/stitch_symbols.dart';
import '../../presentation/v2/tokens.dart';
import 'prescription_picker.dart';
import 'private_document.dart';

class PrescriptionUploadCard extends StatelessWidget {
  const PrescriptionUploadCard({
    super.key,
    required this.file,
    required this.patientController,
    required this.phoneController,
    required this.noteController,
    required this.progress,
    required this.error,
    required this.issues,
    required this.targets,
    required this.onEdit,
    required this.submitting,
    required this.onPick,
    required this.onDirectPick,
    required this.onRetake,
    required this.onRemove,
    required this.onSubmit,
  });

  final PrescriptionDocument? file;
  final TextEditingController patientController;
  final TextEditingController phoneController;
  final TextEditingController noteController;
  final double? progress;
  final String error;
  final Map<String, String> issues;
  final Map<String, GlobalKey> targets;
  final ValueChanged<String> onEdit;
  final bool submitting;
  final VoidCallback onPick;
  final ValueChanged<PrescriptionPickSource>? onDirectPick;
  final VoidCallback onRetake;
  final VoidCallback onRemove;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: V2.of(context).panel,
      borderRadius: BorderRadius.circular(15),
      border: Border.all(color: V2.of(context).line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          DariStrings.t('تصویر یا فایل نسخه', 'Prescription image or file'),
          style: V2.text(
            15,
            color: V2.of(context).ink,
            weight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        if (!customerDemo && file == null) ...[
          SizedBox.shrink(key: targets['document']),
          for (final option in [
            (
              PrescriptionPickSource.camera,
              StitchSymbols.photoCamera,
              DariStrings.t('گرفتن عکس', 'Take a photo'),
            ),
            (
              PrescriptionPickSource.gallery,
              StitchSymbols.photoLibrary,
              DariStrings.t('انتخاب از گالری', 'Choose from gallery'),
            ),
            (
              PrescriptionPickSource.file,
              StitchSymbols.pictureAsPdf,
              DariStrings.t('بارگذاری PDF', 'Upload PDF'),
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  minimumSize: const Size.fromHeight(50),
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 14, 6),
                  foregroundColor: option.$1 == PrescriptionPickSource.camera
                      ? V2.of(context).action
                      : V2.of(context).ink,
                  backgroundColor: option.$1 == PrescriptionPickSource.camera
                      ? V2.of(context).tint
                      : V2.of(context).ice,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  side: BorderSide(color: V2.of(context).line),
                ),
                key: Key('prescription-direct-${option.$1.name}'),
                onPressed: submitting || onDirectPick == null
                    ? null
                    : () => onDirectPick!(option.$1),
                child: Row(
                  children: [
                    Icon(option.$2, size: 22),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        option.$3,
                        style: V2.text(
                          14,
                          weight: FontWeight.w600,
                          color: option.$1 == PrescriptionPickSource.camera
                              ? V2.of(context).action
                              : V2.of(context).ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
        const Text(
          'JPG، PNG یا PDF تا ۱۰ مگابایت',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        if (file != null)
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Consumer(
                  builder: (context, ref, _) {
                    final owner = ref.read(authProvider).value?.id;
                    return owner == null
                        ? const SizedBox.shrink()
                        : PrivateDocumentView(
                            owner: owner,
                            load: () => File(file!.path).readAsBytes(),
                          );
                  },
                ),
              ),
            ),
            icon: const Icon(Icons.zoom_out_map),
            label: Text(DariStrings.t('مشاهده پیوست', 'View attachment')),
          ),
        if (file?.isImage == true) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(DarmaltonRadius.small),
            child: Image.file(
              File(file!.path),
              height: 210,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox(
                height: 120,
                child: Center(child: Icon(Icons.broken_image_outlined)),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (customerDemo || file != null)
          KeyedSubtree(
            key: targets['document'],
            child: OutlinedButton.icon(
              key: const Key('prescription-source-button'),
              onPressed: submitting ? null : onPick,
              icon: const Icon(StitchSymbols.attachFile),
              label: Text(
                file?.name ??
                    (customerDemo
                        ? DariStrings.t(
                            'انتخاب نسخهٔ آزمایشی',
                            'Choose a demonstration sample',
                          )
                        : 'افزودن عکس یا فایل نسخه'),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(
                Icons.privacy_tip_outlined,
                color: V2.of(context).success,
                size: 18,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  DariStrings.t(
                    'فقط شما و کارکنان مجاز داروخانه به نسخه دسترسی دارید.',
                    'Only you and authorized pharmacy staff can access the file.',
                  ),
                  style: V2.text(11, color: V2.of(context).body),
                ),
              ),
            ],
          ),
        ),
        if (issues['document'] case final String issue)
          Text(issue, style: TextStyle(color: V2.of(context).danger)),
        if (file != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              if (!customerDemo && file!.isImage) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: submitting ? null : onRetake,
                    icon: const Icon(StitchSymbols.photoCamera),
                    label: const Text('عکس دوباره'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextButton.icon(
                  onPressed: submitting ? null : onRemove,
                  style: TextButton.styleFrom(
                    foregroundColor: V2
                        .of(context)
                        .adapt(const Color(0xffa95050), V2.of(context).danger),
                  ),
                  icon: const Icon(StitchSymbols.delete),
                  label: const Text('حذف'),
                ),
              ),
            ],
          ),
        ],
        if (!customerDemo && file != null) ...[
          const SizedBox(height: 14),
          TextField(
            key: targets['patient_name'],
            enabled: !submitting,
            onChanged: (_) => onEdit('patient_name'),
            controller: patientController,
            decoration: InputDecoration(
              labelText: DariStrings.translate('نام مریض (اختیاری)'),
              errorText: issues['patient_name'],
              prefixIcon: const Icon(StitchSymbols.person),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: targets['contact_phone'],
            enabled: !submitting,
            onChanged: (_) => onEdit('contact_phone'),
            controller: phoneController,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: DariStrings.translate('شماره تماس'),
              errorText: issues['contact_phone'],
              prefixIcon: const Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            key: targets['customer_note'],
            enabled: !submitting,
            onChanged: (_) => onEdit('customer_note'),
            controller: noteController,
            minLines: 2,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: DariStrings.translate('یادداشت (اختیاری)'),
              errorText: issues['customer_note'],
              prefixIcon: const Icon(Icons.edit_note_outlined),
            ),
          ),
        ],
        if (progress != null) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 5),
          Text(
            DariStrings.t(
              '${((progress ?? 0) * 100).round()}٪ ارسال شد',
              '${((progress ?? 0) * 100).round()}% uploaded',
              pashto: '${((progress ?? 0) * 100).round()}٪ پورته شول',
            ),
            textAlign: TextAlign.center,
          ),
        ],
        if (error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(error, style: TextStyle(color: V2.of(context).danger)),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('prescription-upload-button'),
          onPressed: submitting ? null : onSubmit,
          icon: const Icon(StitchSymbols.send),
          label: Text(submitting ? 'در حال ارسال...' : 'ارسال برای بررسی'),
        ),
      ],
    ),
  );
}
