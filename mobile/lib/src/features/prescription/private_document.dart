import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfx/pdfx.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';

/// Keep the private document in this route. No public URL or shared file.
class PrivateDocumentView extends ConsumerStatefulWidget {
  const PrivateDocumentView({
    super.key,
    required this.load,
    required this.owner,
  });
  final Future<List<int>> Function() load;
  final String owner;
  @override
  ConsumerState<PrivateDocumentView> createState() => _DocumentState();
}

class _DocumentState extends ConsumerState<PrivateDocumentView> {
  Uint8List? bytes;
  PdfControllerPinch? pdf;
  bool failed = false;
  @override
  void initState() {
    super.initState();
    fetch();
  }

  Future<void> fetch() async {
    try {
      final data = Uint8List.fromList(await widget.load());
      if (!mounted || ref.read(authProvider).value?.id != widget.owner) return;
      if (data.length < 4 || data.length > 10 * 1024 * 1024) {
        throw const FormatException();
      }
      if (data[0] == 37 && data[1] == 80 && data[2] == 68 && data[3] == 70) {
        pdf = PdfControllerPinch(document: PdfDocument.openData(data));
      }
      setState(() => bytes = data);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    pdf?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final owned = ref.watch(authProvider).asData?.value?.id == widget.owner;
    final t = DariStrings.t;
    return Scaffold(
      backgroundColor: V2.of(context).surface,
      appBar: AppBar(title: Text(t('مشاهده پیوست', 'View attachment'))),
      body: !owned || failed
          ? Center(
              child: Text(t('پیوست در دسترس نیست.', 'Attachment unavailable.')),
            )
          : bytes == null
          ? const Center(child: CircularProgressIndicator())
          : pdf != null
          ? PdfViewPinch(
              controller: pdf!,
              onDocumentError: (_) {
                if (mounted) setState(() => failed = true);
              },
            )
          : Center(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Image.memory(
                  bytes!,
                  errorBuilder: (_, _, _) => Text(
                    t('تصویر خوانده نشد.', 'Unable to read this image.'),
                  ),
                ),
              ),
            ),
    );
  }
}
