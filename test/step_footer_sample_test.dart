import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/screens/proof_of_address_screen.dart';
import 'package:toden_flutter/src/screens/supporting_documents_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/powered_by.dart';
import 'package:toden_flutter/src/widgets/sample_document_action.dart';
import 'package:toden_flutter/src/widgets/step_footer.dart';

// ─── "Use a sample document" pinned above "Protected by" ─────────────────────
//
// On proof of address and on the supporting and company documents the action
// sat in the step's scrolling content, so a tester could have to scroll to
// find it (user, 2026-12-12). The step now wraps it in StepFooter and the
// sheet draws it in StepFooterOutlet, between the scrolling body and
// PoweredBy, only while the step is on and a sample is offered. RN's
// stepFooter.test.ts and the web's step-footer-slot.test.tsx pin the same.

class _Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final body = options.path.endsWith('/sample-documents')
        ? {
            'samples': [
              _sample('sample_utility_bill', 'proof_of_address',
                  ['proof_of_address'], ['utility_bill']),
              _sample('sample_employment_letter', 'supporting_document',
                  ['supporting_document'], ['employment_letter']),
              _sample('sample_signature', 'supporting_document',
                  ['supporting_document'], ['signature', 'signature_specimen']),
              _sample('sample_identity_slip', 'supporting_document',
                  ['supporting_document'], ['identity_slip']),
            ],
          }
        : const <String, dynamic>{};
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _sample(
        String id, String kind, List<String> types, List<String> documents) =>
    {
      'id': id,
      'kind': kind,
      'label': id,
      'mediaTypes': types,
      'documents': documents,
      'imageUrl': 'http://stub/api/v1/assets/sample-documents/$id.jpg',
      'width': 10,
      'height': 10,
    };

class _StubApi extends VerificationApiService {
  _StubApi()
      : super(
            baseUrl: 'http://stub',
            apiKey: 'pk_test_stub',
            httpClientAdapter: _Adapter());

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      const SessionStartResponse(sessionId: 'hs_test', resumed: false);

  @override
  Future<void> saveProgress(
      String sessionId, Map<String, dynamic> progress) async {}
}

VerificationConfig _configWith(List<Map<String, dynamic>> supporting) =>
    VerificationConfig(
      apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      country: 'NG',
      supportingDocuments: SupportingDocumentsConfig.fromJson({
        'enabled': true,
        'types': supporting,
      }),
    );

final _config = VerificationConfig(
  apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  country: 'NG',
  proofOfAddress: ProofOfAddressConfig.fromJson({
    'enabled': true,
    'countries': ['NG'],
    'documentTypes': ['utility_bill'],
  }),
  supportingDocuments: SupportingDocumentsConfig.fromJson({
    'enabled': true,
    'types': [
      {'key': 'employment_letter', 'label': 'Employment letter'},
    ],
  }),
);

/// The step in the real sheet, on a phone.
Future<void> _pump(WidgetTester tester, Widget step,
    {String environment = 'SANDBOX', VerificationConfig? config}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      verificationConfigProvider.overrideWithValue(config ?? _config),
      verificationApiServiceProvider.overrideWithValue(_StubApi()),
      preloadedServerConfigProvider.overrideWithValue(
        ServerSdkConfig(
            status: ServerConfigStatus.ready, environment: environment),
      ),
    ],
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: Scaffold(
        body: VerificationBottomSheet(
          title: 'Step',
          isFullScreen: true,
          child: step,
        ),
      ),
    ),
  ));
  // The list arrives, then the outlet draws what the step pinned.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void _expectPinned(WidgetTester tester) {
  final action = find.byType(SampleDocumentAction);
  expect(action, findsOneWidget);
  expect(find.text('Use a sample document'), findsOneWidget);
  // Drawn by the sheet's outlet, not in the step's scroll content.
  expect(find.ancestor(of: action, matching: find.byType(StepFooterOutlet)),
      findsOneWidget);
  expect(find.ancestor(of: action, matching: find.byType(Scrollable)),
      findsNothing);
  // Under the scrolling body, directly above "Protected by".
  final body = tester.getRect(find
      .descendant(
          of: find.byType(VerificationBottomSheet),
          matching: find.byType(SingleChildScrollView))
      .first);
  final pinned = tester.getRect(action);
  final poweredBy = tester.getRect(find.byType(PoweredBy));
  expect(pinned.top, greaterThanOrEqualTo(body.bottom));
  expect(poweredBy.top, closeTo(pinned.bottom, 0.5));
}

void main() {
  testWidgets('proof of address: pinned above Protected by, outside the scroll',
      (tester) async {
    await _pump(tester, const ProofOfAddressScreen());
    _expectPinned(tester);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'supporting documents: the open card pins its action outside the scroll',
      (tester) async {
    await _pump(tester, const SupportingDocumentsScreen());
    expect(find.text('Employment letter'), findsWidgets);
    _expectPinned(tester);
    await tester.pumpWidget(const SizedBox());
  });

  // 2026-12-12: the signature card was skipped and the next card, "Identity
  // slip", showed no sample action. The cause was that no sample was an
  // identity slip; this pins that the next card's action is pinned once a
  // sample fits it, whichever card's footer goes first.
  testWidgets('skipping a card: the next card pins its own action',
      (tester) async {
    await _pump(
      tester,
      const SupportingDocumentsScreen(),
      config: _configWith([
        {
          'key': 'signature_specimen',
          'label': 'Signature specimen',
          'capture': 'draw_or_upload',
        },
        {'key': 'identity_slip', 'label': 'Identity slip', 'required': true},
      ]),
    );
    // The signature card opens on its pad, which takes no sample.
    expect(find.text('Signature specimen'), findsWidgets);
    await tester.tap(find.text('Skip'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Identity slip'), findsWidgets,
        reason: 'the identity slip card is the open one');
    _expectPinned(tester);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('not offered in Production: nothing pinned, no band',
      (tester) async {
    await _pump(tester, const ProofOfAddressScreen(),
        environment: 'PRODUCTION');
    expect(find.byType(SampleDocumentAction), findsOneWidget,
        reason: 'mounted in the outlet, drawing nothing');
    expect(find.text('Use a sample document'), findsNothing);
    expect(tester.getSize(find.byType(StepFooterOutlet)).height, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('it goes with its step', (tester) async {
    final step = ValueNotifier<Widget>(const ProofOfAddressScreen());
    await _pump(
      tester,
      ValueListenableBuilder<Widget>(
          valueListenable: step, builder: (_, child, __) => child),
    );
    expect(find.text('Use a sample document'), findsOneWidget);
    step.value = const Text('Next step');
    await tester.pump();
    await tester.pump();
    expect(find.byType(SampleDocumentAction), findsNothing);
    expect(tester.getSize(find.byType(StepFooterOutlet)).height, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('outside a sheet a StepFooter draws its child in place',
      (tester) async {
    await tester.pumpWidget(const Directionality(
      textDirection: TextDirection.ltr,
      child: StepFooter(child: Text('in place')),
    ));
    expect(find.text('in place'), findsOneWidget);
  });
}
