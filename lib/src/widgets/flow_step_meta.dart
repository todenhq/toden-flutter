import '../config/document_capture_methods.dart';
import '../config/id_types.dart';
import '../config/verification_config.dart';
import '../config/proof_of_address.dart';
import '../config/supporting_documents.dart';
import '../config/scope.dart';
import '../i18n/business_variants.dart';
import '../i18n/translate.dart';
import '../providers/address_step_order.dart';
import '../providers/poa_step.dart';
import '../config/poa_subtypes.dart' show poaKindDays;
import '../providers/verification_state.dart';
import '../providers/step_order.dart';
import '../screens/contact_verification_channel.dart' show channelLabel;
import '../config/address_flow.dart' show kAddressFlowOrder;
import 'document_info_pill.dart' show shortDocumentLabel;
import 'ready_primer_content.dart' show inSentence;

// The sheet header's title and description for each step, split from
// verification_widget.dart (200-line rule). Every line is a text: the
// customisable ones from the workflow's catalogue, the rest (a filled-in
// value, a count) this SDK's fixed texts.

class StepMeta {
  final String title;
  final String? description;
  const StepMeta(this.title, [this.description]);
}

StepMeta _base(VerificationStep step, TextFn t, bool business, VerificationConfig c,
        {bool scopedBusiness = false}) =>
    switch (step) {
      // Consent and submitted have no header title: the screen owns it.
      VerificationStep.consent || VerificationStep.submitted => const StepMeta(''),
      VerificationStep.idType => StepMeta(t('selectDocument.idType.title'),
          t('selectDocument.idType.description')),
      VerificationStep.documentCapture =>
        StepMeta(t('uploadDocument.stepTitle')),
      VerificationStep.idInput => StepMeta(
          t('selectDocument.idInput.titleGeneric'),
          t('selectDocument.idInput.description')),
      VerificationStep.liveness =>
        StepMeta(t('presence.title'), t('presence.camera.description')),
      // A scoped business workflow confirms the company's contact details.
      VerificationStep.contactEmail => StepMeta(
          t(businessKey('contact.email.title', scopedBusiness)),
          t(businessKey('contact.email.intro', scopedBusiness))),
      VerificationStep.contactPhone => StepMeta(
          t(businessKey('contact.phone.title', scopedBusiness)),
          t(scopedBusiness
              ? 'contact.phone.introNoChannel.business'
              : 'contact.phone.introNoChannel')),
      VerificationStep.countrySelect => StepMeta(t('selectDocument.country.title'),
          t('selectDocument.country.description')),
      VerificationStep.nfc => StepMeta(t('nfc.title'), t('nfc.description')),
      VerificationStep.proofOfAddress => StepMeta(t('proofOfAddress.title')),
      VerificationStep.addressBook => StepMeta(
          t('address.book.chosen.title'), t('address.book.pick.description')),
      // A KYB flow's address is the BUSINESS PREMISES.
      VerificationStep.addressSearch => StepMeta(
          t(business ? 'address.search.title.business' : 'address.search.title'),
          t('address.search.description')),
      VerificationStep.addressCollection => StepMeta(
          t(business ? 'address.pin.title.business' : 'address.pin.title'),
          t('address.pin.description')),
      VerificationStep.addressEntrance => StepMeta(
          t('address.entrance.title'),
          t(business
              ? 'address.entrance.description.photo.business'
              : 'address.entrance.description.photo')),
      VerificationStep.addressReview => StepMeta(
          t(business
              ? 'address.review.title.business'
              : 'address.review.title'),
          t('address.review.description')),
      VerificationStep.supportingDocuments => StepMeta(t('supportingDocuments.title')),
      VerificationStep.bankAccount => business
          ? StepMeta(t('bankAccount.title.business'), t('bankAccount.description.business'))
          : StepMeta(t('bankAccount.title'), t('bankAccount.description')),
      // The questionnaire's own title/description are the older fields.
      VerificationStep.questionnaire => StepMeta(
          t(businessKey('questionnaire.title', scopedBusiness), legacy: c.questionnaire?.title),
          t(businessKey('questionnaire.description', scopedBusiness),
              legacy: c.questionnaire?.description)),
      VerificationStep.businessDetails => StepMeta(t('business.details.title'),
          t('business.details.description')),
      VerificationStep.businessKeyPeople =>
        StepMeta(t('keyPeople.title'), t('keyPeople.description')),
      VerificationStep.businessDocuments => StepMeta(t('business.documents.title'),
          t('business.documents.description')),
      VerificationStep.applicantRole => StepMeta(t('business.applicant.title'),
          t('business.applicant.description')),
    };

/// The header for [step] in the flow's current [state].
StepMeta flowStepMeta(
  VerificationStep step, {
  required VerificationConfig config,
  required VerificationState state,
  required TextFn t,
  required bool selfieComplete,
  bool selfieHandingOver = false,
}) {
  final isBusiness = config.subjectType == 'business';
  // A scoped business workflow words its screens for the company.
  final scopedBusiness = isScopedBusiness(config.subjectType, config.scope);
  var meta = _base(step, t, isBusiness, config, scopedBusiness: scopedBusiness);

  // The combined layout picks the country above the IDs: the header says so.
  if (step == VerificationStep.idType && countryOnIdTypeStep(config, state)) {
    meta = StepMeta(t('selectDocument.combined.title'),
        t('selectDocument.combined.description'));
  }
  // The entrance step framing street imagery describes THAT, not a camera.
  if (step == VerificationStep.addressEntrance && state.addressEntranceFraming) {
    meta = StepMeta(meta.title, t('address.entrance.description.framing'));
  }
  // The chip step names the document it reads: "Scan Passport Chip" (2026-12-08).
  if (step == VerificationStep.nfc) meta = _nfcMeta(state, t);
  // The ID input step names the ID it wants.
  if (step == VerificationStep.idInput && state.selectedIdType != null) {
    meta = StepMeta(
      t('selectDocument.idInput.title',
          vars: {'idLabel': state.selectedIdType!.labelIn(t)}),
      meta.description,
    );
  }
  // The line follows the COUNTS, resolved the way the screen resolves its
  // slots, or the header could name a number the body does not show.
  if (step == VerificationStep.supportingDocuments) {
    meta = StepMeta(
      meta.title,
      supportingDocumentsIntro(
        resolveSupportingDocuments(
            config.supportingDocuments, verifiedIdComposites(config, state)),
        t,
      ),
    );
  }
  // The presence primer carries its own heading: blanked like consent's.
  if (kAddressFlowOrder.contains(step) &&
      addressIntroGateShowing(config, state, step)) {
    meta = const StepMeta('');
  }
  // Proof of address states its own recency window, and asks for the name
  // only where the workflow's name rule wants it for the picked kind.
  if (step == VerificationStep.proofOfAddress) {
    final poa = config.proofOfAddress;
    // The window of the kind the step shows, for the country it shows
    // (providers/poa_step.dart), so the line never describes another.
    final kind = poaStepKind(config, state);
    final days = poaKindDays(poa, kind);
    final nameNeeded = poa == null ||
        poa.namePolicyFor(poaStepCountry(config, state), kind) != PoaNameRule.off;
    meta = StepMeta(
      meta.title,
      t(
        businessKey(
          nameNeeded ? 'proofOfAddress.description' : 'proofOfAddress.description.noName',
          scopedBusiness,
        ),
        // A kind with no window ("Any date") keeps the workflow's own.
        vars: {'days': days > 0 ? days : (poa?.maxAgeDays ?? 90)},
      ),
    );
  }
  if (step == VerificationStep.contactEmail || step == VerificationStep.contactPhone) {
    meta = _contactMeta(step, meta, config, state, scopedBusiness, t);
  }
  if (step == VerificationStep.documentCapture) {
    meta = _documentMeta(config, state, t);
  }
  if (step == VerificationStep.liveness && selfieComplete) {
    meta = StepMeta(t('presence.review.title'), t('presence.review.description'));
  }
  // The hand-over's loading screen carries its own title, as the submitted
  // step's does, so the two match and nothing jumps (2026-12-08).
  if (step == VerificationStep.liveness && selfieHandingOver) meta = const StepMeta('');
  return meta;
}

/// The contact steps turn their promise ("we'll send a code") into an
/// instruction once a code is out, naming the channel the user picked. Only
/// state raised by THIS step counts: both contact steps are the same screen.
StepMeta _contactMeta(VerificationStep step, StepMeta meta, VerificationConfig config,
    VerificationState state, bool scopedBusiness, TextFn t) {
  final isPhone = step == VerificationStep.contactPhone;
  final live = state.contactChannel == (isPhone ? 'phone' : 'email');
  // The channel the code goes by, named only once one is picked.
  final channel = isPhone && live && state.contactVia.isNotEmpty
      ? channelLabel(state.contactVia, t)
      : null;
  if (live && state.contactDestination.isNotEmpty) {
    final length = (isPhone
            ? config.phoneVerification?.codeLength
            : config.emailVerification?.codeLength) ??
        6;
    final alphanumeric = (isPhone
            ? config.phoneVerification?.alphanumericCode
            : config.emailVerification?.alphanumericCode) ??
        false;
    final key = !isPhone
        ? 'contact.email.codeSent'
        : channel == null
            ? 'contact.phone.codeSentNoChannel'
            : 'contact.phone.codeSent';
    return StepMeta(
      meta.title,
      t(alphanumeric ? '${key}Alphanumeric' : key, vars: {
        'codeLength': length,
        'destination': state.contactDestination,
        'channel': channel,
      }),
    );
  }
  if (isPhone) {
    return StepMeta(
      meta.title,
      channel == null
          ? t(scopedBusiness
              ? 'contact.phone.introNoChannel.business'
              : 'contact.phone.introNoChannel')
          : t(scopedBusiness ? 'contact.phone.intro.business' : 'contact.phone.intro',
              vars: {'channel': channel}),
    );
  }
  return meta;
}

/// The chip step's title and line, naming the chosen document.
StepMeta _nfcMeta(VerificationState state, TextFn t) {
  final name = shortDocumentLabel(state.selectedIdType, t('uploadDocument.documentFallback'), t);
  return StepMeta(
    t('nfc.title', vars: {'document': name}),
    t('nfc.description', vars: {'document': inSentence(name)}),
  );
}

/// Each phase of the document step is its own catalogue text, chosen the way
/// the web SDK chooses (front of a two-sided ID, a single side, the preview,
/// the back, the review), so a workflow can reword each whole.
StepMeta _documentMeta(VerificationConfig config, VerificationState state, TextFn t) {
  // What the step calls it: "Passport", not "International Passport".
  final doc = {
    'document': shortDocumentLabel(
        state.selectedIdType, t('uploadDocument.documentFallback'), t),
  };
  final twoSided = state.selectedIdType?.scanSides == ScanSides.frontAndBack;
  final up = documentCaptureMethodsFor(config).uploadOnly;
  // The loading screen carries its own title.
  if (state.docReviewPhase == 'checking') return const StepMeta('');
  final (title, description) = switch (state.docReviewPhase) {
    'front_preview' => up
        ? ('frontAdded', 'frontAdded')
        : ('frontCaptured', 'frontCaptured'),
    'camera_back' => up ? ('uploadBack', 'uploadBack') : ('scanBack', 'scanBack'),
    'review' => (
        'review',
        twoSided ? (up ? 'reviewBothAdded' : 'reviewBoth') : 'review'
      ),
    _ => twoSided
        ? (up ? ('uploadFront', 'uploadFront') : ('scanFront', 'scanFront'))
        : (up ? ('upload', 'upload') : ('capture', 'capture')),
  };
  return StepMeta(t('uploadDocument.title.$title', vars: doc),
      t('uploadDocument.description.$description', vars: doc));
}
