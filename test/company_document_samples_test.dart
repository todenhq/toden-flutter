import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/sample_documents.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/screens/business_documents_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/sample_document_action.dart';
import 'package:toden_flutter/src/widgets/step_footer.dart';

// ─── Company documents: "Use a sample document" ──────────────────────────────
//
// The company document step offered no sample (user, 2026-12-12: "business
// document does not have sample data?"). The open group's card now offers the
// server's sample company pages that are one of the group's documents, pinned
// above "Protected by" with StepFooter as the other document steps are. The
// web SDK's company-document-samples.test.tsx and RN's
// companyDocumentSamples.test.ts pin the same.

class _Adapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final Object body;
    if (options.path.endsWith('/sample-documents')) {
      body = {
        'samples': [
          _sample('sample_register_of_members', ['business_document'],
              ['shareholder_register']),
          _sample('sample_certificate_of_incorporation', ['business_document'],
              ['incorporation_certificate', 'business_registration']),
          _sample('sample_utility_bill', ['proof_of_address'], ['utility_bill']),
        ],
      };
    } else if (options.path.endsWith('/upload/sample')) {
      body = {'mediaId': 'med_sample', 'sampleId': 'sample_register_of_members'};
    } else {
      body = const <String, dynamic>{};
    }
    return ResponseBody.fromString(jsonEncode(body), 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> _sample(
        String id, List<String> types, List<String> documents) =>
    {
      'id': id,
      'kind': types.first == 'business_document' ? 'business_document' : 'proof_of_address',
      'label': id,
      'mediaTypes': types,
      'documents': documents,
      'imageUrl': 'http://stub/api/v1/assets/sample-documents/$id.jpg',
      'width': 10,
      'height': 10,
    };

class _StubApi extends VerificationApiService {
  _StubApi(_Adapter adapter)
      : super(
            baseUrl: 'http://stub',
            apiKey: 'pk_test_stub',
            httpClientAdapter: adapter);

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

/// A KYB flow asking for one group of company documents.
VerificationConfig _config(List<String> documents) => VerificationConfig(
      apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      country: 'NG',
      subjectType: 'business',
      business: WorkflowBusinessConfig.fromJson({
        'country': 'NG',
        'documents': {
          'enabled': true,
          'types': [
            for (final key in documents) {'key': key, 'required': true},
          ],
        },
      }),
    );

/// The step in the real sheet, on a phone.
Future<_Adapter> _pump(WidgetTester tester, List<String> documents,
    {String environment = 'SANDBOX'}) async {
  final adapter = _Adapter();
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      verificationConfigProvider.overrideWithValue(_config(documents)),
      verificationApiServiceProvider.overrideWithValue(_StubApi(adapter)),
      preloadedServerConfigProvider.overrideWithValue(
        ServerSdkConfig(
            status: ServerConfigStatus.ready, environment: environment),
      ),
    ],
    child: MaterialApp(
      theme: ThemeData(extensions: const [UiColorScheme.light]),
      home: const Scaffold(
        body: VerificationBottomSheet(
          title: 'Step',
          isFullScreen: true,
          child: BusinessDocumentsScreen(),
        ),
      ),
    ),
  ));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return adapter;
}

void main() {
  test('a group is offered the company pages that are any of its documents',
      () {
    final samples = [
      for (final row in [
        _sample('sample_register_of_members', ['business_document'], ['shareholder_register']),
        _sample('sample_utility_bill', ['proof_of_address'], ['utility_bill']),
      ])
        SampleDocument.fromJson(row)!,
    ];
    List<String> ids(List<String> documents) => [
          for (final s in samplesForInput(samples, 'business_document', documents: documents)) s.id,
        ];
    expect(ids(['ubo_declaration', 'shareholder_register']), ['sample_register_of_members']);
    expect(ids(['financial_statements']), isEmpty);
    // A proof of address sample is never a company document.
    expect(ids(['utility_bill']), isEmpty);
    expect(groupDocumentOf(samples.first, ['ubo_declaration', 'shareholder_register']), 'shareholder_register');
    expect(groupDocumentOf(samples.first, ['memart']), isNull);
  });

  testWidgets('the open group pins the action above Protected by, outside the scroll',
      (tester) async {
    await _pump(tester, ['ubo_declaration', 'shareholder_register']);
    final action = find.byType(SampleDocumentAction);
    expect(find.text('Use a sample document'), findsOneWidget);
    expect(find.ancestor(of: action, matching: find.byType(StepFooterOutlet)),
        findsOneWidget);
    expect(find.ancestor(of: action, matching: find.byType(Scrollable)),
        findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('nothing for a group no sample fits, nor in Production',
      (tester) async {
    await _pump(tester, ['financial_statements']);
    expect(find.text('Use a sample document'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await _pump(tester, ['shareholder_register'], environment: 'PRODUCTION');
    expect(find.text('Use a sample document'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'picking one attaches it as the group\'s upload, sent by its id and filed as its document',
      (tester) async {
    final adapter = await _pump(tester, ['ubo_declaration', 'shareholder_register']);
    await tester.tap(find.text('Use a sample document'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final sent = adapter.requests.where((r) => r.path.endsWith('/upload/sample')).toList();
    expect(sent, hasLength(1));
    final body = sent.single.data is String ? jsonDecode(sent.single.data as String) : sent.single.data;
    expect(body, containsPair('sampleId', 'sample_register_of_members'));
    expect(body, containsPair('type', 'business_document'));
    final container = ProviderScope.containerOf(
        tester.element(find.byType(BusinessDocumentsScreen)));
    final upload = container.read(kYCNotifierProvider).businessDocuments.single;
    expect(upload.mediaId, 'med_sample');
    expect(upload.group, 'ownership');
    expect(upload.type, 'shareholder_register');
    // Holding a file, the card offers no sample.
    expect(find.text('Use a sample document'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
