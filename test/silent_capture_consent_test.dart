import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/silent_capture_consent.dart';
import 'package:toden_flutter/src/services/api_service.dart';

// The silent front-camera frame on the document review is a face capture, so
// it is taken only when biometric consent allows it.

Future<Object?> Function() answer(Object? raw) => () async => raw;
Future<Object?> Function() failing(Object error) => () async => throw error;

const apiError = VerificationApiException.new;

void main() {
  group('with the switch off or consent not required: as before', () {
    test('takes the frame when the server asks nothing (switch off)', () async {
      expect(await consentAllowsSilentCapture(check: answer({'show': false, 'status': null}), agreedInFlow: false), isTrue);
    });
    test('takes the frame when no trigger applied, or once consent was given', () async {
      expect(await consentAllowsSilentCapture(check: answer({'show': false, 'status': 'not_required'}), agreedInFlow: false), isTrue);
      expect(await consentAllowsSilentCapture(check: answer({'show': false, 'status': 'given'}), agreedInFlow: false), isTrue);
    });
    test('takes the frame from an older server that has no consent check', () async {
      final notFound = apiError(statusCode: 404, error: 'Not found');
      expect(isMissingConsentRoute(notFound), isTrue);
      expect(await consentAllowsSilentCapture(check: failing(notFound), agreedInFlow: false), isTrue);
    });
    test('takes the frame without asking when the person already agreed in this flow', () async {
      var asked = false;
      final allowed = await consentAllowsSilentCapture(
        check: () async {
          asked = true;
          return null;
        },
        agreedInFlow: true,
      );
      expect(allowed, isTrue);
      expect(asked, isFalse);
    });
  });

  group('with consent required and not given, or not known: no face capture', () {
    test('skips the frame when the server asks for consent', () async {
      expect(await consentAllowsSilentCapture(check: answer({'show': true, 'status': 'pending'}), agreedInFlow: false), isFalse);
    });
    test('skips the frame when no answer came', () async {
      expect(await consentAllowsSilentCapture(check: failing(apiError(statusCode: 500, error: 'server_error')), agreedInFlow: false), isFalse);
      expect(await consentAllowsSilentCapture(check: failing(const SocketException('offline')), agreedInFlow: false), isFalse);
      expect(await consentAllowsSilentCapture(check: failing(apiError(statusCode: 409, error: 'session_declined')), agreedInFlow: false), isFalse);
      expect(await consentAllowsSilentCapture(check: answer({'unexpected': true}), agreedInFlow: false), isFalse);
    });
    test('skips the frame when the answer is too slow', () async {
      Future<Object?> slow() => Future<Object?>.delayed(const Duration(milliseconds: 50), () => {'show': false});
      expect(await consentAllowsSilentCapture(check: slow, agreedInFlow: false, timeout: const Duration(milliseconds: 5)), isFalse);
    });
  });

  test('the document review asks before it opens the front camera', () {
    final source = File('lib/src/screens/document_capture_screen.dart').readAsStringSync();
    final asked = source.indexOf('consentAllowsSilentCapture(');
    final grabbed = source.indexOf('grabSilentFrontFrame(cancelled: cancelled)');
    expect(asked, greaterThan(0));
    expect(asked, lessThan(grabbed));
    expect(source, contains('if (!allowed || cancelled()) return;'));
  });
}
