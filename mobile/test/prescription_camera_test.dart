import 'dart:async';
import 'dart:io';

import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/prescription/prescription_picker.dart';
import 'package:darmalton_pharmacy/src/features/prescription/prescription_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePicker implements PrescriptionPickerGateway {
  PrescriptionDocument? result;
  Object? error;
  final calls = <PrescriptionPickSource>[];

  @override
  Future<PrescriptionDocument?> pick(PrescriptionPickSource source) async {
    calls.add(source);
    if (error != null) throw error!;
    return result;
  }
}

class FakePrescriptionRepository implements PrescriptionRepositoryBase {
  int failuresRemaining = 0;
  int uploads = 0;

  @override
  Future<Prescription> upload({
    required String filePath,
    required String filename,
    required Map<String, String> fields,
    void Function(int sent, int total)? onProgress,
  }) async {
    uploads += 1;
    onProgress?.call(5, 10);
    if (failuresRemaining > 0) {
      failuresRemaining -= 1;
      throw Exception('temporary upload failure');
    }
    return Prescription(
      id: 'prescription-id',
      patientName: '',
      status: 'SUBMITTED',
      customerVisibleNote: '',
      clarificationRequest: '',
      customerResponse: '',
      createdAt: DateTime.utc(2026),
      canCancel: true,
      canRespond: false,
      canAddToCart: false,
      authorizedMedicines: const [],
      history: const [],
    );
  }

  @override
  Future<void> cancel(String id) async {}

  @override
  Future<void> respond(String id, String message) async {}
}

Widget harness(FakePicker picker, FakePrescriptionRepository repository) =>
    ProviderScope(
      overrides: [
        prescriptionPickerProvider.overrideWithValue(picker),
        prescriptionRepositoryProvider.overrideWithValue(repository),
        prescriptionsProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(
        locale: Locale('fa'),
        supportedLocales: [Locale('fa')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: PrescriptionScreen(),
      ),
    );

Future<void> openPicker(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('prescription-source-button')));
  await tester.pumpAndSettle();
}

class DelayedPicker extends FakePicker {
  final resultFuture = Completer<PrescriptionDocument?>();

  @override
  Future<PrescriptionDocument?> pick(PrescriptionPickSource source) {
    calls.add(source);
    return resultFuture.future;
  }
}

class TemporaryCapture extends PrescriptionDocument {
  TemporaryCapture()
    : super(
        path: 'capture.jpg',
        name: 'capture.jpg',
        temporary: true,
        size: 32,
        isImage: true,
      );
  bool cleaned = false;

  @override
  Future<void> deleteIfTemporary() async {
    cleaned = true;
  }
}

void main() {
  setUp(() => DariStrings.configure('fa'));
  testWidgets('late picker results are discarded after leaving the screen', (
    tester,
  ) async {
    final picker = DelayedPicker();
    final repository = FakePrescriptionRepository();
    await tester.pumpWidget(harness(picker, repository));
    await tester.pumpAndSettle();
    final choose = find.byKey(const Key('prescription-direct-camera'));
    await tester.ensureVisible(choose);
    await tester.tap(choose);
    await tester.tap(choose);
    await tester.pumpAndSettle();
    expect(picker.calls.length, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    final capture = TemporaryCapture();
    picker.resultFuture.complete(capture);
    await tester.pump();
    expect(capture.cleaned, isTrue);
    expect(repository.uploads, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('prescription source sheet exposes camera, gallery, and file', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(FakePicker(), FakePrescriptionRepository()),
    );
    await tester.pumpAndSettle();
    await openPicker(tester);

    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('عکس گرفتن'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('انتخاب از گالری'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('انتخاب فایل'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'each upload shortcut opens the matching system source without submitting',
    (tester) async {
      final picker = FakePicker(), repository = FakePrescriptionRepository();
      await tester.pumpWidget(harness(picker, repository));
      await tester.pumpAndSettle();
      for (final source in PrescriptionPickSource.values) {
        final button = find.byKey(Key('prescription-direct-${source.name}'));
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(picker.calls.last, source);
      }
      expect(repository.uploads, 0);
    },
  );
  testWidgets('camera permission denial is explained', (tester) async {
    final picker = FakePicker()
      ..error = PlatformException(code: 'camera_access_denied');
    await tester.pumpWidget(harness(picker, FakePrescriptionRepository()));
    await tester.pumpAndSettle();
    await openPicker(tester);
    await tester.tap(find.byKey(const Key('prescription-camera-option')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('اجازه دسترسی داده نشد'), findsOneWidget);
  });

  testWidgets('cancelled capture leaves the upload empty', (tester) async {
    await tester.pumpWidget(
      harness(FakePicker(), FakePrescriptionRepository()),
    );
    await tester.pumpAndSettle();
    await openPicker(tester);
    await tester.tap(find.byKey(const Key('prescription-camera-option')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('prescription-source-button')), findsOneWidget);
    expect(find.byKey(const Key('prescription-direct-camera')), findsOneWidget);
    expect(find.text('عکس دوباره'), findsNothing);
  });

  testWidgets('captured image previews with retake controls', (tester) async {
    final image = File('assets/stitch/welcome.webp');
    final imageLength = await tester.runAsync(image.length);
    final picker = FakePicker()
      ..result = PrescriptionDocument(
        path: image.path,
        name: 'prescription.jpg',
        size: imageLength!,
        temporary: false,
        isImage: true,
      );
    await tester.pumpWidget(harness(picker, FakePrescriptionRepository()));
    await tester.pumpAndSettle();
    await openPicker(tester);
    await tester.tap(find.byKey(const Key('prescription-camera-option')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('prescription.jpg'), findsOneWidget);
    expect(find.text('عکس دوباره'), findsOneWidget);
  });

  testWidgets(
    'missing file and invalid contact phone are explained at their controls before upload',
    (tester) async {
      final repository = FakePrescriptionRepository();
      final picker = FakePicker()
        ..result = const PrescriptionDocument(
          path: 'selected.pdf',
          name: 'selected.pdf',
          size: 8,
          temporary: false,
          isImage: false,
        );
      await tester.pumpWidget(harness(picker, repository));
      await tester.pumpAndSettle();
      final submit = find.byKey(const Key('prescription-upload-button'));
      await Scrollable.ensureVisible(tester.element(submit), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        find.text('نخست عکس یا فایل نسخه را انتخاب کنید.'),
        findsOneWidget,
      );
      final choose = find.byKey(const Key('prescription-direct-file'));
      await Scrollable.ensureVisible(tester.element(choose), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(choose);
      await tester.pumpAndSettle();
      final phone = find.byWidgetPredicate(
        (w) => w is TextField && w.keyboardType == TextInputType.phone,
      );
      await Scrollable.ensureVisible(tester.element(phone), alignment: .4);
      await tester.pumpAndSettle();
      await tester.enterText(phone, '123');
      await Scrollable.ensureVisible(tester.element(submit), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(phone).decoration!.errorText,
        contains('+93'),
      );
      expect(repository.uploads, 0);
      await tester.enterText(phone, '0700123456');
      await tester.pump();
      expect(tester.widget<TextField>(phone).decoration!.errorText, isNull);
    },
  );
  testWidgets('failed upload can retry and succeeds without losing selection', (
    tester,
  ) async {
    final directory = await tester.runAsync(
      () => Directory.systemTemp.createTemp('darmalton-rx-test'),
    );
    addTearDown(() => directory!.deleteSync(recursive: true));
    final document = File('${directory!.path}/prescription.pdf');
    await tester.runAsync(
      () => document.writeAsBytes([0x25, 0x50, 0x44, 0x46]),
    );
    final picker = FakePicker()
      ..result = PrescriptionDocument(
        path: document.path,
        name: 'prescription.pdf',
        size: document.lengthSync(),
        temporary: false,
        isImage: false,
      );
    final repository = FakePrescriptionRepository()..failuresRemaining = 1;
    await tester.pumpWidget(harness(picker, repository));
    await tester.pumpAndSettle();
    await openPicker(tester);
    await tester.tap(find.byKey(const Key('prescription-camera-option')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('prescription.pdf'), findsOneWidget);

    final uploadButton = find.byKey(const Key('prescription-upload-button'));
    await tester.ensureVisible(uploadButton);
    await tester.pumpAndSettle();
    await tester.tap(uploadButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('temporary upload failure'), findsNothing);
    expect(find.textContaining('درخواست انجام نشد'), findsOneWidget);
    expect(find.text('prescription.pdf'), findsOneWidget);

    await tester.tap(uploadButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(repository.uploads, 2);
    expect(find.textContaining('نسخه با موفقیت ارسال شد'), findsOneWidget);
  });

  test('temporary documents are removed after use', () async {
    final directory = await Directory.systemTemp.createTemp(
      'darmalton-rx-cleanup-test',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final document = File('${directory.path}/prescription.pdf');
    await document.writeAsBytes([0x25, 0x50, 0x44, 0x46]);
    final selected = PrescriptionDocument(
      path: document.path,
      name: 'prescription.pdf',
      size: await document.length(),
      temporary: true,
      isImage: false,
    );

    await selected.deleteIfTemporary();

    expect(document.existsSync(), isFalse);
  });

  test('oversized and invalid prescription documents are rejected', () {
    const oversized = PrescriptionDocument(
      path: 'unused',
      name: 'prescription.jpg',
      size: maxPrescriptionBytes + 1,
      temporary: false,
      isImage: true,
    );
    const invalid = PrescriptionDocument(
      path: 'unused',
      name: 'prescription.exe',
      size: 10,
      temporary: false,
      isImage: false,
    );
    expect(
      () => validatePrescriptionDocument(oversized),
      throwsFormatException,
    );
    expect(() => validatePrescriptionDocument(invalid), throwsFormatException);
  });
}
