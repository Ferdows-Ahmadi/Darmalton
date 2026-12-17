import 'prescription_upload_card.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'prescription_record.dart';
import '../../presentation/v2/tokens.dart';
import '../cart/cart_components.dart' show cartCount;
import '../../core/customer_demo.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/auth_gate.dart';
import '../../core/design_system.dart';
import '../../core/localized_text.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/phone_number.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart';
import '../../presentation/v2/workflow_header.dart';
import 'prescription_picker.dart';

class PrescriptionScreen extends ConsumerStatefulWidget {
  const PrescriptionScreen({
    this.requestedMedicineId,
    this.recordId,
    super.key,
  });

  final String? requestedMedicineId;
  final String? recordId;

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
  bool _picking = false;
  String _error = '';
  final _issues = <String, String>{};
  final _targets = {
    for (final field in [
      'document',
      'patient_name',
      'contact_phone',
      'customer_note',
    ])
      field: GlobalKey(),
  };

  void _revealIssue() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final field in _targets.keys) {
        final target = _targets[field]?.currentContext;
        if (_issues.containsKey(field) && target != null) {
          Scrollable.ensureVisible(target, alignment: 0.2);
          return;
        }
      }
    });
  }

  String _requestFailure(Object error) {
    if (error is ApiException && error.statusCode == 429) {
      return DariStrings.rateLimit();
    }
    return DariStrings.t(
      'درخواست انجام نشد. اتصال خود را بررسی و دوباره کوشش کنید.',
      'Could not complete this request. Check your connection and try again.',
    );
  }

  String _fieldIssue(String field) => switch (field) {
    'document' => DariStrings.t(
      'یک عکس خوانا یا فایل PDF تا ۱۰ مگابایت انتخاب کنید.',
      'Choose a readable JPG, PNG or PDF file up to 10 MB.',
    ),
    'contact_phone' => DariStrings.t(
      'شماره معتبر افغانستان را مانند +93 700 123 456 وارد کنید.',
      'Enter a valid Afghan number, such as +93 700 123 456.',
    ),
    'patient_name' => DariStrings.t(
      'نام مریض باید حداکثر ۱۸۰ نویسه باشد.',
      'Use 180 characters or fewer for the patient name.',
    ),
    _ => DariStrings.t(
      'یادداشت را بررسی و دوباره ارسال کنید.',
      'Check the note and submit again.',
    ),
  };

  Future<bool> _handleExpiredSession(Object error) async {
    if (error is! ApiException || error.statusCode != 401) return false;
    await ref.read(authProvider.notifier).sessionExpired();
    if (!mounted) return true;
    context.go(
      authenticationLocation('login', GoRouterState.of(context).uri.toString()),
    );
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

  Future<void> _chooseDemoSample() async {
    final approve = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                DariStrings.t(
                  'نمونهٔ تأیید آزمایشی',
                  'Sample for simulated approval',
                ),
              ),
              onTap: () => Navigator.pop(ctx, true),
            ),
            ListTile(
              title: Text(
                DariStrings.t(
                  'نمونهٔ رد آزمایشی',
                  'Sample for simulated rejection',
                ),
              ),
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (approve == null || !mounted) return;
    final api = ref.read(apiClientProvider);
    try {
      var id = widget.requestedMedicineId;
      if (id == null) {
        final response = await api.get<Map<String, dynamic>>(
          '/medicines/',
          query: {
            'prescription_required': 'true',
            'in_stock': 'true',
            'page_size': 60,
          },
        );
        final options = (response.data!['results'] as List)
            .map(
              (row) => Medicine.fromJson(Map<String, dynamic>.from(row as Map)),
            )
            .where((m) => m.dispensingStatus == 'prescription' && m.inStock)
            .toList();
        if (!mounted) return;
        if (options.isEmpty) throw const ApiException('No eligible sample.');
        id = await showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final m in options)
                  ListTile(
                    title: Text(m.displayName),
                    subtitle: Text(
                      [
                        if (m.retailPackSummary case final summary?)
                          summary
                        else ...[
                          m.strength,
                          m.packSize,
                        ],
                        m.sku,
                      ].where((s) => s.isNotEmpty).join(' · '),
                    ),
                    onTap: () => Navigator.pop(ctx, m.id),
                  ),
              ],
            ),
          ),
        );
        if (id == null || !mounted) return;
      }
      final bytes = await api.syntheticPrescription(id, approve: approve);
      final name = approve ? 'demo-approval.png' : 'demo-rejection.png';
      final file = File(
        [
          Directory.systemTemp.path,
          'darmalton-${DateTime.now().microsecondsSinceEpoch}-$name',
        ].join(Platform.pathSeparator),
      );
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) {
        await file.delete();
        return;
      }
      await _file?.deleteIfTemporary();
      if (!mounted) {
        await file.delete();
        return;
      }
      setState(() {
        _file = PrescriptionDocument(
          path: file.path,
          name: name,
          size: bytes.length,
          temporary: true,
          isImage: true,
        );
        _error = '';
        _issues.remove('document');
      });
    } catch (error) {
      if (mounted) setState(() => _error = _requestFailure(error));
    }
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
                leading: const Icon(StitchSymbols.photoCamera),
                title: const Text('عکس گرفتن'),
                onTap: () =>
                    Navigator.pop(context, PrescriptionPickSource.camera),
              ),
              ListTile(
                key: const Key('prescription-gallery-option'),
                leading: const Icon(StitchSymbols.photoLibrary),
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
    if (mounted && source != null) await _pick(source);
  }

  Future<void> _pick(PrescriptionPickSource source) async {
    if (_picking || _submitting) return;
    _picking = true;
    try {
      final selected = await ref.read(prescriptionPickerProvider).pick(source);
      if (selected == null) return;
      if (!mounted) {
        await selected.deleteIfTemporary();
        return;
      }
      final previous = _file;
      setState(() {
        _file = selected;
        _issues.remove('document');
        _error = '';
      });
      if (previous?.path != selected.path) await previous?.deleteIfTemporary();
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
    } on FormatException catch (error) {
      if (mounted) {
        setState(
          () => _issues['document'] = DariStrings.translate(error.message),
        );
      }
    } catch (error) {
      if (mounted) setState(() => _error = _requestFailure(error));
    } finally {
      _picking = false;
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
    if (_submitting || _picking) return;
    final issues = <String, String>{
      if (file == null)
        'document': DariStrings.t(
          'نخست عکس یا فایل نسخه را انتخاب کنید.',
          'Choose your prescription file first.',
        ),
      if (!customerDemo && _patientController.text.trim().runes.length > 180)
        'patient_name': _fieldIssue('patient_name'),
      if (!customerDemo &&
          validateAfghanPhone(_phoneController.text, optional: true) != null)
        'contact_phone': _fieldIssue('contact_phone'),
    };
    setState(() {
      _error = '';
      _issues
        ..clear()
        ..addAll(issues);
    });
    if (file == null || issues.isNotEmpty) {
      _revealIssue();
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
            fields: customerDemo
                ? const <String, String>{}
                : {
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
      if (!mounted) return;
      ref.invalidate(prescriptionsProvider);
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
      if (mounted && !await _handleExpiredSession(error) && mounted) {
        setState(() {
          if (error is ApiException) {
            for (final field in error.fields.keys.where(_targets.containsKey)) {
              _issues[field] = _fieldIssue(field);
            }
          }
          if (_issues.isEmpty) _error = _requestFailure(error);
        });
        _revealIssue();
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
      if (mounted && !await _handleExpiredSession(error) && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_requestFailure(error))));
      }
    }
  }

  Future<void> _respond(Prescription prescription) async {
    final controller = TextEditingController();
    final sampleReply = DariStrings.t(
      'پاسخ نمونه برای بررسی نسخهٔ آزمایشی.',
      'Sample reply for the demonstration prescription.',
    );
    final response = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('پاسخ به فارمسست'),
        content: customerDemo
            ? Text(sampleReply)
            : TextField(
                controller: controller,
                minLines: 3,
                maxLines: 5,
                decoration: InputDecoration(
                  hintText: DariStrings.translate(
                    'توضیح مورد نیاز را بنویسید...',
                  ),
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              customerDemo ? sampleReply : controller.text.trim(),
            ),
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
      if (mounted && !await _handleExpiredSession(error) && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_requestFailure(error))));
      }
    }
  }

  Future<void> _addApprovedMedicines(Prescription prescription) async {
    if (_addingBundleId != null) return;
    setState(() => _addingBundleId = prescription.id);
    try {
      await ref
          .read(cartProvider.notifier)
          .addApprovedMedicines(
            prescription.id,
            medicineId: widget.requestedMedicineId,
          );
      if (!mounted) return;
      context.go('/cart');
    } catch (error) {
      if (mounted && !await _handleExpiredSession(error) && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_requestFailure(error))));
      }
    } finally {
      if (mounted) setState(() => _addingBundleId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.recordId case final id?) return PrescriptionRecordScreen(id: id);
    final prescriptions = ref.watch(prescriptionsProvider);
    return MainScaffold(
      destination: CustomerDestination.prescriptions,
      fallbackPath: '/catalogue',
      child: Scaffold(
        appBar: WorkflowHeader(
          DariStrings.t('ارسال نسخه', 'Upload prescription'),
          height: WorkflowHeader.compactHeight,
        ),
        backgroundColor: V2.of(context).surface,
        body: RefreshIndicator(
          onRefresh: () async => ref.invalidate(prescriptionsProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              _Intro(
                choose: !customerDemo && _file == null && !_submitting
                    ? _chooseSource
                    : null,
              ),
              const SizedBox(height: 14),
              PrescriptionUploadCard(
                file: _file,
                patientController: _patientController,
                phoneController: _phoneController,
                noteController: _noteController,
                progress: _progress,
                error: _error,
                issues: _issues,
                targets: _targets,
                onEdit: (field) {
                  if (_issues.containsKey(field)) {
                    setState(() => _issues.remove(field));
                  }
                },
                submitting: _submitting,
                onDirectPick: customerDemo ? null : _pick,
                onPick: customerDemo ? _chooseDemoSample : _chooseSource,
                onRetake: customerDemo
                    ? _chooseDemoSample
                    : () => _pick(PrescriptionPickSource.camera),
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
                  message: _requestFailure(error),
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
                                  onResubmit: customerDemo
                                      ? _chooseDemoSample
                                      : _chooseSource,
                                  onRespond: () => _respond(item),
                                  addingBundle: _addingBundleId == item.id,
                                  onAddBundle: () =>
                                      _addApprovedMedicines(item),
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
  const _Intro({this.choose});
  final VoidCallback? choose;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Material(
        color: V2.of(context).tint,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          key: choose == null ? null : const Key('prescription-source-button'),
          onTap: choose,
          child: SizedBox(
            height: 158,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.asset(
                  'assets/stitch/prescription.webp',
                  fit: BoxFit.cover,
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FractionallySizedBox(
                    widthFactor: .56,
                    heightFactor: 1,
                    child: ColoredBox(
                      color: V2.of(context).surface.withAlpha(0xe6),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DariStrings.t(
                                'خدمات نسخه',
                                'Prescription service',
                              ),
                              style: V2.text(11, color: V2.of(context).action),
                            ),
                            Text(
                              DariStrings.t(
                                'ارسال آسان و مطمئن نسخه',
                                'Send your prescription securely',
                              ),
                              style: V2.text(
                                17,
                                color: V2.of(context).ink,
                                weight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              DariStrings.t(
                                'نسخه را برای بررسی فارمسست بفرستید.',
                                'A pharmacist reviews your prescription.',
                              ),
                              style: V2.of(context).text(11),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        children: [
          for (final step in [
            ('۱', DariStrings.t('ارسال نسخه', 'Upload')),
            ('۲', DariStrings.t('بررسی فارمسست', 'Review')),
            ('۳', DariStrings.t('آماده‌سازی', 'Preparation')),
          ])
            Text(
              '${step.$1}   ${step.$2}',
              style: V2.of(context).text(11, weight: FontWeight.w600),
            ),
        ],
      ),
    ],
  );
}

class _PrescriptionCard extends ConsumerWidget {
  const _PrescriptionCard({
    required this.prescription,
    required this.requestedMedicineId,
    required this.onCancel,
    required this.onRespond,
    required this.addingBundle,
    required this.onAddBundle,
    required this.onResubmit,
  });

  final Prescription prescription;
  final String? requestedMedicineId;
  final VoidCallback onCancel;
  final VoidCallback onRespond;
  final bool addingBundle;
  final VoidCallback onAddBundle, onResubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final warning = {
      'REJECTED',
      'EXPIRED',
      'CANCELLED',
    }.contains(prescription.effectiveStatus);
    final (statusColor, statusSurface) = switch (prescription.effectiveStatus) {
      'APPROVED' => (
        V2.of(context).adapt(const Color(0xff247446), V2.of(context).success),
        V2
            .of(context)
            .adapt(const Color(0xffe5f5eb), V2.of(context).successSurface),
      ),
      'USED' => (
        V2.of(context).adapt(const Color(0xff455d69), V2.of(context).muted),
        V2.of(context).adapt(const Color(0xffedf2f5), V2.of(context).ice),
      ),
      'CLARIFICATION_REQUESTED' || 'EXPIRED' => (
        V2
            .of(context)
            .adapt(const Color(0xff424b50), V2.of(context).deepTintInk),
        V2.of(context).adapt(const Color(0xfff1f2f3), V2.of(context).tint),
      ),
      'CANCELLED' || 'REJECTED' => (
        V2.of(context).adapt(const Color(0xffa95050), V2.of(context).danger),
        V2.of(context).adapt(const Color(0xfff8eeee), V2.of(context).tint),
      ),
      _ => (
        V2.of(context).adapt(const Color(0xff465a60), V2.of(context).muted),
        V2.of(context).adapt(const Color(0xffeef6f7), V2.of(context).ice),
      ),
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
                label: prescription.effectiveStatus == 'USED'
                    ? DariStrings.t(
                        'اجازهٔ نسخه به‌طور کامل استفاده شده',
                        'Authorization fully used',
                      )
                    : prescriptionStatusLabel(prescription.effectiveStatus),
                icon: warning
                    ? Icons.cancel_outlined
                    : prescription.effectiveStatus == 'APPROVED'
                    ? StitchSymbols.checkCircle
                    : StitchSymbols.schedule,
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
          TextButton.icon(
            onPressed: () =>
                context.push('/prescription?record=${prescription.id}'),
            icon: const Icon(Icons.description_outlined),
            label: Text(
              DariStrings.t('جزئیات و پیوست نسخه', 'Details and attachment'),
            ),
          ),
          if (prescription.customerVisibleNote.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              customerDemo &&
                      prescription.customerVisibleNote ==
                          'Demo sample rejected.'
                  ? DariStrings.t(
                      'نسخهٔ آزمایشی رد شد.',
                      'Demo sample rejected.',
                      pashto: 'ازمایښتي نسخه رد شوه.',
                    )
                  : prescription.customerVisibleNote,
            ),
          ],
          if (prescription.clarificationRequest.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: V2
                    .of(context)
                    .adapt(const Color(0xfffff4d8), V2.of(context).tint),
                borderRadius: BorderRadius.circular(DarmaltonRadius.small),
              ),
              child: Text(
                DariStrings.t(
                  'توضیح خواسته‌شده: ${prescription.clarificationRequest}',
                  'Requested clarification: ${prescription.clarificationRequest}',
                  pashto: 'د وضاحت غوښتنه ${prescription.clarificationRequest}',
                ),
              ),
            ),
          ],
          if ({
            'REJECTED',
            'EXPIRED',
            'USED',
          }.contains(prescription.effectiveStatus))
            TextButton.icon(
              onPressed: onResubmit,
              icon: const Icon(StitchSymbols.uploadFile),
              label: Text(
                DariStrings.t('ارسال نسخهٔ جدید', 'Submit a new prescription'),
              ),
            ),
          if (prescription.expiresAt case final expiry?)
            Text(
              DariStrings.t('تاریخ انقضا: ', 'Expires on ') +
                  MaterialLocalizations.of(
                    context,
                  ).formatMediumDate(expiry.toLocal()),
            ),
          if (prescription.authorizedMedicines.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'دواهای تأییدشده',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            ...prescription.authorizedMedicines.map(
              (authorized) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  authorized.pack?.name.isNotEmpty == true
                      ? authorized.pack!.name
                      : authorized.medicineName,
                ),
                subtitle: Text(
                  [
                    if (authorized.pack case final pack?) ...[
                      pack.metadata,
                      pack.form,
                      pack.sku,
                    ],
                    DariStrings.t(
                      'تعداد مجاز: ${cartCount(authorized.maxQuantity)} بسته',
                      'Authorized: ${authorized.maxQuantity} packs',
                      pashto:
                          'اجازه شوې بستې ${cartCount(authorized.maxQuantity)}',
                    ),
                    if (authorized.remainingQuantity case final n?)
                      DariStrings.t(
                        'قابل افزودن: ${cartCount(n)} بسته',
                        'Remaining to add: $n',
                        pashto: 'د زیاتولو لپاره پاتې بستې ${cartCount(n)}',
                      ),
                    authorized.instructions,
                  ].where((field) => field.isNotEmpty).join(' · '),
                ),
              ),
            ),
            if (prescription.hasUsableApproval &&
                (requestedMedicineId == null ||
                    prescription.authorizedMedicines.any(
                      (item) => item.medicineId == requestedMedicineId,
                    ))) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                key: ValueKey('approved-cart-${prescription.id}'),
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
                      : requestedMedicineId != null
                      ? DariStrings.t(
                          'افزودن همین بسته به سبد',
                          'Add this pack to cart',
                        )
                      : 'افزودن همه دواهای تأییدشده به سبد',
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'سفارش ساخته نمی‌شود؛ قیمت، موجودی، آدرس و پرداخت نقدی را پیش از ثبت نهایی بررسی می‌کنید.',
                style: TextStyle(fontSize: 12, color: V2.of(context).muted),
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
                foregroundColor: V2.of(context).danger,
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
