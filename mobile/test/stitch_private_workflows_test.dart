import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/prescription/prescription_picker.dart';
import 'package:darmalton_pharmacy/src/features/support/support_center.dart';
import 'package:darmalton_pharmacy/src/features/profile/medical_preferences.dart';
import 'v2_account_test.dart' show Auth, profile;

class _Api extends ApiClient {
  var medicalReads = 0;
  final messages = <Map<String, dynamic>>[], saved = <dynamic>[];
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    if (path.endsWith('/medical-profile/')) medicalReads++;
    final result = path.endsWith('/medical-profile/')
        ? {
            'allergies': ['Latex'],
            'medical_notes': '',
          }
        : path.endsWith('/conversations/')
        ? {
            'results': [
              {
                'id': 'open',
                'topic': 'order',
                'closed': false,
                'updated_at': '2026-12-10T09:15:00Z',
              },
              {
                'id': 'closed',
                'topic': 'payment',
                'closed': true,
                'updated_at': '2026-12-09T09:15:00Z',
              },
            ],
            'next': null,
          }
        : path.endsWith('/messages/')
        ? {'results': messages, 'next': null}
        : {'id': 'thread', 'closed': false};
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: result as T,
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data}) async {
    final payload = data as Map;
    expect(payload.containsKey('author'), false);
    expect(payload.containsKey('from_staff'), false);
    expect(payload['client_id'], matches(RegExp(r'^[a-f0-9-]{36}$')));
    messages.add({
      'id': 'message',
      'body': payload['body'],
      'from_staff': false,
      'mime': '',
    });
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      data: {'id': 'thread'} as T,
    );
  }

  @override
  Future<Response<T>> patch<T>(String path, {Object? data}) async {
    expect(path, '/auth/me/medical-profile/');
    saved.add(data);
    return Response<T>(requestOptions: RequestOptions(path: path));
  }
}

Future<void> _pumpOwned(WidgetTester t, _Api api, Widget child) async {
  DariStrings.configure('en');
  addTearDown(() => DariStrings.configure('fa'));
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(() => Auth(User.fromJson(profile()))),
        apiClientProvider.overrideWithValue(api),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'chat submits once with a replay key and shows the persisted author message',
    (t) async {
      final api = _Api();
      await _pumpOwned(
        t,
        api,
        const SupportChat(owner: 'customer', topic: 'order'),
      );
      await t.enterText(find.byType(TextField), 'Where is my order?');
      await t.tap(find.byTooltip('Send'));
      await t.pumpAndSettle();
      expect(api.messages.length, 1);
      expect(find.text('Where is my order?'), findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'optional medical profile reads on expansion and saves after explicit submission',
    (t) async {
      final api = _Api();
      await _pumpOwned(
        t,
        api,
        const SingleChildScrollView(
          child: MedicalPreferences(owner: 'customer'),
        ),
      );
      expect(api.medicalReads, 0);
      expect(find.text('Latex'), findsNothing);
      await t.tap(find.text('Health information (optional)'));
      await t.pumpAndSettle();
      expect(api.medicalReads, 1);
      expect(find.text('Latex'), findsOneWidget);
      await t.tap(find.text('O+'));
      await t.ensureVisible(find.text('Asthma'));
      await t.tap(find.text('Asthma'));
      final emergencyPhone = find.widgetWithText(TextField, '+93');
      await t.ensureVisible(emergencyPhone);
      await t.enterText(emergencyPhone, '079 884 1120');
      await t.ensureVisible(find.byType(TextField).last);
      await t.enterText(
        find.byType(TextField).last,
        'Contact me before dispensing.',
      );
      await t.pump();
      expect(api.saved, isEmpty);
      expect(
        t
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Save health information'),
            )
            .onPressed,
        isNotNull,
      );
      await t.ensureVisible(find.text('Save health information'));
      await t.tap(find.text('Save health information'));
      await t.pumpAndSettle();
      expect(api.saved.single, {
        'allergies': ['Latex'],
        'blood_group': 'O+',
        'chronic_conditions': ['Asthma'],
        'emergency_phone': '+93798841120',
        'medical_notes': 'Contact me before dispensing.',
      });
    },
  );
  testWidgets('medical fields remain hidden for another account', (t) async {
    final api = _Api();
    await _pumpOwned(
      t,
      api,
      const MedicalPreferences(owner: 'different-customer'),
    );
    expect(find.text('Health information (optional)'), findsNothing);
    expect(api.medicalReads, 0);
    expect(api.saved, isEmpty);
  });
  testWidgets('support history switches to privacy and filters saved threads', (
    t,
  ) async {
    await _pumpOwned(
      t,
      _Api(),
      const SupportHistoryScreen(
        privacyNotice: 'The privacy notice stays available here.',
        showPrivacyFirst: false,
      ),
    );
    expect(find.text('Orders and delivery'), findsOneWidget);
    expect(find.text('Payment help'), findsOneWidget);
    await t.tap(find.widgetWithText(FilterChip, 'Resolved'));
    await t.pumpAndSettle();
    expect(find.text('Orders and delivery'), findsNothing);
    expect(find.text('Payment help'), findsOneWidget);
    await t.tap(find.text('Privacy and data'));
    await t.pumpAndSettle();
    expect(
      find.text('The privacy notice stays available here.'),
      findsOneWidget,
    );
    expect(find.text('Payment help'), findsNothing);
  });
  test(
    'client rejects mismatched file contents before a medical upload',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'darmalton-document-check',
      );
      final file = File('${dir.path}/attachment.pdf');
      await file.writeAsString('Not a PDF');
      try {
        await expectLater(
          validatePrescriptionBytes(
            PrescriptionDocument(
              path: file.path,
              name: 'attachment.pdf',
              size: await file.length(),
              temporary: false,
              isImage: false,
            ),
          ),
          throwsFormatException,
        );
      } finally {
        await file.delete();
        await dir.delete();
      }
    },
  );
}
