import 'package:flutter_test/flutter_test.dart';
import 'helpers/language_packs.dart';
import 'package:toden_flutter/src/config/address_flow.dart';
import 'package:toden_flutter/src/config/business.dart';
import 'package:toden_flutter/src/config/business_search.dart';
import 'package:toden_flutter/src/config/capture_hints.dart';
import 'package:toden_flutter/src/config/document_capture_check.dart';
import 'package:toden_flutter/src/config/document_people.dart';
import 'package:toden_flutter/src/config/id_types.dart';
import 'package:toden_flutter/src/config/nfc_intro.dart';
import 'package:toden_flutter/src/config/ownership_pending.dart';
import 'package:toden_flutter/src/config/photo_mode.dart';
import 'package:toden_flutter/src/config/regions.dart';
import 'package:toden_flutter/src/config/registration_hint.dart';
import 'package:toden_flutter/src/config/repeat_refusal.dart';
import 'package:toden_flutter/src/config/scope.dart';
import 'package:toden_flutter/src/config/selfie_capture_check.dart';
import 'package:toden_flutter/src/config/selfie_upload_wait.dart';
import 'package:toden_flutter/src/config/session_cancelled.dart';
import 'package:toden_flutter/src/config/upload_limits.dart';
import 'package:toden_flutter/src/i18n/defaults_config.dart';
import 'package:toden_flutter/src/i18n/english_texts.dart';
import 'package:toden_flutter/src/i18n/translate.dart';
import 'package:toden_flutter/src/services/document_framing_gate.dart';

// The config texts (i18n/defaults_config.dart) hold their English as literals,
// because the extraction tool reads them with plain `dart`. Where config also
// keeps that English as a public constant, the two must stay equal.

void main() {
  test('every config text is in the English the resolver reads', () {
    kConfigTexts.forEach((key, english) {
      expect(kEnglishTexts[key], english, reason: key);
    });
  });

  test("config's English constants match their texts", () {
    final pairs = <String, String>{
      'uploadDocument.check.changeCountry': kCaptureCheckChangeCountry,
      'uploadDocument.check.chooseCountry': kCaptureCheckChooseCountry,
      'uploadDocument.check.youChose': kCaptureCheckYouChose,
      'uploadDocument.check.seeOptions': kCaptureCheckSeeOptions,
      'business.search.refused': kSearchRefusedFallback,
      'keyPeople.hints.readingDocuments': kDocumentPeopleReadingNote,
      'keyPeople.card.documentRemoved': kDocumentRemovedCardNote,
      'keyPeople.reading.title': kReadingTitle,
      'keyPeople.reading.description': kReadingDescription,
      'keyPeople.reading.slow': kReadingSlow,
      'keyPeople.hints.ownershipPending': kOwnershipPendingStepNote,
      'keyPeople.await.ownershipPending': kOwnershipPendingSubmittedNote,
      kUploadHintKey: kUploadHint,
      PhotoCopyKeys.uploadHint: PhotoCopy.uploadHint,
      PhotoCopyKeys.fitDocument: PhotoCopy.fitDocument,
      PhotoCopyKeys.entranceTitle: PhotoCopy.entranceTitle,
      PhotoCopyKeys.fitEntrance: PhotoCopy.fitEntrance,
      PhotoCopyKeys.permissionDenied: PhotoCopy.permissionDenied,
      PhotoCopyKeys.permissionDeniedNoUpload:
          PhotoCopy.permissionDeniedNoUpload,
      'presence.check.retake': kSelfieCheckRetake,
      'presence.check.checking': kSelfieCheckChecking,
      'presence.upload.failed': kSelfieUploadTimedOut,
      'general.sessionCancelled.title': kSessionCancelledTitle,
      'general.sessionCancelled.description': kSessionCancelledMessage,
      'general.configError.unsupportedScope': kUnsupportedScopeMessage,
      'address.line.pending': kAddressLinePending,
      'address.line.unavailable': kAddressLineUnavailable,
      for (var i = 0; i < kReadingStageKeys.length; i++)
        kReadingStageKeys[i]: kReadingStages[i],
      for (var i = 0; i < kPendingTrackKeys.length; i++) ...{
        kPendingTrackKeys[i].stage: kPendingTrack[i].stage,
        kPendingTrackKeys[i].title: kPendingTrack[i].title,
        kPendingTrackKeys[i].caption: kPendingTrack[i].caption,
      },
      for (final p in kBusinessProducts.values)
        'business.product.${textKeyPart(p.key)}': p.label,
      for (final e in kBusinessDocumentLabels.entries)
        businessDocumentTextKey(e.key)!: e.value,
      for (final region in kRegionOrder) kRegionTextKeys[region]!: region,
    };
    pairs.forEach((key, english) {
      expect(kEnglishTexts[key], english, reason: key);
    });
  });

  test('every curated document name is a text', () {
    for (final types in kCuratedIdTypes.values) {
      for (final type in types) {
        if (type.labelKey != null) {
          expect(kEnglishTexts[type.labelKey], type.label, reason: type.key);
        }
        if (type.inputLabelKey != null) {
          expect(kEnglishTexts[type.inputLabelKey], type.inputLabel,
              reason: type.key);
        }
      }
    }
  });

  group('in another language', () {
    // Stands in for a language pack: every text reads as its key, so a test
    // sees which text a helper asked for.
    String keys(String key,
            {TextVars? vars, String? legacy, String? fallback}) =>
        '<$key>';

    test('helpers ask for their texts', () {
      expect(documentHintText(DocumentHint.centre, label: 'x', t: keys),
          '<uploadDocument.hint.centreDocument>');
      expect(captureRetakeLabel('back', uploadOnly: true, t: keys),
          '<uploadDocument.replaceBack>');
      expect(
          nfcIntroCopy(
                  passport: true,
                  platform: NfcIntroPlatform.ios,
                  needsCode: false,
                  t: keys)
              .title,
          '<nfc.intro.title.passport>');
      expect(KeyPersonRole.beneficialOwner.labelIn(keys),
          '<keyPeople.role.beneficialOwner>');
      expect(curatedIdType('NG', 'passport')!.labelIn(keys),
          '<document.name.internationalPassport>');
      expect(regionLabel('Asia & Pacific', keys),
          '<selectDocument.region.asiaPacific>');
    });

    test('a name the server sent is shown as it came', () {
      final synthesized = resolveIdTypeDefinition('FR', 'titre-de-sejour',
          label: 'Titre de séjour');
      expect(synthesized.labelIn(keys), 'Titre de séjour');
    });

    test("a driver's licence reads through one key in either spelling", () {
      // Core sent "Driver's License" before 2026-12-09 and "Driver's Licence"
      // after it; the key's own name has no apostrophe.
      for (final label in const [
        "Driver's Licence",
        "Driver's License",
        'Drivers Licence',
        'Drivers License',
      ]) {
        final def =
            resolveIdTypeDefinition('FR', 'drivers-license', label: label);
        expect(def.labelIn(keys), '<document.name.driversLicense>',
            reason: label);
      }
      expect(resolveIdTypeDefinition('FR', 'drivers-license').labelIn(keys),
          '<document.name.driversLicense>');
      expect(curatedIdType('NG', 'drivers-license')!.labelIn(defaultText),
          "Driver's Licence");
    });

    test('country names follow the language, without the English article', () {
      holdTestPack('fr', regions: const {'DE': 'Allemagne', 'US': 'États-Unis'});
      expect(countryLabel('DE', language: 'fr'), 'Allemagne');
      final hint = registrationNumberHint('US', businessProduct('business'),
          language: 'fr');
      expect(hint.tip, contains('in ${countryLabel('US', language: 'fr')}.'));
      expect(registrationNumberHint('US', businessProduct('business')).tip,
          contains('in the United States'));
    });
  });
}
