// KYB without a workflow (Core a10ee0c57): the session must be started as a
// business one, or the server files it as a person's and refuses the business
// submission (422 workflow_subject_mismatch). An individual mount's request
// stays exactly as it was.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/business_session.dart';
import 'package:toden_flutter/src/services/api_service.dart';

const _key = 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
// Core's own fixture (verification-switches.integration.test.ts).
const _business = WorkflowBusinessConfig(country: 'NG', products: ['business']);

class _Adapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode({'sessionId': 'ses_1'}), 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('businessSessionConfig', () {
    test('names the business subject and its registry config', () {
      final config = businessSessionConfig(
        const VerificationConfig(apiKey: _key, subjectType: 'business', business: _business),
      );
      expect(config, {
        'subjectType': 'business',
        'business': {
          'country': 'NG',
          'products': ['business'],
          'requireRegistrationName': false,
          'nameSearch': true,
          'collectCompanyInfo': true,
        },
      });
    });

    test('is null for an individual mount', () {
      expect(businessSessionConfig(const VerificationConfig(apiKey: _key, country: 'NG')), isNull);
    });

    test('is null for a workflow mount, business or not', () {
      expect(
        businessSessionConfig(
          const VerificationConfig(apiKey: _key, workflowId: 'wf_1', subjectType: 'business', business: _business),
        ),
        isNull,
      );
    });

    test('is null for a scoped business flow', () {
      expect(
        businessSessionConfig(
          const VerificationConfig(apiKey: _key, subjectType: 'business', scope: 'address', business: _business),
        ),
        isNull,
      );
    });
  });

  test('the business config survives a round trip through its JSON', () {
    const full = WorkflowBusinessConfig(
      country: 'KE',
      countries: ['KE', 'NG'],
      requireRegistrationName: true,
      nameSearch: false,
      companyInfo: {CompanyInfoField.taxId: CompanyInfoMode.required, CompanyInfoField.website: CompanyInfoMode.off},
      keyPeople: WorkflowKeyPeopleConfig(
        enabled: true,
        collect: true,
        minEntries: 1,
        ownershipThreshold: 10,
        roles: [KeyPersonRole.director],
        corporateKyb: true,
        level: KeyPeopleLevel.fullKyc,
        perRole: {KeyPersonRole.director: KeyPeopleLevel.data},
        inviteChannel: 'email',
        requireEmail: true,
      ),
      documents: WorkflowBusinessDocumentsConfig(
        enabled: true,
        types: [WorkflowBusinessDocumentType(key: 'memart', required: true, maxAgeMonths: 12)],
      ),
      applicant: WorkflowBusinessApplicantConfig(verification: true),
    );
    final json = jsonDecode(jsonEncode(full.toJson())) as Map<String, dynamic>;
    expect(WorkflowBusinessConfig.fromJson(json).toJson(), full.toJson());
    expect(json['keyPeople']['perRole'], {'director': 'data'});
    expect(json['keyPeople']['level'], 'full_kyc');
    expect(json['companyInfo'], {'taxId': 'required', 'website': 'off'});
  });

  group('the /session/start body', () {
    test('a business session carries the config', () async {
      final adapter = _Adapter();
      final api = VerificationApiService(baseUrl: 'https://api.example', apiKey: _key, httpClientAdapter: adapter);
      await api.startBusinessSession(externalUserId: 'cus_1', config: {'subjectType': 'business'});
      expect(adapter.requests.single.path, '/api/v1/session/start');
      expect(adapter.requests.single.data, {'externalUserId': 'cus_1', 'config': {'subjectType': 'business'}});
    });

    test('an individual session carries none', () async {
      final adapter = _Adapter();
      final api = VerificationApiService(baseUrl: 'https://api.example', apiKey: _key, httpClientAdapter: adapter);
      await api.startSession(externalUserId: 'cus_1');
      expect(adapter.requests.single.data, {'externalUserId': 'cus_1'});
    });
  });
}
