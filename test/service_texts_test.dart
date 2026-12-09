import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/i18n/defaults_services.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/presence/presence_background_allow_steps.dart';
import 'package:toden_flutter/src/presence/presence_background_primer.dart';
import 'package:toden_flutter/src/providers/camera_provider.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/services/contact_errors.dart';
import 'package:toden_flutter/src/services/location_failure.dart';
import 'package:toden_flutter/src/services/nfc_reader.dart';
import 'package:toden_flutter/src/services/validators.dart';
import 'package:toden_flutter/src/services/verification_error_mapper.dart';

// The words the services build reach the screen through the flow's TextFn, so
// a flow in another language shows them translated (i18n/defaults_services.dart).

/// A TextFn that answers with the key, so a test sees WHICH text was asked for.
String _keys(String key, {TextVars? vars, String? legacy, String? fallback}) =>
    vars == null || vars.isEmpty ? key : '$key$vars';

void main() {
  test('every service text is in the English the resolver reads', () {
    kServiceTexts.forEach((key, english) {
      expect(kEnglishTexts[key], english, reason: key);
      expect(english, isNot(contains('{count}{')), reason: key);
    });
  });

  test(
      'the error mapper, contact and location errors ask the flow for their words',
      () {
    expect(
      mapToVerificationError(
        const VerificationApiException(statusCode: 500, error: 'server_error'),
        context: ErrorContext.verify,
        t: _keys,
      ).message,
      'general.error.server',
    );
    expect(
        describeSendError(
            const VerificationApiException(
                statusCode: 429, error: 'send_rate_limited'),
            _keys),
        'contact.error.rateLimited');
    expect(
        describeCheckError(
            const VerificationApiException(
                statusCode: 400, error: 'invalid_code'),
            _keys),
        'contact.error.invalidCode');
    expect(locationFailureMessage(LocationFailure.timeout, _keys),
        'address.location.timeout');
  });

  test(
      'the chip read, ID number checks and camera errors ask the flow for their words',
      () {
    expect(NfcReadStage.readingPhoto.labelIn(_keys), 'nfc.stage.readingPhoto');
    expect(nfcSheetWaitingMessage(ChipDocument.card, _keys),
        'nfc.sheet.waiting.card');
    expect(validateIdNumber('1', 'NG', 'bvn').errorIn(_keys),
        'idNumber.error.bvnFormat');
    expect(validateIdNumber('1', 'NG', 'bvn').errorMessage,
        'BVN must be exactly 11 digits');
    const camera = CameraState(errorKey: 'camera.error.noCamera');
    expect(camera.errorIn(_keys), 'camera.error.noCamera');
    expect(
        const CameraState().copyWith(errorKey: 'camera.error.noCamera').error,
        'No camera available on this device.');
  });

  test('the presence sentences pick a whole sentence for one and for many', () {
    expect(withinSentence(1), 'Usually confirmed within 1 day.');
    expect(
        effortSentence(const PresenceEffort(1, PresenceEffortUnit.evenings),
            isBusiness: false),
        'Otherwise, open the app at home on 1 evening.');
    expect(
        finishSentence(const PresenceEffort(1, PresenceEffortUnit.evenings),
            isBusiness: false),
        'Open the app at home on 1 evening to finish, or continue with automatic checks.');
    expect(backgroundSettingsSteps(isIOS: true, t: _keys).tap,
        'presence.background.allow.always');
  });
}
