import '../config/bank_account.dart';
import '../config/address_book.dart';
import '../config/address_collection.dart';
import '../config/business.dart';
import '../config/business_application.dart';
import '../config/id_types.dart';
import '../config/verification_config.dart';
import '../config/selfie_upload_wait.dart';
import '../config/resumed_application.dart';
import '../config/supporting_documents.dart';
import '../services/api_service.dart';
import '../services/nfc_reader.dart';
import '../services/mrz_parser.dart';
import '../config/multi_id.dart';
import '../config/document_capture_preview.dart';
import '../config/document_country_switch.dart' show DocumentCountryHint;
import '../config/repeat_refusal.dart' show RepeatRefusal;
import '../config/session_declined.dart' show SessionDeclined;
import '../liveness/selfie_review.dart' show SelfieScene;

// ─── KYC flow step ────────────────────────────────────────────────────────────
//
// The step set the flow can render. The actual ORDER (and which optional steps
// are present) is computed per config + state by `buildStepOrder` in
// step_order.dart — the single source of truth for navigation and the progress
// bar. A base individual flow is:
//   • Document IDs:    consent → idType → documentCapture → liveness → submitted
//   • Number-only IDs: consent → idType → idInput         → liveness → submitted
// with optional steps inserted when configured: contact verification (email /
// phone OTP) after consent, country-select before id-type, and proof-of-address
// / questionnaire after liveness.

enum VerificationStep {
  consent,
  contactEmail,
  contactPhone,
  countrySelect,
  idType,
  documentCapture,
  idInput,
  nfc,
  liveness,
  proofOfAddress,
  supportingDocuments,
  // The address flow: find it → confirm it → show it → commit it.
  // `addressCollection` is the PIN step and keeps its original wire name even
  // though it is now the second screen, so progress saved by older builds
  // restores cleanly. See config/address_flow.dart. `addressBook` leads the
  // flow when the organisation has address book reuse on: pick an address
  // saved with Toden instead of capturing one (config/address_book.dart).
  addressBook,
  addressSearch,
  addressCollection,
  addressEntrance,
  addressReview,
  // The bank account the person names, checked against their verified name
  // (config/bank_account.dart). After the identity and address steps, before
  // the questionnaire; on a business flow after the company's documents.
  bankAccount,
  questionnaire,
  // Business (KYB) application section. businessDetails is always present in a
  // business flow; the rest are added only when the workflow configures them.
  businessDetails,
  businessKeyPeople,
  businessDocuments,
  // The applicant declares their role, then runs the ORDINARY individual
  // capture leg (idType → capture → liveness) for their own identity.
  applicantRole,
  submitted,
}

// ─── Media IDs (returned by /api/v1/upload during capture) ──────────────────

class VerificationMediaIds {
  final String? documentFront;
  final String? documentBack;
  final String? selfie;
  final String? documentFrontVideo;
  final String? documentBackVideo;
  final String? livenessVideo;
  final String? livenessDepth;
  final String? proofOfAddress;
  final String? addressPhoto;

  const VerificationMediaIds({
    this.documentFront,
    this.documentBack,
    this.selfie,
    this.documentFrontVideo,
    this.documentBackVideo,
    this.livenessVideo,
    this.livenessDepth,
    this.proofOfAddress,
    this.addressPhoto,
  });

  VerificationMediaIds copyWith({
    String? documentFront,
    String? documentBack,
    String? selfie,
    String? documentFrontVideo,
    String? documentBackVideo,
    String? livenessVideo,
    String? livenessDepth,
    String? proofOfAddress,
    String? addressPhoto,
    // Removing an upload has to NULL the id, which `?? this` can't express —
    // same explicit-flag pattern as VerificationState.clearSelectedIdType.
    bool clearProofOfAddress = false,
    bool clearAddressPhoto = false,
    // Retaking the selfie drops all its uploads (see VerificationNotifier.clearSelfie).
    bool clearSelfie = false,
  }) =>
      VerificationMediaIds(
        documentFront: documentFront ?? this.documentFront,
        documentBack: documentBack ?? this.documentBack,
        selfie: clearSelfie ? null : (selfie ?? this.selfie),
        documentFrontVideo: documentFrontVideo ?? this.documentFrontVideo,
        documentBackVideo: documentBackVideo ?? this.documentBackVideo,
        livenessVideo: clearSelfie ? null : (livenessVideo ?? this.livenessVideo),
        livenessDepth: clearSelfie ? null : (livenessDepth ?? this.livenessDepth),
        proofOfAddress:
            clearProofOfAddress ? null : (proofOfAddress ?? this.proofOfAddress),
        addressPhoto:
            clearAddressPhoto ? null : (addressPhoto ?? this.addressPhoto),
      );

  /// These ids with the ID document's set to exactly what is passed: an id
  /// left out is CLEARED, which [copyWith] cannot do (null there means keep).
  /// The selfie, its liveness uploads, the Proof of Address and the entrance
  /// photo belong to the run, not to an ID, and are kept.
  ///
  /// The one way a document is swapped in or out of the working capture (a
  /// multi-ID commit or uncommit, another ID picked, a new capture), so no
  /// path can keep another ID's photo or drop a run-level upload. Building on
  /// copyWith left an ID with no back side holding the previous ID's back.
  VerificationMediaIds withDocument({
    String? front,
    String? back,
    String? frontVideo,
    String? backVideo,
  }) =>
      VerificationMediaIds(
        documentFront: front,
        documentBack: back,
        documentFrontVideo: frontVideo,
        documentBackVideo: backVideo,
        selfie: selfie,
        livenessVideo: livenessVideo,
        livenessDepth: livenessDepth,
        proofOfAddress: proofOfAddress,
        addressPhoto: addressPhoto,
      );

  bool get hasAny =>
      documentFront != null ||
      documentBack != null ||
      selfie != null ||
      documentFrontVideo != null ||
      documentBackVideo != null ||
      livenessVideo != null ||
      livenessDepth != null ||
      proofOfAddress != null ||
      addressPhoto != null;
}

// ─── Server-driven SDK config (fetched from /api/v1/config) ─────────────────

enum ServerConfigStatus { loading, ready, error }

class ServerSdkConfig {
  final ServerConfigStatus status;
  final List<SdkConfigIdType> idTypes;
  final String? environment;
  final String? error;

  /// HTTP status of the failed config request, if [status] is `error`.
  final int? statusCode;

  /// True when the failure is a hard, non-recoverable auth error (invalid API
  /// key / forbidden) — the flow can't proceed, so the modal shows a blocking
  /// error screen instead of silently falling back to the prop ID-type list.
  final bool fatal;

  /// Org branding (logo, name, color) returned by /api/v1/config. Consumed
  /// when the consumer sets `appearance.logo = 'default'`.
  final SdkConfigBranding? branding;

  /// The visitor's country from their IP — a DEFAULT, never evidence.
  final String? geoCountry;

  /// Whether the platform's forward address search is available. The address
  /// flow offers its search step only when it is; without it the applicant
  /// still places the pin by hand, which every failure path degrades to.
  final bool addressSearch;

  /// Which search backend answers: `autocomplete` or `basic`. Absent when
  /// [addressSearch] is false.
  final String? addressSearchMode;

  /// The framed Google-map picker page for a WebView (webview_flutter): our
  /// hosted /embed/map plus a signed APP grant. Null ⇒ the built-in OSM
  /// picker, which is also the fallback when the page never reports ready.
  final String? mapsFrameUrl;

  /// The Google Cloud project Play Integrity tokens are requested for
  /// (`deviceAttestation.playIntegrityCloudProjectNumber`). Null skips it.
  final String? playIntegrityCloudProjectNumber;

  /// The Toden address book on this organisation (the save box and the reuse
  /// step). Null when the server sent none: both off.
  final AddressBookSwitches? addressBook;

  /// Whether the platform runs the camera colour check on this organisation:
  /// false only when the server served `cameraColourCheck: false`. Carried
  /// from the workflow resolution into the flow's
  /// liveness/camera_colour_switch.dart, which the camera screens read.
  final bool cameraColourCheck;

  /// Whether Core offers the tester's "Test result" card on this mount
  /// (`testResultPicker: true` on /config or the workflow resolution;
  /// config/test_result.dart).
  final bool testResultPicker;

  const ServerSdkConfig({
    required this.status,
    this.idTypes = const [],
    this.environment,
    this.error,
    this.statusCode,
    this.fatal = false,
    this.branding,
    this.geoCountry,
    this.addressSearch = false,
    this.addressSearchMode,
    this.mapsFrameUrl,
    this.playIntegrityCloudProjectNumber,
    this.addressBook,
    this.cameraColourCheck = true,
    this.testResultPicker = false,
  });

  static const ServerSdkConfig loading =
      ServerSdkConfig(status: ServerConfigStatus.loading);

  /// Returns the per-ID feature flags for the given (country, idType), or
  /// null if the ID isn't in the access list (or config hasn't loaded yet).
  SdkIdTypeFeatures? featuresFor(String country, String idType) {
    return rowFor(country, idType)?.features;
  }

  /// Returns the raw server config row for the given (country, idType), or null
  /// if not granted (or config hasn't loaded). Callers pass its metadata into
  /// [resolveIdTypeDefinition] to synthesize definitions for Global-Document IDs.
  SdkConfigIdType? rowFor(String country, String idType) {
    for (final row in idTypes) {
      if (row.country == country && row.idType == idType) return row;
    }
    return null;
  }
}

// ─── Submission result (returned by /api/v1/verify — async) ─────────────────

class VerificationSubmissionResult {
  final String verificationId;
  /// Always 'pending' immediately after submission. Final result arrives via
  /// webhook to the org's backend.
  final String status;

  const VerificationSubmissionResult({
    required this.verificationId,
    required this.status,
  });
}

// ─── KYC state ────────────────────────────────────────────────────────────────

class VerificationState {
  final VerificationStep currentStep;

  /// The attempt SESSION this run is recorded under (`/session/start`). Null
  /// when minting failed — verifying is never conditional on it. Rides the
  /// /verify body so the verification adopts the session's id, and anchors the
  /// paid registry check at selection.
  final String? sessionId;

  /// The session's own hosted web page (see SessionStartResponse.url).
  final String? sessionUrl;

  /// Set once the server refuses this session as CANCELLED (409
  /// `session_cancelled`, or `status: 'cancelled'` on the result wait): the
  /// words the cancelled screen shows. Non-null replaces the whole flow with
  /// that screen; nothing in the flow clears it (config/session_cancelled.dart).
  final String? sessionCancelledMessage;

  /// Set once the server declines this session (409 `session_declined`, for
  /// a used-up contact code on a step that declines on its last attempt): the
  /// words the declined screen shows. Non-null replaces the whole flow with
  /// that screen; nothing in the flow clears it (config/session_declined.dart).
  final SessionDeclined? sessionDeclined;

  /// Set once the server refuses a repeat for someone already verified on
  /// this workflow, or whose verification is still being checked (409
  /// `already_verified` / `verification_pending`, from the session start or
  /// the submission). Non-null replaces the whole flow with that screen;
  /// nothing in the flow clears it (config/repeat_refusal.dart).
  final RepeatRefusal? repeatRefusal;

  /// A KYB application whose business half already committed, resumed before
  /// the applicant's own verification went through. The business submission
  /// replays its request id rather than sending a second application the
  /// server refuses (config/resumed_application.dart).
  final ResumedApplication? resumedApplication;

  /// What the register said about the company the applicant identified — the
  /// paid check run at SELECTION, so the officer list is already here by the
  /// time the key-people step asks for it. [checkedNumber] stops a re-check of
  /// the same company.
  final BusinessCheckState businessCheck;

  /// The country picked in the country-select step (multi-region flows). Null
  /// for single-country flows — the effective country then falls back to
  /// `config.country`. See `effectiveCountry` in step_order.dart.
  final String? selectedCountry;

  /// The declared country was GUESSED (the address scope's IP default, or a
  /// geocode adopted from the applicant's fix) rather than picked, so later
  /// evidence may correct it; an explicit pick clears it. Mirrors the web
  /// SDK's `countryAutoPicked`. See config/country_adoption.dart.
  final bool countryAutoPicked;

  /// The resolved definition for the picked ID type (curated or synthesized from
  /// the server config). Null until the user selects one.
  final IdTypeConfig? selectedIdType;
  final String? idNumber;

  /// Multi-ID: which check the applicant is on (0-based), and the ones already
  /// committed. A committed check keeps its local capture PATHS as well as its
  /// mediaIds, so stepping back into it restores what was captured.
  final int multiIdSlotIndex;
  final List<MultiIdSlot> multiIdSlots;

  /// Multi-ID: the IDs committed AFTER the one reopened by Go back from a
  /// refused photo ([VerificationNotifier.goBackAfterRefusal]), in order. They
  /// stay committed while the reopened ID is retaken, and its commit puts them
  /// back behind it, so the run returns to the step after the IDs with every
  /// ID in place. Dropped if the reopened ID is changed or the applicant steps
  /// back past it: a different pick can change what the later IDs may be. In
  /// memory only.
  final List<MultiIdSlot> multiIdHeldSlots;

  /// Multi-ID: the review of the ID being captured, handed over by the capture
  /// screen as it leaves, so Back into this ID reopens on it rather than the
  /// camera. Moved into the ID's slot on commit and back out on uncommit. In
  /// memory only, never saved with the progress; null on a single-ID run.
  final DocumentCapturePreview? documentPreview;

  /// Left by "Choose another country" on a document from another country
  /// (config/document_country_switch.dart): picking the country it names
  /// keeps the ID and reopens the review, with nothing to scan again. Any
  /// other pick drops it. In memory only.
  final DocumentCountryHint? documentCountryHint;

  /// The holder's nationality (ISO alpha-2) where the document names one
  /// other than its own country (a residence card), from the server's capture
  /// check. The liveness voice speaks that accent rather than the issuer's
  /// (kyc-core docs/VOICE_GUIDANCE.md, "Who speaks", 2026-12-08). Personal
  /// data: in memory only, never logged, saved with the progress or sent
  /// anywhere; it goes with the document (a new country, a new ID, a reset).
  final String? holderNationality;
  final UserData? userData;
  final VerificationMediaIds mediaIds;

  /// The captured selfie's base64 preview, kept CENTRALLY (the liveness
  /// screen's own state and the autoDispose liveness provider die on step
  /// change) so leaving the step and returning restores the review screen
  /// instead of re-running the whole gesture check. mediaIds.selfie beside it
  /// is the durable record; a restored session may hold only the mediaId.
  final String? selfieImage;

  /// The camera frame [selfieImage] was cut from, for the review
  /// (liveness/selfie_review.dart), kept beside it for the same reason: the
  /// autoDispose liveness provider holding it dies on step change, and a
  /// return to the finished step ("Selfie already taken") then showed the
  /// selfie alone, not the scene with the face in the window (user report
  /// 2026-12-12). In memory only; never uploaded or persisted. Dropped with
  /// the selfie.
  final SelfieScene? selfieScene;

  /// The selfie upload's progress report, written by the liveness screen. The
  /// biometric scopes hand over before the upload lands (the review is off),
  /// so the submitted screen waits on THIS rather than on the screen's own
  /// state. See config/selfie_upload_wait.dart.
  final SelfieUploadState selfieUpload;
  final VerificationSubmissionResult? submissionResult;

  /// Per-person verification links the server minted for full-KYC key people
  /// (KYB submissions). The success screen renders them with copy buttons so
  /// the applicant can send each person their link immediately.
  final List<KeyPersonInvite> keyPeopleInvites;
  final String? error;
  final bool isLoading;
  final String documentScanPhase; // 'front' | 'back' | 'complete'

  /// Review phase communicated by DocumentCaptureScreen so the parent
  /// (_VerificationFlowWidget) can update the step header title dynamically.
  /// Values: 'camera' | 'front_preview' | 'camera_back' | 'review' | 'checking'
  final String docReviewPhase;

  /// What the contact step is currently doing, so _VerificationFlowWidget can caption it
  /// — the header is rendered by the shell and cannot see the screen's state.
  /// Empty means "not on a contact step". Mirrors docReviewPhase.
  /// Channel: '' | 'email' | 'phone'. Destination is set only once a code is
  /// actually out, which is what flips the header from promise to instruction.
  final String contactChannel;
  final String contactVia;
  final String contactDestination;

  /// True while a step is showing a full-bleed camera and wants the sheet's
  /// chrome (header, padding, scroll) out of the way. Raised by the step
  /// itself, because only it knows whether the camera is actually on screen —
  /// the primer, permission, preview and review sub-screens all keep chrome.
  final bool immersiveCapture;

  /// Server-driven config: which IDs the org may verify and which SDK
  /// features apply per ID. Fetched once from /api/v1/config on mount.
  final ServerSdkConfig serverConfig;

  /// Answers collected by the questionnaire step (empty until answered). Money
  /// fields store both `<key>` (amount) and `<key>_currency`. Submitted under
  /// `questionnaire` on /verify.
  final Map<String, dynamic> questionnaireAnswers;

  /// Capture-integrity claim from the liveness step (mode + flash outcome).
  /// Submitted under `metadata.device.integrity`, which the server stores as
  /// `deviceMetadata.integrity` and independently re-scores against the
  /// recorded video. Empty = the step didn't report one.
  final Map<String, dynamic> integrity;

  /// The proof-of-address document type key picked in the PoA step (e.g.
  /// `utility_bill`). Submitted as `proofOfAddressType`.
  final String? poaDocumentType;

  /// The country the proof of address is from, pinned when the PoA step
  /// continues. Not the ID's country (`selectedCountry`): people live outside
  /// the country that issued their ID. Submitted as `proofOfAddressCountry`.
  final String? poaCountry;

  /// Artefacts uploaded on the supporting-documents step, keyed by their
  /// catalogue type. Held ON FILE rather than checked: the verification is
  /// already decided by the time they are asked for, so an unreadable upload
  /// costs the applicant nothing. Submitted as `supportingDocuments`.
  final List<SupportingDocumentUpload> supportingDocuments;

  /// The smart address the address-collection step gathered (pin + directions
  /// + optional device fix). On a KYB flow this is the business premises.
  /// Submitted under `address` on /verify. Null until placed.
  final AddressState? address;

  /// The bank account the person named (config/bank_account.dart); null until
  /// they do, or when they skipped an optional step. Saved with session
  /// progress, like the ID number, so a resumed run still submits it, and
  /// restored validate-and-drop (config/bank_account_resume.dart).
  final BankAccountEntry? bankAccount;

  /// A saved address picked from the person's Toden address book instead of
  /// capturing one. Replaces [address] on the submission. Never saved to
  /// session progress: the grant behind it is a short-lived credential.
  final AddressBookReuse? addressBookReuse;

  /// Local file path of the uploaded entrance photo, so the review step can
  /// show it. A display artefact: never serialised, and never restored (a
  /// resumed session holds the uploaded mediaId but not the bytes, so the
  /// entrance step renders its "photo added" placeholder instead).
  final String? addressPhotoPreview;

  /// The presence "how it works" primer was acknowledged this session.
  /// Session-local: never saved, never restored.
  final bool addressIntroSeen;

  /// The entrance step is showing the Street View framer, so the sheet header
  /// says so. Transient: never serialised, never restored.
  final bool addressEntranceFraming;

  /// Contact-verification proofs (email/phone OTP). Tokens are submitted under
  /// `contact` on /verify; the addresses are kept so a returning user sees the
  /// verified state.
  final String? emailToken;
  final String? emailAddress;
  final String? phoneToken;
  final String? phoneNumber;

  /// Channels whose proof the SERVER refused at submit (422
  /// contact_verification_required). Proofs are single-use and expire ~30
  /// minutes after the OTP check, but they ride session progress and are
  /// restored on resume, so a resumed attempt can carry a dead proof while the
  /// step still shows "verified". This routes the person back to re-verify
  /// instead of a retry that resubmits the same dead token forever;
  /// setContactProof clears its channel.
  final List<String> expiredContact;

  /// eMRTD chip data read in the NFC step (null until read or if skipped).
  /// Submitted under `nfc` on /verify.
  final NfcChipData? nfcChipData;

  /// The chip step's read was mocked (Sandbox, or Development with a test
  /// result picked: config/test_result.dart `chipReadMocked`). Submitted as
  /// `chip: {simulated: true}` when no real read exists. Cleared with
  /// [nfcChipData]; never saved in progress.
  final bool nfcChipSimulated;

  /// MRZ read off the captured document photo. Carries the BAC key, so the
  /// chip step can skip straight to reading instead of asking for a second
  /// camera pass.
  final MrzScan? mrzScan;

  /// The document side [mrzScan] was read from (`front` / `back`), or null
  /// when unknown. A retake of the other side keeps the scan: on a two-sided
  /// ID, retaking the back must not drop a code read off the front.
  final String? mrzScanSide;

  /// Business (KYB) details collected in the business-details step: the picked
  /// registry country, product key, registration number, and optional
  /// registered name. Submitted under `business` on /verify.
  final String? businessCountry;
  final String? businessProduct;
  final String? registrationNumber;
  final String? registrationName;

  /// ISO 3166-2 registry region, for the four countries whose register is
  /// split by state or emirate (US/IN/CA/AE). Empty for everywhere else.
  /// Rides the search and the selection-time check.
  final String? businessSubdivisionCode;

  /// "My state or region isn't listed" was chosen: the company is typed in
  /// and the submission says so instead of a region
  /// (config/business_region.dart).
  final bool businessRegionNotListed;

  /// Dev/sandbox only: pins the canned outcome served instead of calling the
  /// register. Sent as `metadata.sandboxOutcome`; production ignores it.
  final String? businessSandboxOutcome;

  /// Dev/sandbox only: the address flow's Test-result pick (the web SDK's
  /// tabs). Sent as `metadata.sandboxOutcome`; production ignores it.
  final String? addressSandboxOutcome;

  /// The tester's "Test result" pick (`approved`, `review`, `declined`), or
  /// null for the real result (config/test_result.dart). Saved with the
  /// session's progress, so a resume keeps it.
  final String? testOutcome;

  /// The tester has answered the Test result sheet this session (Real result
  /// included), so Continue on the opening step no longer asks. Saved with the
  /// progress (config/test_result.dart testResultPickMade).
  final bool testOutcomeChosen;

  /// The Test result sheet is open: Continue on the opening step is held until
  /// the tester answers it (widgets/test_result_sheet.dart).
  final bool testResultAsking;

  /// The Test result sheet is open in change mode, from the header's tester
  /// control: the current pick selected, Continue saves the new one and the
  /// flow stays where it is.
  final bool testResultChanging;

  /// The session's own config served `testResultPicker: true` (the session
  /// start), for a mount whose /config said nothing of it.
  final bool testResultPickerFromSession;

  /// Contact email for key-people invites (collected when the workflow emails
  /// verification links to full-KYC directors/owners).
  final String? businessContactEmail;

  /// Company profile (collectCompanyInfo fields) — echoed on the org's webhook
  /// and address-matched against the registry record server-side. The last
  /// five are registry facts the applicant STATES (their own answer, which the
  /// server compares against the register — where the two differ is the
  /// finding).
  final String? businessAddress;
  final String? businessEmail;
  final String? businessPhone;
  final String? businessWebsite;
  final String? businessDateOfIncorporation;
  final String? businessTaxId;
  final String? businessVatNumber;
  final String? businessCompanyType;
  final String? businessNatureOfBusiness;

  /// Applicant-declared directors & owners (business-key-people step).
  final List<KeyPersonEntry> keyPeople;

  /// The FATF fallback, attested: some companies genuinely have no natural
  /// person who qualifies as a UBO (listed companies, complex trusts, nominee
  /// arrangements). Without it the applicant's only moves are to stall or to
  /// invent one. An attestation the org can branch on, never a verdict — and
  /// the registry lookup still says whatever it says.
  final bool uboUnidentifiable;

  /// Uploaded supporting documents (business-documents step).
  final List<BusinessDocumentUpload> businessDocuments;

  /// The people each uploaded company document named, by mediaId, read as it
  /// was uploaded and already merged into [keyPeople] (config/document_people.dart).
  final Map<String, List<RegistryOfficer>> documentPeople;

  /// Uploads still being read for the people they name.
  final List<String> documentPeopleReading;

  /// The applicant's declared role + optional name (applicant-role step). Their
  /// own identity verification runs as a second, ordinary individual
  /// submission linked back via `metadata.userId`.
  final ApplicantRole? applicantRole;
  final String? applicantName;

  /// The applicant picked THEMSELVES from the entered key people (index into
  /// [keyPeople]). Null = they're someone else / nothing picked. The flagged
  /// entry is merged server-side with the applicant row — one person, one
  /// KYC, one screening, no duplicate invite.
  final int? applicantKeyPersonIndex;

  const VerificationState({
    this.currentStep = VerificationStep.consent,
    this.sessionId,
    this.sessionUrl,
    this.sessionCancelledMessage,
    this.sessionDeclined,
    this.repeatRefusal,
    this.resumedApplication,
    this.businessCheck = const BusinessCheckState(),
    this.selectedCountry,
    this.countryAutoPicked = false,
    this.selectedIdType,
    this.idNumber,
    this.multiIdSlotIndex = 0,
    this.multiIdSlots = const [],
    this.multiIdHeldSlots = const [],
    this.documentPreview,
    this.documentCountryHint,
    this.holderNationality,
    this.userData,
    this.mediaIds = const VerificationMediaIds(),
    this.selfieImage,
    this.selfieScene,
    this.selfieUpload = kIdleSelfieUpload,
    this.submissionResult,
    this.keyPeopleInvites = const [],
    this.error,
    this.isLoading = false,
    this.documentScanPhase = 'front',
    this.docReviewPhase = 'camera',
    this.contactChannel = '',
    this.contactVia = '',
    this.contactDestination = '',
    this.immersiveCapture = false,
    this.serverConfig = ServerSdkConfig.loading,
    this.questionnaireAnswers = const {},
    this.integrity = const {},
    this.poaDocumentType,
    this.poaCountry,
    this.supportingDocuments = const [],
    this.address,
    this.bankAccount,
    this.addressBookReuse,
    this.addressPhotoPreview,
    this.addressIntroSeen = false,
    this.addressEntranceFraming = false,
    this.emailToken,
    this.emailAddress,
    this.phoneToken,
    this.phoneNumber,
    this.expiredContact = const [],
    this.nfcChipData,
    this.nfcChipSimulated = false,
    this.mrzScan,
    this.mrzScanSide,
    this.businessCountry,
    this.businessProduct,
    this.registrationNumber,
    this.registrationName,
    this.businessSubdivisionCode,
    this.businessRegionNotListed = false,
    this.businessSandboxOutcome,
    this.addressSandboxOutcome,
    this.testOutcome,
    this.testOutcomeChosen = false,
    this.testResultAsking = false,
    this.testResultChanging = false,
    this.testResultPickerFromSession = false,
    this.businessContactEmail,
    this.businessAddress,
    this.businessEmail,
    this.businessPhone,
    this.businessWebsite,
    this.businessDateOfIncorporation,
    this.businessTaxId,
    this.businessVatNumber,
    this.businessCompanyType,
    this.businessNatureOfBusiness,
    this.keyPeople = const [],
    this.uboUnidentifiable = false,
    this.businessDocuments = const [],
    this.documentPeople = const {},
    this.documentPeopleReading = const [],
    this.applicantRole,
    this.applicantName,
    this.applicantKeyPersonIndex,
  });

  /// A selfie taken: [scene] is the frame it was cut from, when already
  /// known. The same selfie keeps the scene it has; a new one never keeps
  /// the last one's.
  VerificationState withSelfie(String selfie, {SelfieScene? scene}) => copyWith(
        selfieImage: selfie,
        selfieScene: scene,
        clearSelfieScene: !_sameSelfie(selfieImage, selfie),
      );

  /// The frame the selfie [forSelfie] was cut from, encoded after it was
  /// shown. Ignored when that selfie is no longer the one held (a retake).
  VerificationState withSelfieScene(SelfieScene scene, {required String forSelfie}) =>
      _sameSelfie(selfieImage, forSelfie) ? copyWith(selfieScene: scene) : this;

  static bool _sameSelfie(String? held, String selfie) =>
      held != null && (identical(held, selfie) || held == selfie);

  VerificationState copyWith({
    VerificationStep? currentStep,
    String? sessionId,
    String? sessionUrl,
    String? sessionCancelledMessage,
    SessionDeclined? sessionDeclined,
    RepeatRefusal? repeatRefusal,
    ResumedApplication? resumedApplication,
    BusinessCheckState? businessCheck,
    String? selectedCountry,
    bool? countryAutoPicked,
    IdTypeConfig? selectedIdType,
    String? idNumber,
    int? multiIdSlotIndex,
    List<MultiIdSlot>? multiIdSlots,
    List<MultiIdSlot>? multiIdHeldSlots,
    DocumentCapturePreview? documentPreview,
    bool clearDocumentPreview = false,
    DocumentCountryHint? documentCountryHint,
    bool clearDocumentCountryHint = false,
    String? holderNationality,
    bool clearHolderNationality = false,
    UserData? userData,
    VerificationMediaIds? mediaIds,
    VerificationSubmissionResult? submissionResult,
    List<KeyPersonInvite>? keyPeopleInvites,
    String? error,
    bool? isLoading,
    String? documentScanPhase,
    String? docReviewPhase,
    String? contactChannel,
    String? contactVia,
    String? contactDestination,
    bool? immersiveCapture,
    ServerSdkConfig? serverConfig,
    Map<String, dynamic>? questionnaireAnswers,
    Map<String, dynamic>? integrity,
    String? poaDocumentType,
    String? poaCountry,
    List<SupportingDocumentUpload>? supportingDocuments,
    AddressState? address,
    // Starting the address over must null the pin, which `?? this` cannot
    // express — the same explicit-flag pattern as clearSelectedIdType.
    bool clearAddress = false,
    BankAccountEntry? bankAccount,
    // Skipping an optional bank step must null the entry, which `?? this` cannot express.
    bool clearBankAccount = false,
    AddressBookReuse? addressBookReuse,
    bool clearAddressBookReuse = false,
    String? addressPhotoPreview,
    bool clearAddressPhotoPreview = false,
    bool? addressIntroSeen,
    bool? addressEntranceFraming,
    String? emailToken,
    // Explicit flags: null tokens cannot be set via `?? this` (the
    // clearSelectedIdType pattern) — used by submit recovery.
    bool clearEmailToken = false,
    String? emailAddress,
    String? phoneToken,
    bool clearPhoneToken = false,
    String? phoneNumber,
    NfcChipData? nfcChipData,
    bool? nfcChipSimulated,
    MrzScan? mrzScan,
    // The side a new [mrzScan] was read from; it goes with that scan, so a new
    // scan without one is a scan of unknown side.
    String? mrzScanSide,
    // A retake or another ID drops the photo page's code: it unlocks only
    // the document it was read from. Clearing the ID clears it too.
    bool clearMrzScan = false,
    String? businessCountry,
    String? businessProduct,
    String? registrationNumber,
    String? registrationName,
    String? businessSubdivisionCode,
    bool? businessRegionNotListed,
    String? businessSandboxOutcome,
    String? addressSandboxOutcome,
    String? testOutcome,
    // Back to the real result must null the pick, which `?? this` cannot express.
    bool clearTestOutcome = false,
    bool? testOutcomeChosen,
    bool? testResultAsking,
    bool? testResultChanging,
    bool? testResultPickerFromSession,
    String? businessContactEmail,
    String? businessAddress,
    String? businessEmail,
    String? businessPhone,
    String? businessWebsite,
    String? businessDateOfIncorporation,
    String? businessTaxId,
    String? businessVatNumber,
    String? businessCompanyType,
    String? businessNatureOfBusiness,
    List<KeyPersonEntry>? keyPeople,
    bool? uboUnidentifiable,
    List<BusinessDocumentUpload>? businessDocuments,
    Map<String, List<RegistryOfficer>>? documentPeople,
    List<String>? documentPeopleReading,
    ApplicantRole? applicantRole,
    String? applicantName,
    int? applicantKeyPersonIndex,
    // "I'm not one of these people" — copyWith can't null a field via
    // `?? this`, so this explicit flag clears the self-selection.
    bool clearApplicantKeyPersonIndex = false,
    // Picking a new country invalidates the selected ID; copyWith can't null a
    // field via `?? this`, so this explicit flag clears it (and its number).
    bool clearSelectedIdType = false,
    // Another ID picked: its number is not this one's.
    bool clearIdNumber = false,
    bool clearNfcChipData = false,
    // Removing the PoA upload also clears the kind it was labelled with.
    bool clearPoaDocumentType = false,
    String? selfieImage,
    SelfieScene? selfieScene,
    // A new selfie with no scene of its own: copyWith can't null a field via `?? this`.
    bool clearSelfieScene = false,
    SelfieUploadState? selfieUpload,
    // Retake: copyWith can't null a field via `?? this`.
    bool clearSelfieImage = false,
    List<String>? expiredContact,
  }) =>
      VerificationState(
        currentStep: currentStep ?? this.currentStep,
        sessionId: sessionId ?? this.sessionId,
      sessionUrl: sessionUrl ?? this.sessionUrl,
        sessionCancelledMessage:
            sessionCancelledMessage ?? this.sessionCancelledMessage,
        sessionDeclined: sessionDeclined ?? this.sessionDeclined,
        repeatRefusal: repeatRefusal ?? this.repeatRefusal,
        resumedApplication: resumedApplication ?? this.resumedApplication,
        businessCheck: businessCheck ?? this.businessCheck,
        selectedCountry: selectedCountry ?? this.selectedCountry,
        countryAutoPicked: countryAutoPicked ?? this.countryAutoPicked,
        selectedIdType:
            clearSelectedIdType ? null : (selectedIdType ?? this.selectedIdType),
        idNumber: clearSelectedIdType || clearIdNumber ? null : (idNumber ?? this.idNumber),
        multiIdSlotIndex: multiIdSlotIndex ?? this.multiIdSlotIndex,
        multiIdSlots: multiIdSlots ?? this.multiIdSlots,
        multiIdHeldSlots: multiIdHeldSlots ?? this.multiIdHeldSlots,
        // The review belongs to the picked ID, so clearing the ID clears it.
        documentPreview: clearDocumentPreview || clearSelectedIdType
            ? null
            : (documentPreview ?? this.documentPreview),
        documentCountryHint: clearDocumentCountryHint
            ? null
            : (documentCountryHint ?? this.documentCountryHint),
        holderNationality: clearHolderNationality
            ? null
            : (holderNationality ?? this.holderNationality),
        userData: userData ?? this.userData,
        mediaIds: mediaIds ?? this.mediaIds,
        selfieImage: clearSelfieImage ? null : (selfieImage ?? this.selfieImage),
        selfieScene: clearSelfieImage || clearSelfieScene
            ? selfieScene
            : (selfieScene ?? this.selfieScene),
        // A retake drops the old upload's record with the selfie.
        selfieUpload: clearSelfieImage ? kIdleSelfieUpload : (selfieUpload ?? this.selfieUpload),
        submissionResult: submissionResult ?? this.submissionResult,
        keyPeopleInvites: keyPeopleInvites ?? this.keyPeopleInvites,
        error: error ?? this.error,
        isLoading: isLoading ?? this.isLoading,
        documentScanPhase: documentScanPhase ?? this.documentScanPhase,
        docReviewPhase: docReviewPhase ?? this.docReviewPhase,
        contactChannel: contactChannel ?? this.contactChannel,
        contactVia: contactVia ?? this.contactVia,
        contactDestination: contactDestination ?? this.contactDestination,
        immersiveCapture: immersiveCapture ?? this.immersiveCapture,
        serverConfig: serverConfig ?? this.serverConfig,
        questionnaireAnswers:
            questionnaireAnswers ?? this.questionnaireAnswers,
        integrity: integrity ?? this.integrity,
        poaDocumentType:
            clearPoaDocumentType ? null : (poaDocumentType ?? this.poaDocumentType),
        poaCountry: poaCountry ?? this.poaCountry,
        supportingDocuments: supportingDocuments ?? this.supportingDocuments,
        address: clearAddress ? null : (address ?? this.address),
        bankAccount: clearBankAccount ? null : (bankAccount ?? this.bankAccount),
        addressBookReuse: clearAddressBookReuse
            ? null
            : (addressBookReuse ?? this.addressBookReuse),
        addressPhotoPreview: clearAddressPhotoPreview
            ? null
            : (addressPhotoPreview ?? this.addressPhotoPreview),
        addressIntroSeen: addressIntroSeen ?? this.addressIntroSeen,
        addressEntranceFraming:
            addressEntranceFraming ?? this.addressEntranceFraming,
        emailToken: clearEmailToken ? null : (emailToken ?? this.emailToken),
        emailAddress: emailAddress ?? this.emailAddress,
        phoneToken: clearPhoneToken ? null : (phoneToken ?? this.phoneToken),
        phoneNumber: phoneNumber ?? this.phoneNumber,
        expiredContact: expiredContact ?? this.expiredContact,
        nfcChipData: clearNfcChipData ? null : (nfcChipData ?? this.nfcChipData),
        // A cleared chip read clears a mocked one too: it is the same read.
        nfcChipSimulated: nfcChipSimulated ??
            (clearNfcChipData ? false : this.nfcChipSimulated),
        mrzScan: clearMrzScan || clearSelectedIdType
            ? null
            : (mrzScan ?? this.mrzScan),
        mrzScanSide: clearMrzScan || clearSelectedIdType
            ? null
            : (mrzScan != null ? mrzScanSide : this.mrzScanSide),
        businessCountry: businessCountry ?? this.businessCountry,
        businessProduct: businessProduct ?? this.businessProduct,
        registrationNumber: registrationNumber ?? this.registrationNumber,
        registrationName: registrationName ?? this.registrationName,
        businessSubdivisionCode:
            businessSubdivisionCode ?? this.businessSubdivisionCode,
        businessRegionNotListed:
            businessRegionNotListed ?? this.businessRegionNotListed,
        businessSandboxOutcome:
            businessSandboxOutcome ?? this.businessSandboxOutcome,
        addressSandboxOutcome:
            addressSandboxOutcome ?? this.addressSandboxOutcome,
        testOutcome: clearTestOutcome ? null : (testOutcome ?? this.testOutcome),
        testOutcomeChosen: testOutcomeChosen ?? this.testOutcomeChosen,
        testResultAsking: testResultAsking ?? this.testResultAsking,
        testResultChanging: testResultChanging ?? this.testResultChanging,
        testResultPickerFromSession:
            testResultPickerFromSession ?? this.testResultPickerFromSession,
        businessContactEmail:
            businessContactEmail ?? this.businessContactEmail,
        businessAddress: businessAddress ?? this.businessAddress,
        businessEmail: businessEmail ?? this.businessEmail,
        businessPhone: businessPhone ?? this.businessPhone,
        businessWebsite: businessWebsite ?? this.businessWebsite,
        businessDateOfIncorporation:
            businessDateOfIncorporation ?? this.businessDateOfIncorporation,
        businessTaxId: businessTaxId ?? this.businessTaxId,
        businessVatNumber: businessVatNumber ?? this.businessVatNumber,
        businessCompanyType: businessCompanyType ?? this.businessCompanyType,
        businessNatureOfBusiness:
            businessNatureOfBusiness ?? this.businessNatureOfBusiness,
        keyPeople: keyPeople ?? this.keyPeople,
        uboUnidentifiable: uboUnidentifiable ?? this.uboUnidentifiable,
        businessDocuments: businessDocuments ?? this.businessDocuments,
        documentPeople: documentPeople ?? this.documentPeople,
        documentPeopleReading:
            documentPeopleReading ?? this.documentPeopleReading,
        applicantRole: applicantRole ?? this.applicantRole,
        applicantName: applicantName ?? this.applicantName,
        applicantKeyPersonIndex: clearApplicantKeyPersonIndex
            ? null
            : (applicantKeyPersonIndex ?? this.applicantKeyPersonIndex),
      );

  VerificationState clearError() => copyWith(error: null);
}

/// The registry check run when the applicant confirms their company.
///
/// `skipped` and `limit_reached` are normal outcomes, not failures: the
/// organisation could not be charged (or this application has spent its lookup
/// budget), so the flow carries on and the check happens at submission instead.
/// `register_gap` is a "not found" the server lets continue: the applicant
/// types the company's details in instead (config/business_register_gap.dart).
/// `manual` is the applicant's own choice to type the company in: nothing is
/// asked of the register until submission.
/// Mirrors the web SDK's BusinessCheckState — keep the two in lockstep.
class BusinessCheckState {
  /// 'idle' | 'checking' | 'found' | 'not_found' | 'register_gap' | 'manual'
  /// | 'skipped' | 'unavailable' | 'limit_reached'
  final String status;

  /// What the register holds, when it answered.
  final BusinessCompanyRecord? company;

  /// The officers on file — what makes the key-people question a confirmation.
  final List<RegistryOfficer> officers;

  /// The register has not sent the shareholders yet, so [officers] has no
  /// owners. The server adds them to the application when they arrive; the
  /// key-people step says so (config/ownership_pending.dart).
  final bool ownershipPending;

  /// Which company was checked (normalised uppercase), so a changed number
  /// re-runs it and a repeat press does not pay to be told again.
  final String? checkedNumber;

  /// Which form fields the REGISTER filled, as opposed to the applicant
  /// (canonical business field keys, e.g. 'registrationName', 'address').
  ///
  /// Kept so that changing which company this is can clear exactly those and
  /// nothing else. Without it, switching company left the previous register's
  /// address and email sitting in the form under the new company's name — and
  /// because the prefill only writes into empty fields, those leftovers also
  /// blocked the new register's real values from ever landing.
  final List<String> prefilled;

  /// The company details the server asked the applicant to type in when the
  /// register could not find the company (`register_gap`): company-field keys
  /// plus 'registrationName'; null otherwise. While set, the details screen
  /// shows and requires each of them.
  final List<String>? registerGapRequiredFields;

  const BusinessCheckState({
    this.status = 'idle',
    this.company,
    this.officers = const [],
    this.ownershipPending = false,
    this.checkedNumber,
    this.prefilled = const [],
    this.registerGapRequiredFields,
  });

  BusinessCheckState copyWith({
    String? status,
    BusinessCompanyRecord? company,
    List<RegistryOfficer>? officers,
    bool? ownershipPending,
    String? checkedNumber,
    List<String>? prefilled,
    List<String>? registerGapRequiredFields,
    bool clearCompany = false,
    bool clearRegisterGap = false,
  }) =>
      BusinessCheckState(
        status: status ?? this.status,
        company: clearCompany ? null : (company ?? this.company),
        officers: officers ?? this.officers,
        ownershipPending: ownershipPending ?? this.ownershipPending,
        checkedNumber: checkedNumber ?? this.checkedNumber,
        prefilled: prefilled ?? this.prefilled,
        registerGapRequiredFields: clearRegisterGap
            ? null
            : (registerGapRequiredFields ?? this.registerGapRequiredFields),
      );
}

/// What `checkBusiness` resolves with. Only a definitive "not on the register"
/// stops the flow; the company record is handed back for the prefill.
typedef BusinessCheckResult = ({bool canContinue, BusinessCompanyRecord? company});

/// A document side as the scan state records it: `front` or `back`, anything
/// else (an older server's empty side, no side at all) as unknown.
String? documentSideOrNull(String? side) =>
    side == 'front' || side == 'back' ? side : null;
