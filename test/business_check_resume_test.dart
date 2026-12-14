import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/business_check_resume.dart';
import 'package:toden_flutter/src/config/business_register_gap.dart';
import 'package:toden_flutter/src/providers/session_progress.dart';
import 'package:toden_flutter/src/providers/session_restore.dart';
import 'package:toden_flutter/src/providers/verification_state.dart';

// A session resumed past the business details step must rebuild how the check
// settled (a register gap, or a company typed in by choice), the region answer
// and the typed company details, or the details screen asks the wrong fields
// and Core refuses the submission with 422 missing_company_info. Mirrors the
// web and RN tests.

/// Save, send through the server as JSON, and restore on a fresh flow.
({Map<String, dynamic> progress, VerificationState state}) resumed(VerificationState saved) {
  final progress = jsonDecode(jsonEncode(progressFromState(saved))) as Map<String, dynamic>;
  return (progress: progress, state: restoredState(const VerificationState(), progress, businessFlow: true));
}

const gap = VerificationState(
  currentStep: VerificationStep.businessDocuments,
  registrationNumber: 'RC123',
  businessDateOfIncorporation: '2020-01-31',
  businessTaxId: 'TX-1',
  businessCheck: BusinessCheckState(
    status: 'register_gap',
    checkedNumber: 'RC123',
    registerGapRequiredFields: ['registrationName', 'dateOfIncorporation', 'taxId'],
  ),
);

VerificationState typedIn({String subdivisionCode = '', bool notListed = false}) => VerificationState(
      currentStep: VerificationStep.businessDocuments,
      registrationNumber: 'BN-77',
      businessCompanyType: 'Sole proprietorship',
      businessSubdivisionCode: subdivisionCode,
      businessRegionNotListed: notListed,
      businessSandboxOutcome: 'not_found',
      businessCheck: const BusinessCheckState(status: manualEntryStatus),
    );

void main() {
  group('the business check across a resumed session', () {
    test('saves a register gap with its fields and the checked number, never the record', () {
      final data = resumed(gap).progress['data'] as Map;
      expect(data['businessCheck'], {
        'status': 'register_gap',
        'registerGapRequiredFields': ['registrationName', 'dateOfIncorporation', 'taxId'],
        'checkedNumber': 'RC123',
      });
      final business = data['business'] as Map;
      expect(business['dateOfIncorporation'], '2020-01-31');
      expect(business['taxId'], 'TX-1');
    });

    test('saves nothing for a found company: its record and key people stay on the server', () {
      expect(businessCheckProgressJson(const BusinessCheckState(status: 'found', checkedNumber: 'RC1')), isNull);
      expect(businessCheckProgressJson(const BusinessCheckState()), isNull);
      expect((progressFromState(const VerificationState())['data'] as Map).containsKey('businessCheck'), isFalse);
    });

    test('rebuilds a register gap, its required fields and the typed details', () {
      final s = resumed(gap).state;
      expect(s.businessCheck.status, 'register_gap');
      expect(s.businessCheck.registerGapRequiredFields, ['registrationName', 'dateOfIncorporation', 'taxId']);
      expect(s.businessCheck.checkedNumber, 'RC123');
      expect(s.businessCheck.company, isNull);
      expect(s.businessDateOfIncorporation, '2020-01-31');
      expect(s.businessTaxId, 'TX-1');
    });

    test('rebuilds a company typed in by choice with its region not listed and its company type', () {
      final s = resumed(typedIn(notListed: true)).state;
      expect(s.businessCheck.status, manualEntryStatus);
      expect(s.businessRegionNotListed, isTrue);
      expect(s.businessSubdivisionCode ?? '', '');
      expect(s.businessCompanyType, 'Sole proprietorship');
      expect(s.businessSandboxOutcome, 'not_found');
    });

    test('rebuilds the chosen region on the typed-in path', () {
      final s = resumed(typedIn(subdivisionCode: 'US-DE')).state;
      expect(s.businessCheck.status, manualEntryStatus);
      expect(s.businessSubdivisionCode, 'US-DE');
      expect(s.businessRegionNotListed, isFalse);
    });

    test('restores an older snapshot without them as before', () {
      final s = restoredState(const VerificationState(), {
        'step': 'business-documents',
        'data': {
          'business': {'registrationNumber': 'RC9', 'address': '1 Road'},
        },
      });
      expect(s.businessCheck.status, 'idle');
      expect(s.businessCheck.registerGapRequiredFields, isNull);
      expect(s.registrationNumber, 'RC9');
      expect(s.businessAddress, '1 Road');
      expect(s.businessRegionNotListed, isFalse);
      expect(s.businessSubdivisionCode, isNull);
    });

    test('reads an unreadable saved check as nothing, and a gap with no usable fields as the fallback', () {
      expect(restoredBusinessCheck('register_gap'), isNull);
      expect(restoredBusinessCheck({'status': 'found'}), isNull);
      final fallback = restoredBusinessCheck({
        'status': 'register_gap',
        'registerGapRequiredFields': ['nope'],
      })!;
      expect(fallback.registerGapRequiredFields, registerGapFallbackFields);
      expect(fallback.checkedNumber, isNull);
    });
  });
}
