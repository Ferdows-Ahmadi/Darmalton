import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/workflow_header.dart';
import 'private_document.dart';

final _record = FutureProvider.autoDispose
    .family<Map<String, dynamic>, (String, String)>((r, key) async {
      if (r.watch(authProvider).asData?.value?.id != key.$1) {
        throw StateError('Session changed');
      }
      return (await r
              .watch(apiClientProvider)
              .get<Map<String, dynamic>>('/prescriptions/${key.$2}/'))
          .data!;
    });

class PrescriptionRecordScreen extends ConsumerWidget {
  const PrescriptionRecordScreen({required this.id, super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(authProvider).asData?.value?.id, t = DariStrings.t;
    return Scaffold(
      appBar: WorkflowHeader(
        t('جزئیات و تاریخچه نسخه', 'Prescription details and history'),
        fallback: '/prescription',
      ),
      body: owner == null
          ? const SizedBox.shrink()
          : ref
                .watch(_record((owner, id)))
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: TextButton(
                      onPressed: () => ref.invalidate(_record),
                      child: Text(
                        t(
                          'دریافت نسخه ممکن نشد. تلاش مجدد',
                          'Unable to load prescription. Retry',
                        ),
                      ),
                    ),
                  ),
                  data: (json) {
                    final rx = Prescription.fromJson(json),
                        filename = json['original_filename'] as String? ?? '';
                    return ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'RX-${id.split('-').first.toUpperCase()}',
                                  textDirection: TextDirection.ltr,
                                  style: V2
                                      .of(context)
                                      .text(16, weight: FontWeight.bold),
                                ),
                                Text(
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatMediumDate(rx.createdAt.toLocal()),
                                  style: V2.of(context).text(12),
                                ),
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Chip(
                                    label: Text(
                                      prescriptionStatusLabel(
                                        rx.effectiveStatus,
                                      ),
                                    ),
                                  ),
                                ),
                                _RecordAttachment(
                                  key: ValueKey('$owner-$id'),
                                  owner: owner,
                                  id: id,
                                  filename: filename,
                                ),
                                if (rx.customerVisibleNote.isNotEmpty) ...[
                                  Text(
                                    t('یادداشت فارمسست', 'Pharmacist note'),
                                    style: V2
                                        .of(context)
                                        .text(13, weight: FontWeight.bold),
                                  ),
                                  Text(rx.customerVisibleNote),
                                ],
                                if (rx.clarificationRequest.isNotEmpty)
                                  Text(rx.clarificationRequest),
                                if (rx.customerResponse.isNotEmpty)
                                  Text(rx.customerResponse),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          t('تاریخچه نسخه', 'Review history'),
                          style: V2
                              .of(context)
                              .text(15, weight: FontWeight.bold),
                        ),
                        for (final entry in rx.history.reversed)
                          Card(
                            child: ListTile(
                              leading: Icon(
                                StitchSymbols.history,
                                color: V2.of(context).action,
                              ),
                              title: Text(
                                prescriptionStatusLabel(entry.status),
                              ),
                              subtitle: Text(
                                [
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatMediumDate(entry.createdAt.toLocal()),
                                  if (entry.note.isNotEmpty) entry.note,
                                ].join('\n'),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
    );
  }
}

class _RecordAttachment extends ConsumerStatefulWidget {
  const _RecordAttachment({
    super.key,
    required this.owner,
    required this.id,
    required this.filename,
  });
  final String owner, id, filename;
  @override
  ConsumerState<_RecordAttachment> createState() => _AttachmentState();
}

class _AttachmentState extends ConsumerState<_RecordAttachment> {
  Future<Uint8List>? pending;
  bool get isImage =>
      RegExp(r'\.(jpe?g|png)$', caseSensitive: false).hasMatch(widget.filename);
  Future<Uint8List> load() async => Uint8List.fromList(
    await ref
        .read(apiClientProvider)
        .privateDocument('/prescriptions/${widget.id}/file/'),
  );
  void open() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrivateDocumentView(
          owner: widget.owner,
          load: () => pending ??= load(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DariStrings.t;
    if (ref.watch(authProvider).asData?.value?.id != widget.owner) {
      return const SizedBox.shrink();
    }
    if (!isImage) {
      return OutlinedButton.icon(
        onPressed: open,
        icon: const Icon(StitchSymbols.pictureAsPdf),
        label: Text(t('مشاهده پیوست', 'View attachment')),
      );
    }
    return Semantics(
      button: true,
      label: t('بزرگ‌نمایی نسخه', 'Enlarge prescription'),
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(14),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 1.65,
            child: FutureBuilder<Uint8List>(
              future: pending ??= load(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return TextButton(
                    onPressed: () => setState(() => pending = null),
                    child: Text(t('دریافت دوباره پیوست', 'Retry attachment')),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return Image.memory(
                  snapshot.requireData,
                  fit: BoxFit.contain,
                  cacheWidth: 800,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
