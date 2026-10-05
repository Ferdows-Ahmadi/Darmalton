import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/design_system.dart';
import '../../core/localized_text.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/phone_number.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart';
import '../../presentation/v2/top_bar.dart';
import 'prescription_picker.dart';

class PrescriptionScreen extends ConsumerStatefulWidget {
  const PrescriptionScreen({this.requestedMedicineId, super.key});

  final String? requestedMedicineId;

  @override
  ConsumerState<PrescriptionScreen> createState() => _PrescriptionScreenState();
}

class _PrescriptionScreenState extends ConsumerState<PrescriptionScreen> {
  String? _addingBundleId;
  final _patientController = TextEditingController();
  final _phoneController = TextEditingController();
  final _noteController = TextEditingController();
  PrescriptionDocument? _file;
  double? _progress;
  bool _submitting = false;
  String _error = '';

  Future<bool> _handleExpiredSession(Object error) async {
    if (error is! ApiException || error.statusCode != 401) return false;
    await ref.read(authProvider.notifier).sessionExpired();
    if (!mounted) return true;
    context.go('/login?returnTo=${Uri.encodeComponent('/prescription')}');
    return true;
  }

  @override
  void dispose() {
    _patientController.dispose();
    _phoneController.dispose();
    _noteController.dispose();
    unawaited(_file?.deleteIfTemporary());
    super.dispose();
  }

  Future<void> _chooseSource() async {
    final source = await showModalBottomSheet<PrescriptionPickSource>(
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
                'افزودن نسخه',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              ListTile(
                key: const Key('prescription-camera-option'),
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('عکس گرفتن'),
                onTap: () =>
                    Navigator.pop(context, PrescriptionPickSource.camera),
              ),
              ListTile(
                key: const Key('prescription-gallery-option'),
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('انتخاب از گالری'),
                onTap: () =>
                    Navigator.pop(context, PrescriptionPickSource.gallery),
              ),
              ListTile(
                key: const Key('prescription-file-option'),
                leading: const Icon(Icons.insert_drive_file_outlined),
                title: const Text('انتخاب فایل'),
                onTap: () =>
                    Navigator.pop(context, PrescriptionPickSource.file),
              ),
            ],
          ),
        ),
      ),
    );
    if (source != null) await _pick(source);
  }

  Future<void> _pick(PrescriptionPickSource source) async {
    try {
      final selected = await ref.read(prescriptionPickerProvider).pick(source);
      if (!mounted || selected == null) return;
      await _file?.deleteIfTemporary();
      setState(() {
        _file = selected;
        _error = '';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      final denied = {
        'camera_access_denied',
        'camera_access_restricted',
        'photo_access_denied',
      }.contains(error.code);
      setState(() {
        _error = denied
            ? 'اجازه دسترسی داده نشد. از تنظیمات دستگاه اجازه دوربین یا گالری را فعال کنید.'
            : 'عکس دریافت نشد. دوباره تلاش کنید.';
      });
    } catch (error) {
      if (!await _handleExpiredSession(error) && mounted) {
        setState(() => _error = '$error');
      }
    }
  }

  Future<void> _removeFile() async {
    final current = _file;
    setState(() {
      _file = null;
      _progress = null;
      _error = '';
    });
    await current?.deleteIfTemporary();
  }

  Future<void> _submit() async {
    final file = _file;
    if (file == null) {
      setState(() => _error = 'نخست عکس یا فایل نسخه را انتخاب کنید.');
      return;
    }
    setState(() {
      _submitting = true;
      _progress = 0;
      _error = '';
    });
    try {
      await ref
          .read(prescriptionRepositoryProvider)
          .upload(
            filePath: file.path,
            filename: file.name,
            fields: {
              'patient_name': _patientController.text.trim(),
              'contact_phone': normalizeAfghanPhone(
                _phoneController.text,
                allowBlank: true,
              ),
              'customer_note': _noteController.text.trim(),
            },
            onProgress: (sent, total) {
              if (mounted && total > 0) {
                setState(() => _progress = sent / total);
              }
            },
          );
      await file.deleteIfTemporary();
      ref.invalidate(prescriptionsProvider);
      if (!mounted) return;
      setState(() {
        _file = null;
        _progress = null;
        _patientController.clear();
        _phoneController.clear();
        _noteController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نسخه با موفقیت ارسال شد و در صف بررسی قرار گرفت.'),
        ),
      );
    } catch (error) {
      if (!await _handleExpiredSession(error) && mounted) {
        setState(() => _error = '$error');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _cancel(Prescription prescription) async {
    try {
      await ref.read(prescriptionRepositoryProvider).cancel(prescription.id);
      ref.invalidate(prescriptionsProvider);
    } catch (error) {
      if (!await _handleExpiredSession(error) && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  Future<void> _respond(Prescription prescription) async {
    final controller = TextEditingController();
    final response = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('پاسخ به فارمسست'),
        content: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 5,
          decoration: InputDecoration(
            hintText: DariStrings.translate('توضیح مورد نیاز را بنویسید...'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('ارسال پاسخ'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (response == null || response.isEmpty) return;
    try {
      await ref
          .read(prescriptionRepositoryProvider)
          .respond(prescription.id, response);
      ref.invalidate(prescriptionsProvider);
    } catch (error) {
      if (!await _handleExpiredSession(error) && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  Future<void> _addAuthorizedBundle(Prescription prescription) async {
    setState(() => _addingBundleId = prescription.id);
    try {
      final result = await ref
          .read(cartProvider.notifier)
          .addPrescriptionBundle(prescription.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.added > 0
                ? DariStrings.t(
                    '${result.added} دوای تأییدشده به سبد افزوده شد. سبد را بررسی و خودتان پرداخت را تأیید کنید.',
                    '${result.added} approved medicine item(s) were added. Review the cart and confirm checkout yourself.',
                  )
                : DariStrings.translate(
                    'دواهای تأییدشده از قبل در سبد شما است.',
                  ),
          ),
          action: SnackBarAction(
            label: 'سبد',
            onPressed: () => context.go('/cart'),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _addingBundleId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prescriptions = ref.watch(prescriptionsProvider);
    return MainScaffold(
      destination: CustomerDestination.prescriptions,
      fallbackPath: '/catalogue',
      child: Scaffold(
        appBar: const V2CustomerTopBar(),
        body: RefreshIndicator(
          onRefresh: () async => ref.invalidate(prescriptionsProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              const _Intro(),
              const SizedBox(height: 14),
              _UploadCard(
                file: _file,
                patientController: _patientController,
                phoneController: _phoneController,
                noteController: _noteController,
                progress: _progress,
                error: _error,
                submitting: _submitting,
                onPick: _chooseSource,
                onRetake: () => _pick(PrescriptionPickSource.camera),
                onRemove: _removeFile,
                onSubmit: _submit,
              ),
              const SizedBox(height: 24),
              Text(
                'تاریخچه نسخه‌ها',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              prescriptions.when(
                loading: () => const SkeletonBox(height: 180),
                error: (error, _) => AsyncMessage(
                  message: '$error',
                  onRetry: () => ref.invalidate(prescriptionsProvider),
                ),
                data: (items) => items.isEmpty
                    ? const EmptyMessage(
                        'هنوز نسخه‌ای ندارید',
                        'پس از ارسال، وضعیت بررسی در همین‌جا نمایش داده می‌شود.',
                        icon: Icons.assignment_outlined,
                      )
                    : Column(
                        children: items
                            .map(
                              (item) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _PrescriptionCard(
                                  prescription: item,
                                  requestedMedicineId:
                                      widget.requestedMedicineId,
                                  onCancel: () => _cancel(item),
                                  onRespond: () => _respond(item),
                                  addingBundle: _addingBundleId == item.id,
                                  onAddBundle: () => _addAuthorizedBundle(item),
                                ),
                              ),
                            )
                            .toList(),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: DarmaltonColors.mint,
      borderRadius: BorderRadius.circular(DarmaltonRadius.large),
    ),
    child: const Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'نسخه داکتر خود را ارسال کنید',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19),
              ),
              SizedBox(height: 8),
              Text(
                'فایل خصوصی می‌ماند و فقط شما و تیم مجاز داروخانه آن را می‌بینید.',
              ),
            ],
          ),
        ),
        SizedBox(width: 14),
        Icon(Icons.assignment_add, size: 66, color: DarmaltonColors.teal),
      ],
    ),
  );
}

class _UploadCard extends StatelessWidget {
  const _UploadCard({
    required this.file,
    required this.patientController,
    required this.phoneController,
    required this.noteController,
    required this.progress,
    required this.error,
    required this.submitting,
    required this.onPick,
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
  final bool submitting;
  final VoidCallback onPick;
  final VoidCallback onRetake;
  final VoidCallback onRemove;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => DarmaltonCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const CircleAvatar(
          radius: 38,
          backgroundColor: DarmaltonColors.mint,
          foregroundColor: DarmaltonColors.teal,
          child: Icon(Icons.cloud_upload_outlined, size: 42),
        ),
        const SizedBox(height: 12),
        const Text(
          'JPG، PNG یا PDF تا ۱۰ مگابایت',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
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
        OutlinedButton.icon(
          key: const Key('prescription-source-button'),
          onPressed: submitting ? null : onPick,
          icon: const Icon(Icons.attach_file),
          label: Text(file?.name ?? 'افزودن عکس یا فایل نسخه'),
        ),
        if (file != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              if (file!.isImage) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: submitting ? null : onRetake,
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('عکس دوباره'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TextButton.icon(
                  onPressed: submitting ? null : onRemove,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFA95050),
                  ),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف'),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        TextField(
          controller: patientController,
          decoration: InputDecoration(
            labelText: DariStrings.translate('نام مریض (اختیاری)'),
            prefixIcon: const Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: phoneController,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: DariStrings.translate('شماره تماس'),
            prefixIcon: const Icon(Icons.phone_outlined),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: noteController,
          minLines: 2,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: DariStrings.translate('یادداشت (اختیاری)'),
            prefixIcon: const Icon(Icons.edit_note_outlined),
          ),
        ),
        if (progress != null) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 5),
          Text(
            DariStrings.t(
              '${((progress ?? 0) * 100).round()}٪ ارسال شد',
              '${((progress ?? 0) * 100).round()}% uploaded',
            ),
            textAlign: TextAlign.center,
          ),
        ],
        if (error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(error, style: const TextStyle(color: DarmaltonColors.danger)),
        ],
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('prescription-upload-button'),
          onPressed: submitting ? null : onSubmit,
          icon: const Icon(Icons.send_outlined),
          label: Text(submitting ? 'در حال ارسال...' : 'ارسال برای بررسی'),
        ),
      ],
    ),
  );
}

class _PrescriptionCard extends StatelessWidget {
  const _PrescriptionCard({
    required this.prescription,
    required this.requestedMedicineId,
    required this.onCancel,
    required this.onRespond,
    required this.addingBundle,
    required this.onAddBundle,
  });

  final Prescription prescription;
  final String? requestedMedicineId;
  final VoidCallback onCancel;
  final VoidCallback onRespond;
  final bool addingBundle;
  final VoidCallback onAddBundle;

  @override
  Widget build(BuildContext context) {
    final warning = {
      'REJECTED',
      'EXPIRED',
      'CANCELLED',
    }.contains(prescription.status);
    final (statusColor, statusSurface) = switch (prescription.status) {
      'APPROVED' => (const Color(0xFF247446), const Color(0xFFE5F5EB)),
      'CLARIFICATION_REQUESTED' || 'EXPIRED' => (
        const Color(0xFF87551F),
        const Color(0xFFF9EAD9),
      ),
      'CANCELLED' || 'REJECTED' => (
        const Color(0xFFA95050),
        const Color(0xFFF8EEEE),
      ),
      _ => (const Color(0xFF465A60), const Color(0xFFEEF6F7)),
    };
    return DarmaltonCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  prescription.patientName.isEmpty
                      ? 'نسخه مشتری'
                      : prescription.patientName,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StatusChip(
                label: prescriptionStatusLabel(prescription.status),
                icon: warning
                    ? Icons.cancel_outlined
                    : prescription.status == 'APPROVED'
                    ? Icons.check_circle_outline
                    : Icons.schedule_outlined,
                color: statusColor,
                backgroundColor: statusSurface,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _date(prescription.createdAt),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (prescription.customerVisibleNote.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(prescription.customerVisibleNote),
          ],
          if (prescription.clarificationRequest.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF4D8),
                borderRadius: BorderRadius.circular(DarmaltonRadius.small),
              ),
              child: Text(
                DariStrings.t(
                  'توضیح خواسته‌شده: ${prescription.clarificationRequest}',
                  'Requested clarification: ${prescription.clarificationRequest}',
                ),
              ),
            ),
          ],
          if (prescription.authorizedMedicines.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'دواهای تأییدشده',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            ...prescription.authorizedMedicines.map(
              (authorized) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(authorized.medicineName),
                subtitle: Text(
                  '${DariStrings.t('تا ${authorized.maxQuantity} عدد', 'Up to ${authorized.maxQuantity}')}${authorized.instructions.isEmpty ? '' : ' · ${authorized.instructions}'}',
                ),
              ),
            ),
            if (prescription.canAddToCart &&
                (requestedMedicineId == null ||
                    prescription.authorizedMedicines.any(
                      (item) => item.medicineId == requestedMedicineId,
                    ))) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: addingBundle ? null : onAddBundle,
                icon: addingBundle
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_shopping_cart_outlined),
                label: Text(
                  addingBundle
                      ? 'در حال افزودن…'
                      : 'افزودن همه دواهای تأییدشده به سبد',
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'سفارش ساخته نمی‌شود؛ قیمت، موجودی، آدرس و پرداخت نقدی را پیش از ثبت نهایی بررسی می‌کنید.',
                style: TextStyle(fontSize: 12, color: DarmaltonColors.muted),
              ),
            ],
          ],
          if (prescription.canRespond) ...[
            const SizedBox(height: 10),
            FilledButton(
              onPressed: onRespond,
              child: const Text('پاسخ به فارمسست'),
            ),
          ],
          if (prescription.canCancel)
            TextButton(
              onPressed: onCancel,
              style: TextButton.styleFrom(
                foregroundColor: DarmaltonColors.danger,
              ),
              child: const Text('لغو درخواست'),
            ),
        ],
      ),
    );
  }
}

String _date(DateTime value) {
  final date = value.toLocal();
  return '${date.year.toString().padLeft(4, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/'
      '${date.day.toString().padLeft(2, '0')}';
}
