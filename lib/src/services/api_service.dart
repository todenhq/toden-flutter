import '../config/address_book.dart';
import '../config/bank_account.dart';
import '../config/business_search.dart' show businessSearchQueryParameters;
import '../config/company_types.dart' show parseCompanyTypes;
import '../config/signature.dart';
import '../config/upload_capture.dart';
import '../config/capture_cameras.dart' show uploadCamera;
import 'file_metadata/file_metadata.dart' show uploadFileMetadata;
import '../liveness/signed_capture.dart' show uploadSha256;
import '../config/selfie_capture_check.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../i18n/translate.dart';
import '../nfc/emrtd_active_auth.dart';
import '../liveness/camera_colour_switch.dart' show cameraColourCheckServed;
import '../config/test_result.dart' show testResultPickerServed;
import '../liveness/direction_plan.dart';
import '../utils/map_tiles.dart' show MapLatLng;
import '../utils/resolve_url.dart' show rebaseServerAssets;
import '../utils/journey_client.dart' show recordJourneyEvent, uploadDetail;
import 'api_business.dart';
import 'api_liveness.dart';

// Re-exported so callers keep a single view of the HTTP contract.
export 'api_business.dart';
export 'api_liveness.dart';
export 'sdk_branding.dart';
import 'sdk_branding.dart';
import 'upload_refusal.dart';
import '../config/ownership_pending.dart' show summaryOwnershipPending;
import '../config/sample_documents.dart';
import '../config/test_ids.dart' show SandboxTestId, sandboxTestIdsFrom;
import '../config/test_contacts.dart' show TestContact, TestContactChannel, testContactsFrom;

// The Address Intelligence surface. Parts rather than sibling libraries
// because the calls need the private Dio client and error mapper.
part 'api_address.dart';
part 'api_address_calls.dart';
part 'api_address_book.dart';
part 'api_device.dart';
part 'api_contact_engine.dart';
part 'api_bank_account.dart';
part 'api_sample_documents.dart';
part 'api_test_ids.dart';
part 'api_test_contacts.dart';
part 'api_biometric_consent.dart';
part 'api_session_media.dart';

// ─── SDK version ─────────────────────────────────────────────────────────────
//
// Sent on every request as the X-SDK-Version header so the server can log
// which SDK versions are in the wild and gate breaking API changes by version.
// Keep in sync with pubspec.yaml `version`.

const String kSdkVersion = '4.10.0';

// ─── Exception ────────────────────────────────────────────────────────────────

class VerificationApiException implements Exception {
  final int statusCode;
  final String error;
  final String? message;
  final Map<String, dynamic>? details;

  const VerificationApiException({
    required this.statusCode,
    required this.error,
    this.message,
    this.details,
  });

  @override
  String toString() =>
      'VerificationApiException($statusCode): $error${message != null ? ' — $message' : ''}';
}

// ─── Upload ───────────────────────────────────────────────────────────────────

/// Allowed media types for the /api/v1/upload endpoint.
/// Matches the server's `TypeSchema` in routes/sdk/upload.ts.
class MediaType {
  static const documentFront = 'document_front';
  static const documentBack = 'document_back';
  static const selfie = 'selfie';
  static const documentFrontVideo = 'document_front_video';
  static const documentBackVideo = 'document_back_video';
  static const livenessVideo = 'liveness_video';

  /// One depth frame of the face from the iPhone's Face ID camera: a 16-bit
  /// greyscale PNG in millimetres (liveness/depth_frame.dart).
  static const livenessDepth = 'liveness_depth';
  static const proofOfAddress = 'proof_of_address';
  static const addressPhoto = 'address_photo';
  static const businessDocument = 'business_document';
  static const supportingDocument = 'supporting_document';

  /// An unposed frame of the applicant taken silently while the front camera
  /// was already open (config/silent_capture.dart). JPEG only.
  static const silentCapture = 'silent_capture';
}

/// The longest attempt session id an upload form names; a longer one is not
/// sent (the web SDK's rule).
const int kUploadSessionMax = 64;

/// Response from `POST /api/v1/upload` — the stored mediaId referenced later
/// in the verify request.
class UploadResponse {
  final String mediaId;

  const UploadResponse({required this.mediaId});

  factory UploadResponse.fromJson(Map<String, dynamic> json) =>
      UploadResponse(mediaId: json['mediaId'] as String);
}

/// Response from `POST /api/v1/document-capture/check`: what the server's
/// decision-time detectors made of one uploaded document side. `false` =
/// looked and found nothing (ask for a retake), `true` = fine, `null` = not
/// applicable or could not look (treated as fine).
class DocumentCaptureCheckResult {
  /// `front` | `back`.
  final String side;
  final bool? face;
  final bool? barcode;

  /// The whole document, all four corners, is in the photo. Null from a
  /// server that does not check it (before 2026-11-09).
  final bool? complete;

  /// Sharp enough to read. `false` = too blurry: the verification would fail
  /// on it, so it is taken again (Core 2026-12-08). Null from an older
  /// server, or when the focus could not be measured.
  final bool? sharp;

  /// The document's machine-readable zone, read with every check digit valid,
  /// names the country the applicant picked. `false` = it names another one
  /// (the verification would decline it as `document_country_mismatch`).
  /// Null from a server that does not check it (before 2026-11-27), or when
  /// it could not tell.
  final bool? country;

  /// The country the document itself names (ISO alpha-2), sent only beside
  /// `country: false` (Core 2026-12-01). It lets the step offer "Switch to
  /// {country}" and keep the photos. Null from an older server, or when the
  /// reading named no country.
  final String? issuingCountry;

  /// What unlocks the document's chip, read from its zone with every check
  /// digit valid (Core 2026-12-01). Sent only for a chip-capable ID on a
  /// workflow whose chip step is on, so the chip step need not ask for the
  /// photo page again. Null from an older server, or when malformed.
  final DocumentChipAccess? chipAccess;

  /// The holder's nationality (ISO alpha-2), sent only where the document
  /// names one other than its own country, such as a residence card held by
  /// a foreign national (Core 2026-12-08). The liveness voice speaks that
  /// accent rather than the issuer's. Null from an older server, or when it
  /// is not a two-letter code. Personal data: never logged or saved.
  final String? nationality;

  const DocumentCaptureCheckResult({
    required this.side,
    this.face,
    this.barcode,
    this.complete,
    this.sharp,
    this.country,
    this.issuingCountry,
    this.chipAccess,
    this.nationality,
  });

  /// This answer, said of [side] instead.
  DocumentCaptureCheckResult forSide(String side) => DocumentCaptureCheckResult(
        side: side,
        face: face,
        barcode: barcode,
        complete: complete,
        sharp: sharp,
        country: country,
        issuingCountry: issuingCountry,
        chipAccess: chipAccess,
        nationality: nationality,
      );

  factory DocumentCaptureCheckResult.fromJson(Map<String, dynamic> json) =>
      DocumentCaptureCheckResult(
        side: json['side'] is String ? json['side'] as String : '',
        // Anything but a real boolean is "could not look", never a problem.
        face: json['face'] is bool ? json['face'] as bool : null,
        barcode: json['barcode'] is bool ? json['barcode'] as bool : null,
        complete: json['complete'] is bool ? json['complete'] as bool : null,
        sharp: json['sharp'] is bool ? json['sharp'] as bool : null,
        country: json['country'] is bool ? json['country'] as bool : null,
        issuingCountry: _isoCountry(json['issuingCountry']),
        chipAccess: DocumentChipAccess.fromJson(json['chipAccess']),
        nationality: _isoCountry(json['nationality']),
      );

  /// Two letters, upper-cased, or null: a malformed value offers no switch
  /// and picks no voice.
  static String? _isoCountry(Object? value) {
    if (value is! String) return null;
    final code = value.trim().toUpperCase();
    return RegExp(r'^[A-Z]{2}$').hasMatch(code) ? code : null;
  }
}

/// The chip's access key as the document's zone prints it: the document
/// number without '<' fillers, and the dates of birth and expiry as YYMMDD.
///
/// The applicant's personal data: held only as long as the MRZ scan it
/// becomes, and never logged (no [toString] that prints it).
class DocumentChipAccess {
  final String documentNumber;
  final String dateOfBirth;
  final String dateOfExpiry;

  const DocumentChipAccess({
    required this.documentNumber,
    required this.dateOfBirth,
    required this.dateOfExpiry,
  });

  static final _documentNumber = RegExp(r'^[A-Z0-9]{1,20}$');
  static final _yymmdd = RegExp(r'^[0-9]{6}$');

  /// Null unless every field is well formed: an alphanumeric document number
  /// and two six-digit dates. A malformed key would only fail at the chip,
  /// after the applicant had been told the photo page was done.
  static DocumentChipAccess? fromJson(Object? json) {
    if (json is! Map) return null;
    final number = json['documentNumber'];
    final birth = json['dateOfBirth'];
    final expiry = json['dateOfExpiry'];
    if (number is! String || birth is! String || expiry is! String) return null;
    final doc = number.trim().toUpperCase();
    if (!_documentNumber.hasMatch(doc)) return null;
    if (!_yymmdd.hasMatch(birth) || !_yymmdd.hasMatch(expiry)) return null;
    return DocumentChipAccess(
      documentNumber: doc,
      dateOfBirth: birth,
      dateOfExpiry: expiry,
    );
  }
}

// ─── Verify ───────────────────────────────────────────────────────────────────

class VerifyUserData {
  final String? firstName;
  final String? lastName;
  final String? dateOfBirth;

  /// The applicant's email, when the integrator passed one. Kept server-side as
  /// the address for any email the org has us send about a decision.
  final String? email;

  const VerifyUserData({this.firstName, this.lastName, this.dateOfBirth, this.email});

  Map<String, dynamic> toJson() => {
        if (firstName != null) 'firstName': firstName,
        if (lastName != null) 'lastName': lastName,
        if (dateOfBirth != null) 'dateOfBirth': dateOfBirth,
        if (email != null) 'email': email,
      };
}

class VerifyMediaIds {
  final String? documentFront;
  final String? documentBack;
  final String? selfie;
  final String? documentFrontVideo;
  final String? documentBackVideo;
  final String? livenessVideo;
  final String? livenessDepth;
  final String? proofOfAddress;
  final String? addressPhoto;

  /// Silent-capture frames, keyed `silentCapture1..3` (1-based, capture
  /// order, no gaps). Built by `silentCaptureMediaIds`.
  final Map<String, String> silentCaptures;

  const VerifyMediaIds({
    this.silentCaptures = const {},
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

  Map<String, dynamic> toJson() => {
        if (documentFront != null) 'documentFront': documentFront,
        if (documentBack != null) 'documentBack': documentBack,
        if (selfie != null) 'selfie': selfie,
        if (documentFrontVideo != null) 'documentFrontVideo': documentFrontVideo,
        if (documentBackVideo != null) 'documentBackVideo': documentBackVideo,
        if (livenessVideo != null) 'livenessVideo': livenessVideo,
        if (livenessDepth != null) 'livenessDepth': livenessDepth,
        if (proofOfAddress != null) 'proofOfAddress': proofOfAddress,
        if (addressPhoto != null) 'addressPhoto': addressPhoto,
        ...silentCaptures,
      };

  bool get isEmpty =>
      silentCaptures.isEmpty &&
      documentFront == null &&
      documentBack == null &&
      selfie == null &&
      documentFrontVideo == null &&
      documentBackVideo == null &&
      livenessVideo == null &&
      livenessDepth == null &&
      proofOfAddress == null &&
      addressPhoto == null;
}

/// Business (KYB) submission block — the registry lookup inputs. Sent instead of
/// media; the server derives the subject type from the (required) published KYB
/// workflow, not this block.
class VerifyBusiness {
  final String registrationNumber;
  final String? registrationName;
  final String? product;

  /// The registry region (ISO 3166-2) chosen, where the register is split by
  /// state or region. Never sent with [regionNotListed].
  final String? subdivisionCode;

  /// "My state or region isn't listed": Core asks no register and treats the
  /// company as not found, so the workflow's not-found rule decides. Sent
  /// only when true, and then instead of [subdivisionCode].
  final bool regionNotListed;

  /// Contact email for key-people verification — the server emails this address
  /// the invite links when the workflow's `keyPeople.invite.channel` is 'email'
  /// and a role needs full KYC.
  final String? contactEmail;

  /// Company profile (collectCompanyInfo fields) — echoed on the org's webhook
  /// and address-matched against the registry record.
  final String? address;
  final String? email;
  final String? phone;
  final String? website;

  /// The five registry facts the applicant STATES, sent only when filled. The
  /// server drops any the workflow has switched off (validate-and-drop), and
  /// an under-send is what the required-field 422 is for.
  final String? dateOfIncorporation;
  final String? taxId;
  final String? vatNumber;
  final String? companyType;
  final String? natureOfBusiness;

  /// Uploaded company documents (`[{ group, mediaId }]`, the server recognising
  /// which document each is; an upload restored from before recognition sends
  /// `{ type, mediaId }`). Only honoured when the workflow's
  /// `business.documents` block configures them.
  final List<Map<String, dynamic>>? documents;

  /// Applicant-declared directors & owners (≤20; `email` drives auto-sent
  /// invites). Only honored when the workflow sets `keyPeople.collect`.
  final List<Map<String, dynamic>>? keyPeople;

  /// The FATF fallback, attested: no natural person qualifies as a UBO.
  /// Branchable server-side as `keyPeople.uboUnidentifiable`; a claim, never a
  /// finding.
  final bool uboUnidentifiable;

  /// The applicant's declared role (+ optional name — the server backfills it
  /// from their verified KYC when absent).
  final Map<String, dynamic>? applicant;

  const VerifyBusiness({
    required this.registrationNumber,
    this.registrationName,
    this.product,
    this.subdivisionCode,
    this.regionNotListed = false,
    this.contactEmail,
    this.address,
    this.email,
    this.phone,
    this.website,
    this.dateOfIncorporation,
    this.taxId,
    this.vatNumber,
    this.companyType,
    this.natureOfBusiness,
    this.documents,
    this.keyPeople,
    this.uboUnidentifiable = false,
    this.applicant,
  });

  static bool _has(String? v) => v != null && v.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'registrationNumber': registrationNumber,
        if (_has(registrationName)) 'registrationName': registrationName,
        if (product != null) 'product': product,
        if (regionNotListed)
          'regionNotListed': true
        else if (_has(subdivisionCode?.trim()))
          'subdivisionCode': subdivisionCode!.trim(),
        if (_has(contactEmail)) 'contactEmail': contactEmail,
        if (_has(address)) 'address': address,
        if (_has(email)) 'email': email,
        if (_has(phone)) 'phone': phone,
        if (_has(website)) 'website': website,
        if (_has(dateOfIncorporation)) 'dateOfIncorporation': dateOfIncorporation,
        if (_has(taxId)) 'taxId': taxId,
        if (_has(vatNumber)) 'vatNumber': vatNumber,
        if (_has(companyType)) 'companyType': companyType,
        if (_has(natureOfBusiness)) 'natureOfBusiness': natureOfBusiness,
        if (documents != null && documents!.isNotEmpty) 'documents': documents,
        if (keyPeople != null && keyPeople!.isNotEmpty) 'keyPeople': keyPeople,
        if (uboUnidentifiable) 'uboUnidentifiable': true,
        if (applicant != null) 'applicant': applicant,
      };
}

/// eMRTD chip payload (base64 DG1 + optional EF.SOD + client-reported session
/// type). Rides the `mediaIds` row json server-side; passive authentication is
/// server-side (the `chipAuth` flag is informational only).
class VerifyNfc {
  final String dg1;
  final String? sod;

  /// Base64 DG2 (the chip portrait). Authenticated server-side against the SOD's
  /// DG2 hash; omitted when the portrait couldn't be read.
  final String? dg2;

  /// The OPTIONAL groups: the displayed signature image (DG7) and additional
  /// personal / document details (DG11 / DG12). Verified against the SOD like
  /// DG2; recorded on the result, never decisive.
  final String? dg7;
  final String? dg11;
  final String? dg12;

  /// DG15 (the chip's ACTIVE-AUTHENTICATION public key), its signature over the
  /// challenge the server issued, and which challenge that was — the ANTI-CLONE
  /// proof. Passive authentication says the issuing state signed this data;
  /// only these say it is the chip they signed it onto. Verified server-side
  /// against a SOD-bound DG15, never here: a client that checked its own chip
  /// could be patched to say yes.
  final String? dg15;
  final String? aaSignature;
  final String? aaChallengeId;

  /// STRICTLY `bac` | `pace` | `none` — the server validates it as an enum and
  /// rejects the whole submission for anything else.
  final String chipAuth;

  /// Why the session used [chipAuth]. Diagnostic only; free text.
  final String? paceOutcome;
  final String? paceDetail;

  const VerifyNfc({
    required this.dg1,
    this.sod,
    this.dg2,
    this.dg7,
    this.dg11,
    this.dg12,
    this.dg15,
    this.aaSignature,
    this.aaChallengeId,
    this.chipAuth = 'bac',
    this.paceOutcome,
    this.paceDetail,
  });

  Map<String, dynamic> toJson() => {
        'dg1': dg1,
        if (sod != null) 'sod': sod,
        if (dg2 != null) 'dg2': dg2,
        // The optional groups. Hash-verified server-side against the SOD like
        // DG2; recorded, never decisive.
        if (dg7 != null) 'dg7': dg7,
        if (dg11 != null) 'dg11': dg11,
        if (dg12 != null) 'dg12': dg12,
        // The anti-clone proof. Sent only when the chip actually signed.
        if (dg15 != null) 'dg15': dg15,
        if (aaSignature != null) 'aaSignature': aaSignature,
        if (aaChallengeId != null) 'aaChallengeId': aaChallengeId,
        'chipAuth': chipAuth,
        if (paceOutcome != null) 'paceOutcome': paceOutcome,
        if (paceDetail != null) 'paceDetail': paceDetail,
      };
}

class VerifyMetadata {
  final String requestId;
  final Map<String, String>? extra;
  final Map<String, dynamic>? device;

  const VerifyMetadata({
    required this.requestId,
    this.extra,
    this.device,
  });

  Map<String, dynamic> toJson() => {
        'requestId': requestId,
        ...?extra,
        if (device != null) 'device': device,
      };
}

class VerifyRequest {
  final String country;
  final String idType;
  final String? idNumber;

  /// The attempt session this run happened under — the verification adopts its
  /// id, and a registry check paid at selection is not paid again at submit.
  final String? sessionId;

  /// Attribution to the workflow this submission ran under. The server
  /// validates-and-drops a stale/foreign id — it never fails the submission.
  final String? workflowId;

  /// Liveness method (`gestures`/`flash`/`both`/`passive`) — the server prices by it. Only
  /// sent for prop-configured mounts; a resolved workflow wins server-side.
  final String? livenessMode;

  /// Multi-ID: every check in the run, in pick order (2–3). ONE verification
  /// comes back, judged by the workflow's pass policy. The top-level
  /// `idType`/`idNumber` mirror the first entry, so anything reading a
  /// verification's own ID keeps one meaning.
  final List<Map<String, dynamic>>? idChecks;

  /// The org's user reference → Entity.externalUserId at the seam (not matched).
  final String? userId;
  final VerifyUserData? userData;
  final VerifyMediaIds? mediaIds;

  /// Questionnaire answers (money fields include their `<key>_currency`
  /// companion). Validated server-side against the workflow's published
  /// definition; unknown keys dropped.
  final Map<String, dynamic>? questionnaire;

  /// The proof-of-address document type (`utility_bill` / `bank_statement` /
  /// `tenancy_agreement` / `government_document` / `other`), sent alongside
  /// `mediaIds.proofOfAddress`.
  final String? proofOfAddressType;

  /// ISO-2 of the country the proof of address is from (absent = the
  /// verification's).
  final String? proofOfAddressCountry;

  /// Supporting documents the org keeps ON FILE — `[{ type, mediaId }]`.
  /// Validated against the workflow's requested list: anything it did not ask
  /// for is dropped, a missing required one is a 422. The checks that follow
  /// are soft and never change the verification's status.
  final List<Map<String, dynamic>>? supportingDocuments;

  /// Address Intelligence — the smart-address block (pin + optional directions
  /// + device fix), when the address-collection step gathered one. On a KYB
  /// submission the pin is the business premises. Built by `addressPayload`.
  final Map<String, dynamic>? address;

  /// A saved address the person picked from their Toden address book instead
  /// of entering one: the one-time grant and the address they chose. Sent
  /// INSTEAD of [address].
  final AddressBookReuse? addressBookReuse;

  /// The bank account step's account (config/bank_account.dart): in a
  /// country the workflow offers, at a bank from GET /bank-account/banks.
  /// Sent only when the flow asked and the person entered one.
  final Map<String, dynamic>? bankAccount;

  /// Device Intelligence toggle — when false the server skips analysis + charge.
  final bool? deviceIntelligence;

  /// Contact-verification proof tokens (email/phone OTP).
  final VerifyContact? contact;

  /// eMRTD chip data (base64 DG1 + optional SOD). Dropped by the server for
  /// non-chip IDs; the SDK also only sends it for chip-capable selected IDs.
  final VerifyNfc? nfc;

  /// A mocked chip read (Sandbox, or Development with a test result picked:
  /// config/test_result.dart `chipReadMocked`), sent as `chip: {simulated:
  /// true}` in place of [nfc]. Core refuses it anywhere else.
  final bool chipSimulated;

  /// KYB registry block — present for business submissions (`idType` then
  /// carries the product key).
  final VerifyBusiness? business;

  /// `'business'` for KYB submissions (omitted for individual). The server
  /// derives the real subject type from the workflow; this is additive.
  final String? subjectType;

  /// The tester's "Test result" pick (`approved`, `review`, `declined`), sent
  /// only while the card is shown (config/test_result.dart). Null leaves the
  /// key out: the real result.
  final String? testOutcome;
  final VerifyMetadata metadata;

  const VerifyRequest({
    required this.country,
    required this.idType,
    this.idNumber,
    this.sessionId,
    this.workflowId,
    this.livenessMode,
    this.userId,
    this.userData,
    this.mediaIds,
    this.questionnaire,
    this.proofOfAddressType,
    this.proofOfAddressCountry,
    this.supportingDocuments,
    this.address,
    this.addressBookReuse,
    this.bankAccount,
    this.deviceIntelligence,
    this.contact,
    this.nfc,
    this.chipSimulated = false,
    this.idChecks,
    this.business,
    this.subjectType,
    this.testOutcome,
    required this.metadata,
  });

  Map<String, dynamic> toJson() => {
        'country': country,
        'idType': idType,
        if (idNumber != null) 'idNumber': idNumber,
        if (idChecks != null && idChecks!.isNotEmpty) 'idChecks': idChecks,
        if (sessionId != null) 'sessionId': sessionId,
        if (workflowId != null) 'workflowId': workflowId,
        if (livenessMode != null) 'livenessMode': livenessMode,
        if (userId != null) 'userId': userId,
        if (userData != null) 'userData': userData!.toJson(),
        if (mediaIds != null && !mediaIds!.isEmpty) 'mediaIds': mediaIds!.toJson(),
        if (questionnaire != null && questionnaire!.isNotEmpty)
          'questionnaire': questionnaire,
        if (proofOfAddressType != null)
          'proofOfAddressType': proofOfAddressType,
        if (proofOfAddressCountry != null)
          'proofOfAddressCountry': proofOfAddressCountry,
        if (supportingDocuments != null && supportingDocuments!.isNotEmpty)
          'supportingDocuments': supportingDocuments,
        if (address != null && address!.isNotEmpty) 'address': address,
        if (addressBookReuse != null) 'addressBookReuse': addressBookReuse!.toWire(),
        if (bankAccount != null) 'bankAccount': bankAccount,
        if (deviceIntelligence != null)
          'deviceIntelligence': deviceIntelligence,
        if (contact != null && !contact!.isEmpty) 'contact': contact!.toJson(),
        if (nfc != null) 'nfc': nfc!.toJson(),
        if (chipSimulated) 'chip': {'simulated': true},
        if (business != null) 'business': business!.toJson(),
        if (subjectType != null) 'subjectType': subjectType,
        if (testOutcome != null) 'testOutcome': testOutcome,
        'metadata': metadata.toJson(),
      };
}

/// One key person the server minted an invite link for (KYB submissions where
/// a role resolves to full KYC).
/// One person a submitted KYB application is still waiting on.
///
/// The SERVER's view, not the applicant's: registry discovery runs AFTER
/// submission and can add directors the applicant never listed, so the invite
/// links returned at submit are only ever a first draft.
class AwaitingPerson {
  final String id;
  final String name;
  final String role;
  final double? ownershipPct;

  /// ISO-2, or null when the register gave free text no flag matches.
  final String? country;

  /// One of `verified` | `failed` | `submitted` | `pending` | `not_needed`.
  final String status;

  /// Null once their check is done, or when they never needed one.
  final String? inviteUrl;
  final bool isApplicant;

  /// A company completes a KYB application, not a KYC — the list labels it so.
  final bool isCorporate;

  /// Added from the company's own documents, not listed by the applicant.
  final bool foundInDocuments;

  const AwaitingPerson({
    required this.id,
    required this.name,
    required this.role,
    this.ownershipPct,
    this.country,
    required this.status,
    this.inviteUrl,
    this.isApplicant = false,
    this.isCorporate = false,
    this.foundInDocuments = false,
  });

  /// Still owes a check — drives whether the list keeps refreshing.
  bool get stillOwes =>
      status == 'pending' || status == 'submitted' || status == 'failed';

  factory AwaitingPerson.fromJson(Map<String, dynamic> json) => AwaitingPerson(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        role: json['role'] as String? ?? '',
        ownershipPct: (json['ownershipPct'] as num?)?.toDouble(),
        country: json['country'] as String?,
        status: json['status'] as String? ?? 'pending',
        inviteUrl: json['inviteUrl'] as String?,
        isApplicant: json['isApplicant'] as bool? ?? false,
        isCorporate: json['isCorporate'] as bool? ?? false,
        foundInDocuments: json['foundInDocuments'] as bool? ?? false,
      );
}

/// The completed-session summary: who the application is waiting on, and
/// whether the server has finished reconciling that list.
class SessionSummaryResponse {
  /// False while registry discovery is still reconciling the people list. A
  /// list rendered before it settles is one director short, permanently.
  final bool keyPeopleSettled;
  final List<AwaitingPerson> keyPeople;

  /// Shareholders from the register are still on their way: they join
  /// [keyPeople], with invite links, when they arrive. False when absent.
  final bool keyPeopleOwnershipPending;

  const SessionSummaryResponse({
    required this.keyPeopleSettled,
    required this.keyPeople,
    this.keyPeopleOwnershipPending = false,
  });

  factory SessionSummaryResponse.fromJson(Map<String, dynamic> json) =>
      SessionSummaryResponse(
        // Absent means an older server that never reconciled — treat as settled
        // rather than spinning forever on a field it will never send.
        keyPeopleSettled: json['keyPeopleSettled'] as bool? ?? true,
        keyPeopleOwnershipPending: summaryOwnershipPending(json),
        keyPeople: ((json['keyPeople'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => AwaitingPerson.fromJson(e.cast<String, dynamic>()))
            .toList(growable: false),
      );
}

class KeyPersonInvite {
  final String keyPersonId;
  final String name;
  final String inviteUrl;

  const KeyPersonInvite({
    required this.keyPersonId,
    required this.name,
    required this.inviteUrl,
  });

  factory KeyPersonInvite.fromJson(Map<String, dynamic> json) =>
      KeyPersonInvite(
        keyPersonId: (json['keyPersonId'] ?? '').toString(),
        name: (json['name'] ?? '').toString(),
        inviteUrl: (json['inviteUrl'] ?? '').toString(),
      );
}

/// `POST /session/start` — mint (or resume) an attempt session.
class SessionStartResponse {
  final String sessionId;
  final bool resumed;

  /// Where the user got to, when resuming: `{ step, mediaIds, data }` — the
  /// snapshot progressFromState wrote, replayed by session_restore.dart.
  /// Media references are already pruned server-side of anything expired.
  final Map<String, dynamic>? progress;

  /// The session's own hosted web page. After a KYB submission it is the
  /// rehydrated success screen with every key person's invite link — the
  /// applicant's way back to those links once the app closes.
  final String? url;

  /// A KYB application whose business half already committed and whose
  /// applicant has not verified yet: the applicant KeyPerson, the parent
  /// business verification, and its request id, which the business submission
  /// replays (config/resumed_application.dart).
  final String? applicantKeyPersonId;
  final String? parentVerificationId;
  final String? parentRequestId;

  /// The config the session is pinned to, shaped like `config` from
  /// GET /workflows/:id. Core judges the submission by THIS config, not by the
  /// latest published version, so a resumed session whose workflow was
  /// republished since must run it (config/pinned_workflow.dart).
  final Map<String, dynamic>? configSnapshot;

  /// The published workflow version [configSnapshot] is. Null for a
  /// prop-configured mount or a session older than the field.
  final int? workflowVersion;

  /// The applicant workflow Core resolved from the pinned config (KYB with
  /// applicant verification). Null when the pinned config maps none.
  final ApplicantWorkflow? applicantWorkflow;

  const SessionStartResponse({
    required this.sessionId,
    required this.resumed,
    this.progress,
    this.url,
    this.applicantKeyPersonId,
    this.parentVerificationId,
    this.parentRequestId,
    this.configSnapshot,
    this.workflowVersion,
    this.applicantWorkflow,
  });

  factory SessionStartResponse.fromJson(Map<String, dynamic> json) =>
      SessionStartResponse(
        sessionId: json['sessionId'] as String,
        resumed: json['resumed'] == true,
        progress: (json['progress'] as Map?)?.cast<String, dynamic>(),
        url: json['url'] as String?,
        applicantKeyPersonId: json['applicantKeyPersonId'] as String?,
        parentVerificationId: json['parentVerificationId'] as String?,
        parentRequestId: json['parentRequestId'] as String?,
        configSnapshot: json['configSnapshot'] is Map
            ? (json['configSnapshot'] as Map).cast<String, dynamic>()
            : null,
        workflowVersion: json['workflowVersion'] is num
            ? (json['workflowVersion'] as num).toInt()
            : null,
        applicantWorkflow: json['applicantWorkflow'] is Map
            ? ApplicantWorkflow.fromJson(
                (json['applicantWorkflow'] as Map).cast<String, dynamic>())
            : null,
      );
}

class VerifyResponse {
  final String verificationId;
  final String status; // Always 'pending' immediately after submission

  /// KYB with applicant verification: the KeyPerson row the server created for
  /// the applicant. The applicant's OWN individual submission carries this as
  /// `metadata.userId` — the link back to the application.
  final String? applicantKeyPersonId;

  /// Invite links minted for full-KYC key people (empty when none).
  final List<KeyPersonInvite> keyPeopleInvites;

  /// Only when the submission captured an address. Sent with presence reports.
  final String? presenceToken;

  const VerifyResponse({
    required this.verificationId,
    required this.status,
    this.applicantKeyPersonId,
    this.keyPeopleInvites = const [],
    this.presenceToken,
  });

  factory VerifyResponse.fromJson(Map<String, dynamic> json) {
    final invites = json['keyPeopleInvites'];
    return VerifyResponse(
      verificationId: json['verificationId'] as String,
      status: json['status'] as String,
      applicantKeyPersonId: json['applicantKeyPersonId'] as String?,
      keyPeopleInvites: invites is List
          ? invites
              .whereType<Map>()
              .map((e) => KeyPersonInvite.fromJson(e.cast<String, dynamic>()))
              .toList(growable: false)
          : const [],
      presenceToken: json['presenceToken'] as String?,
    );
  }
}

// ─── Contact verification (email / phone OTP) ────────────────────────────────

/// Response from `POST /api/v1/contact/send`.
class ContactSendResponse {
  final String challengeId;
  final String? expiresAt;
  final String? deliveryChannel;

  /// The length of the code actually sent. Older servers leave it out.
  final int? codeLength;

  const ContactSendResponse({
    required this.challengeId,
    this.expiresAt,
    this.deliveryChannel,
    this.codeLength,
  });

  factory ContactSendResponse.fromJson(Map<String, dynamic> json) =>
      ContactSendResponse(
        challengeId: json['challengeId'] as String,
        expiresAt: json['expiresAt'] as String?,
        deliveryChannel: json['deliveryChannel'] as String?,
        codeLength: json['codeLength'] is int ? json['codeLength'] as int : null,
      );
}

/// Response from `POST /api/v1/contact/check` — the single-use proof token.
class ContactCheckResponse {
  final bool verified;
  final String token;

  const ContactCheckResponse({required this.verified, required this.token});

  factory ContactCheckResponse.fromJson(Map<String, dynamic> json) =>
      ContactCheckResponse(
        verified: json['verified'] as bool? ?? false,
        token: json['token'] as String? ?? '',
      );
}

/// Contact-verification proof tokens attached to the verify body under
/// `contact`. Single-use; the server validates + claims them.
class VerifyContact {
  final String? emailToken;
  final String? phoneToken;

  const VerifyContact({this.emailToken, this.phoneToken});

  bool get isEmpty => emailToken == null && phoneToken == null;

  Map<String, dynamic> toJson() => {
        if (emailToken != null) 'emailToken': emailToken,
        if (phoneToken != null) 'phoneToken': phoneToken,
      };
}

// ─── Status ──────────────────────────────────────────────────────────────────

class StatusUserData {
  final String? firstName;
  final String? lastName;
  final String? middleName;
  final String? dateOfBirth;
  final String? gender;

  const StatusUserData({
    this.firstName,
    this.lastName,
    this.middleName,
    this.dateOfBirth,
    this.gender,
  });

  factory StatusUserData.fromJson(Map<String, dynamic> json) => StatusUserData(
        firstName: json['firstName'] as String?,
        lastName: json['lastName'] as String?,
        middleName: json['middleName'] as String?,
        dateOfBirth: json['dateOfBirth'] as String?,
        gender: json['gender'] as String?,
      );
}

class StatusFacialMatch {
  final bool match;
  final double? confidence;

  const StatusFacialMatch({required this.match, this.confidence});

  factory StatusFacialMatch.fromJson(Map<String, dynamic> json) =>
      StatusFacialMatch(
        match: json['match'] as bool,
        confidence: (json['confidence'] as num?)?.toDouble(),
      );
}

class StatusResult {
  final String? idNumberMasked;
  final StatusUserData? userData;
  final StatusFacialMatch? facialMatch;

  const StatusResult({this.idNumberMasked, this.userData, this.facialMatch});

  factory StatusResult.fromJson(Map<String, dynamic> json) => StatusResult(
        idNumberMasked: json['idNumberMasked'] as String?,
        userData: json['userData'] != null
            ? StatusUserData.fromJson(json['userData'] as Map<String, dynamic>)
            : null,
        facialMatch: json['facialMatch'] != null
            ? StatusFacialMatch.fromJson(
                json['facialMatch'] as Map<String, dynamic>)
            : null,
      );
}

class StatusResponse {
  final String verificationId;

  /// The one status vocabulary: 'not_started' | 'in_progress' | 'processing' |
  /// 'in_review' | 'awaiting_resubmission' | 'approved' | 'declined' |
  /// 'abandoned' | 'expired' | 'error'.
  ///
  /// What HAPPENED. [checkStatus] beside it is what the checks found, and the
  /// two differ when a person overrode the automated result: 'approved' with a
  /// checkStatus of 'failed' means somebody accepted the applicant despite a
  /// failed check, and [reason] says what they accepted them despite.
  final String status;

  /// What the CHECKS found: 'pending' | 'verified' | 'failed' | 'not_found' |
  /// 'error'. Never moves once they finish, whatever anybody decides after.
  final String? checkStatus;
  final String? reason;

  /// The stable machine token beside [reason] (e.g. `biometric_auth_failed`),
  /// null on success.
  final String? reasonCode;
  final StatusResult? result;
  final DateTime createdAt;
  final DateTime? completedAt;

  const StatusResponse({
    required this.verificationId,
    required this.status,
    this.checkStatus,
    this.reason,
    this.reasonCode,
    this.result,
    required this.createdAt,
    this.completedAt,
  });

  /// Still running the checks.
  ///
  /// Compares against 'processing', which is what the server now calls this
  /// state. It said 'pending' before the status vocabulary merged, and leaving
  /// the old value here would have made every verification look instantly
  /// finished the moment it was submitted.
  bool get isPending => status == 'processing';

  /// The checks have finished. A verification a workflow routed to a person
  /// ('in_review') counts as complete here: the checks ARE done, and an SDK
  /// must not sit polling for however long a human takes to answer.
  bool get isComplete => !isPending;

  factory StatusResponse.fromJson(Map<String, dynamic> json) => StatusResponse(
        verificationId: json['verificationId'] as String,
        status: json['status'] as String,
        checkStatus: json['checkStatus'] as String?,
        reason: json['reason'] as String?,
        reasonCode: json['reasonCode'] as String?,
        result: json['result'] != null
            ? StatusResult.fromJson(json['result'] as Map<String, dynamic>)
            : null,
        createdAt: DateTime.parse(json['createdAt'] as String),
        completedAt: json['completedAt'] != null
            ? DateTime.parse(json['completedAt'] as String)
            : null,
      );
}

// ─── Config (ID-type access + per-ID feature flags) ─────────────────────────

/// Per-ID feature toggles returned by /api/v1/config. Mirrors the server's
/// `resolveFeatureAccess` output after global kill-switch + per-ID override
/// + org-wide default precedence.
class SdkIdTypeFeatures {
  final bool documentVerification;
  final bool livenessCheck;
  final bool govDbCheck;

  const SdkIdTypeFeatures({
    required this.documentVerification,
    required this.livenessCheck,
    required this.govDbCheck,
  });

  factory SdkIdTypeFeatures.fromJson(Map<String, dynamic> json) =>
      SdkIdTypeFeatures(
        documentVerification: json['documentVerification'] as bool? ?? true,
        livenessCheck: json['livenessCheck'] as bool? ?? true,
        govDbCheck: json['govDbCheck'] as bool? ?? true,
      );
}

class SdkConfigIdType {
  final String country;
  final String idType;
  final SdkIdTypeFeatures features;

  /// Display metadata for pairs the SDK has no curated definition for (Global
  /// Documents). All nullable — older servers omit them and the resolver falls
  /// back to a humanized label + document-capture default. See
  /// [resolveIdTypeDefinition].
  final String? label;
  final bool? requiresDocumentCapture;

  /// Raw scan-sides token from the server (`front_only` / `front_and_back`),
  /// parsed by [parseScanSides] in the resolver.
  final String? scanSides;

  /// Whether the document carries an eMRTD chip (intrinsic per-ID capability,
  /// catalogue-driven — not org-gated). Lets the SDK know when to offer the NFC
  /// chip step.
  final bool? supportsNfc;

  const SdkConfigIdType({
    required this.country,
    required this.idType,
    required this.features,
    this.label,
    this.requiresDocumentCapture,
    this.scanSides,
    this.supportsNfc,
  });

  factory SdkConfigIdType.fromJson(Map<String, dynamic> json) =>
      SdkConfigIdType(
        country: json['country'] as String,
        idType: json['idType'] as String,
        features: SdkIdTypeFeatures.fromJson(
          (json['features'] as Map?)?.cast<String, dynamic>() ?? const {},
        ),
        label: json['label'] as String?,
        requiresDocumentCapture: json['requiresDocumentCapture'] as bool?,
        scanSides: json['scanSides'] as String?,
        supportsNfc: json['supportsNfc'] as bool?,
      );
}

class SdkConfigResponse {
  /// Server environment derived from the API key — 'SANDBOX' or 'PRODUCTION'.
  final String environment;
  final List<SdkConfigIdType> idTypes;

  /// Org branding (logo, name, color). May be null on older servers.
  final SdkConfigBranding? branding;

  /// The visitor's country, resolved from their IP.
  ///
  /// A GUESS and only ever a DEFAULT — nothing branches on it and it never
  /// reaches a verification. Deliberately not evidence: device intelligence
  /// carries the same lookup as a RISK signal, and the two must not be confused.
  final String? geoCountry;

  /// Whether the platform's forward address search is available at all. The
  /// address flow offers its search step only when it is.
  final bool addressSearch;

  /// Which search backend answers: `autocomplete` (Places, as-you-type) or
  /// `basic` (explicit submit). Absent when [addressSearch] is false. The two
  /// are chosen by this flag, never by trying one and falling back.
  final String? addressSearchMode;

  /// The framed Google-map picker page (our hosted /embed/map plus a signed
  /// APP grant), for a WebView. Null when the platform holds no Maps key —
  /// the built-in OSM picker is the fallback every map failure degrades to.
  /// `googleMapsBrowserKey` is deliberately still NOT parsed: the key is the
  /// hosted page's alone, and Street View entrance framing does not exist here.
  final String? mapsFrameUrl;

  /// `deviceAttestation.playIntegrityCloudProjectNumber`: the Google Cloud
  /// project Play Integrity tokens are requested for. Null skips it.
  final String? playIntegrityCloudProjectNumber;

  /// The Toden address book on this organisation: `save` offers the box that
  /// saves the confirmed address to the person's own book, `reuse` the step
  /// that lets them pick one they saved before. Null on an older server.
  final AddressBookSwitches? addressBook;

  /// Whether the platform runs the camera colour check on this organisation.
  /// Core serves `cameraColourCheck: false` only when it is off; absent (or
  /// true) is on (liveness/camera_colour_switch.dart).
  final bool cameraColourCheck;

  /// Whether Core offers the tester's "Test result" card
  /// (config/test_result.dart): `testResultPicker: true` only.
  final bool testResultPicker;

  const SdkConfigResponse({
    required this.environment,
    required this.idTypes,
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

  factory SdkConfigResponse.fromJson(Map<String, dynamic> json) =>
      SdkConfigResponse(
        environment: json['environment'] as String? ?? 'SANDBOX',
        idTypes: ((json['idTypes'] as List?) ?? const [])
            .cast<Map<String, dynamic>>()
            .map(SdkConfigIdType.fromJson)
            .toList(growable: false),
        branding: json['branding'] != null
            ? SdkConfigBranding.fromJson(
                (json['branding'] as Map).cast<String, dynamic>())
            : null,
        geoCountry: json['geoCountry'] as String?,
        addressSearch: json['addressSearch'] == true,
        addressSearchMode: json['addressSearchMode'] as String?,
        mapsFrameUrl: json['mapsFrameUrl'] as String?,
        playIntegrityCloudProjectNumber: playIntegrityProjectOf(json),
        addressBook: AddressBookSwitches.fromJson(json['addressBook']),
        cameraColourCheck: cameraColourCheckServed(json['cameraColourCheck']),
        testResultPicker: testResultPickerServed(json['testResultPicker']),
      );
}

// ─── Workflow resolution (GET /api/v1/workflows/:id) ────────────────────────

/// The template config carried by a resolved workflow. Only the keys the
/// Flutter SDK currently supports are parsed into typed fields; the full
/// untouched payload is kept in [raw] so later workstreams (country-select,
/// questionnaire, proof of address, NFC, liveness modes, device intelligence)
/// can read their keys as they land — no server round-trip changes.
class WorkflowFlowConfig {
  final String? subjectType;
  final String? country;
  final List<String>? idTypes;
  final bool? enableSelfie;
  final bool? enableDocumentCapture;
  final bool? allowDocumentUpload;
  final bool? allowDocumentScan;
  final bool? enableLiveness;
  final bool? showThemeToggle;
  /// Raw wire value; parsed by VerificationProgressStyle.fromJson at merge time.
  final String? progressStyle;
  final bool? disableClose;
  final Map<String, dynamic>? appearance;
  final Map<String, dynamic>? consent;
  final Map<String, dynamic>? success;

  /// `bool` or `{ enabled, language, voice }` — parsed by [VoiceGuidanceConfig.fromDynamic].
  final Object? voiceGuidance;
  final Map<String, dynamic> raw;

  const WorkflowFlowConfig({
    this.subjectType,
    this.country,
    this.idTypes,
    this.enableSelfie,
    this.enableDocumentCapture,
    this.allowDocumentUpload,
    this.allowDocumentScan,
    this.enableLiveness,
    this.showThemeToggle,
    this.progressStyle,
    this.disableClose,
    this.appearance,
    this.consent,
    this.success,
    this.voiceGuidance,
    this.raw = const {},
  });

  factory WorkflowFlowConfig.fromJson(Map<String, dynamic> json) =>
      WorkflowFlowConfig(
        subjectType: json['subjectType'] as String?,
        country: json['country'] as String?,
        idTypes: (json['idTypes'] as List?)
            ?.map((e) => e as String)
            .toList(growable: false),
        enableSelfie: json['enableSelfie'] as bool?,
        enableDocumentCapture: json['enableDocumentCapture'] as bool?,
        allowDocumentUpload: json['allowDocumentUpload'] as bool?,
        allowDocumentScan: json['allowDocumentScan'] as bool?,
        enableLiveness: json['enableLiveness'] as bool?,
        showThemeToggle: json['showThemeToggle'] as bool?,
        progressStyle: json['progressStyle'] as String?,
        disableClose: json['disableClose'] as bool?,
        appearance: (json['appearance'] as Map?)?.cast<String, dynamic>(),
        consent: (json['consent'] as Map?)?.cast<String, dynamic>(),
        success: (json['success'] as Map?)?.cast<String, dynamic>(),
        voiceGuidance: json['voiceGuidance'],
        raw: json,
      );
}

/// Response from `GET /api/v1/workflows/:id` — one round trip hydrates the SDK
/// (config + granted idTypes + branding), so `/config` is skipped.
class WorkflowResolution {
  final String flowId;
  final String flowName;
  final int flowVersion;
  final WorkflowFlowConfig config;
  final String environment;
  final List<SdkConfigIdType> idTypes;
  final SdkConfigBranding? branding;

  /// KYB only: the mapped applicant workflow (business.applicant.workflowId),
  /// resolved server-side. Null when absent or dangling.
  final ApplicantWorkflow? applicantWorkflow;

  /// The same address-capability facts `/api/v1/config` serves, mirrored on
  /// the workflow resolution BECAUSE a workflow mount skips `/config`: without
  /// them a workflow embed silently lost the search step, the framed Google
  /// map, the Street View framer and the geo default while a prop-configured
  /// mount kept all four (the React Native gate had them; this one did not,
  /// user report 2026-09-08). A field added to `/config` that a mount needs
  /// must be added here too.
  final String? geoCountry;
  final bool addressSearch;
  final String? addressSearchMode;
  final String? mapsFrameUrl;
  final String? playIntegrityCloudProjectNumber;
  final AddressBookSwitches? addressBook;

  /// Whether the platform runs the camera colour check on this organisation
  /// (liveness/camera_colour_switch.dart): off when the workflow's config, or
  /// the mapped applicant workflow's, serves `cameraColourCheck: false`. Read
  /// here, never merged into the VerificationConfig a host shapes.
  final bool cameraColourCheck;

  /// Whether Core offers the tester's "Test result" card: served beside the
  /// config or inside it (config/test_result.dart).
  final bool testResultPicker;

  const WorkflowResolution({
    required this.flowId,
    required this.flowName,
    required this.flowVersion,
    required this.config,
    required this.environment,
    required this.idTypes,
    this.branding,
    this.applicantWorkflow,
    this.geoCountry,
    this.addressSearch = false,
    this.addressSearchMode,
    this.mapsFrameUrl,
    this.playIntegrityCloudProjectNumber,
    this.addressBook,
    this.cameraColourCheck = true,
    this.testResultPicker = false,
  });

  factory WorkflowResolution.fromJson(Map<String, dynamic> json) {
    // Core serves `{ id, name, version }` under `workflow`. Reading `flow`
    // alone left the version at 0 on every mount, so a resumed session could
    // never tell its pinned version from the one just fetched. `flow` is kept
    // as a fallback for any server that still sends it.
    final flow = ((json['workflow'] ?? json['flow']) as Map?)?.cast<String, dynamic>() ?? const {};
    final config = (json['config'] as Map?)?.cast<String, dynamic>() ?? const {};
    final applicant = json['applicantWorkflow'] is Map
        ? ApplicantWorkflow.fromJson(
            (json['applicantWorkflow'] as Map).cast<String, dynamic>())
        : null;
    return WorkflowResolution(
      flowId: flow['id'] as String? ?? '',
      flowName: flow['name'] as String? ?? '',
      flowVersion: (flow['version'] as num?)?.toInt() ?? 0,
      config: WorkflowFlowConfig.fromJson(config),
      environment: json['environment'] as String? ?? 'SANDBOX',
      idTypes: ((json['idTypes'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(SdkConfigIdType.fromJson)
          .toList(growable: false),
      branding: json['branding'] != null
          ? SdkConfigBranding.fromJson(
              (json['branding'] as Map).cast<String, dynamic>())
          : null,
      applicantWorkflow: applicant,
      geoCountry: json['geoCountry'] as String?,
      addressSearch: json['addressSearch'] == true,
      addressSearchMode: json['addressSearchMode'] as String?,
      mapsFrameUrl: json['mapsFrameUrl'] as String?,
      playIntegrityCloudProjectNumber: playIntegrityProjectOf(json),
      // Already narrowed by the workflow server-side (off when it turned reuse
      // off or runs always-on presence monitoring).
      addressBook: AddressBookSwitches.fromJson(json['addressBook']),
      cameraColourCheck: cameraColourCheckServed(config['cameraColourCheck']) &&
          cameraColourCheckServed(applicant?.config['cameraColourCheck']),
      testResultPicker: testResultPickerServed(json['testResultPicker']) ||
          testResultPickerServed(config['testResultPicker']),
    );
  }
}

/// A KYB workflow's mapped APPLICANT workflow (business.applicant.workflowId):
/// the individual workflow whose capture template overlays the applicant's own
/// KYC leg, and whose id is stamped on that submission.
class ApplicantWorkflow {
  final String id;
  final String name;
  final int version;
  /// The mapped workflow's published config, untouched — the overlay reads
  /// only the capture-leg keys it knows.
  final Map<String, dynamic> config;

  const ApplicantWorkflow({
    required this.id,
    required this.name,
    required this.version,
    required this.config,
  });

  factory ApplicantWorkflow.fromJson(Map<String, dynamic> json) =>
      ApplicantWorkflow(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        version: (json['version'] as num?)?.toInt() ?? 0,
        config: (json['config'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
}

// ─── Health ───────────────────────────────────────────────────────────────────

class HealthResponse {
  final String status;
  const HealthResponse({required this.status});

  bool get isOk => status == 'ok';

  factory HealthResponse.fromJson(Map<String, dynamic> json) =>
      HealthResponse(status: json['status'] as String);
}

// ─── API service ─────────────────────────────────────────────────────────────

class VerificationApiService {
  final Dio _dio;

  /// Resolved base URL the SDK talks to (see `resolveBaseUrl`).
  final String baseUrl;
  final String apiKey;

  /// The per-install device id for the upload header, or null to send none.
  /// Supplied only while Device Intelligence is on (fingerprint_payload.dart).
  final Future<String?> Function()? deviceId;

  /// The attempt session every upload names, so the server can count a
  /// document's uploads in one attempt and pair an upload with the capture
  /// check run on it. Read at upload time, because the service is built
  /// before the session starts; settable so the notifier can bind a service
  /// the host provided. Null, empty or over [kUploadSessionMax] sends none.
  String? Function()? uploadSession;

  /// The flow's texts, for the SDK's own words on a failed request (a timeout,
  /// no connection). Settable, like [uploadSession], so the notifier can bind
  /// a service the host provided.
  TextFn text;

  /// Told the media id and SHA-256 of every document upload this SDK's own
  /// camera took ([UploadCapture.camera]), so the submission can sign it
  /// (liveness/signed_capture.dart). Never a picked file or a Sandbox sample.
  /// Settable, like [uploadSession], so the notifier can bind a service the
  /// host provided.
  void Function(String mediaId, String sha256)? onCameraUpload;

  VerificationApiService({
    required this.baseUrl,
    required this.apiKey,
    this.deviceId,
    this.uploadSession,
    this.text = defaultText,
    this.onCameraUpload,
    @visibleForTesting HttpClientAdapter? httpClientAdapter,
  }) : _dio = Dio(BaseOptions(
          baseUrl: baseUrl,
          headers: {
            'Authorization': 'Bearer $apiKey',
            'X-SDK-Version': kSdkVersion,
          },
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
        )) {
    if (httpClientAdapter != null) _dio.httpClientAdapter = httpClientAdapter;
  }

  /// The upload header's value: the id, or null when there is none, it cannot
  /// be read, or it is longer than the server accepts.
  Future<String?> _uploadDeviceId() async {
    try {
      final id = (await deviceId?.call())?.trim();
      if (id == null || id.isEmpty || id.length > kDeviceIdHeaderMax) return null;
      return id;
    } catch (_) {
      return null;
    }
  }

  /// The upload form's `sessionId`, or null when there is none, it cannot be
  /// read, or it is longer than the server accepts.
  String? _uploadSessionId() {
    try {
      final id = uploadSession?.call();
      if (id == null || id.isEmpty || id.length > kUploadSessionMax) return null;
      return id;
    } catch (_) {
      return null;
    }
  }

  // ── Upload — store a media file during capture ────────────────────────────
  //
  // Single multipart/form-data request to POST /api/v1/upload. The bytes go to
  // our server, which stores them in R2 and returns { mediaId } — referenced
  // later in the verify request.
  // [type] must be one of MediaType.* (document_front | document_back | selfie | *_video).
  // [capture] says whether a document was taken by the SDK's own camera or
  // picked from a file; only documents send it. Each live capture also names
  // the camera last opened for its kind of capture (config/capture_cameras.dart),
  // never a file or a sample. No new parameter: this class is public, and an
  // integrator's override of upload must keep compiling.

  Future<String> upload(
    Uint8List bytes,
    String mimeType,
    String type, {
    UploadCapture? capture,
  }) async {
    // A Sandbox sample (config/sample_documents.dart): nothing is sent, the
    // server stores its own copy and answers the mediaId.
    final sampleId = sampleIdOfBytes(bytes);
    if (sampleId != null) return uploadSample(sampleId, type);
    try {
      final ext = switch (mimeType) {
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
        'video/webm' => 'webm',
        'video/mp4' => 'mp4',
        'application/pdf' => 'pdf',
        _ => 'bin',
      };
      final form = FormData.fromMap({
        'type': type,
        'file': MultipartFile.fromBytes(
          bytes,
          filename: '$type.$ext',
          contentType: DioMediaType.parse(mimeType),
        ),
      });
      // Camera or file, shown on the result. A server that predates it ignores it.
      if (capture != null) {
        form.fields.add(MapEntry('capture', capture.wireValue));
      }
      // Which camera took it (config/capture_cameras.dart), only for a live capture.
      final cameraName = uploadCamera(type, capture: capture);
      if (cameraName != null) form.fields.add(MapEntry('camera', cameraName));
      // The original's own details (services/file_metadata): best effort,
      // bounded, never a reason to fail the upload. An older server ignores it.
      final details = await uploadFileMetadata(bytes, mimeType, type, capture);
      if (details != null) form.fields.add(MapEntry('fileMetadata', jsonEncode(details)));
      // The attempt session, so the server can count a document's retries.
      final sessionId = _uploadSessionId();
      if (sessionId != null) form.fields.add(MapEntry('sessionId', sessionId));

      final uploadDeviceId = await _uploadDeviceId();
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/upload',
        data: form,
        options: Options(
          contentType: 'multipart/form-data',
          headers: {
            if (uploadDeviceId != null) kDeviceIdHeader: uploadDeviceId,
          },
          // Multipart uploads can take longer than the default 30s.
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );

      final mediaId = UploadResponse.fromJson(res.data!).mediaId;
      if (capture == UploadCapture.camera) _reportCameraUpload(mediaId, bytes);
      return mediaId;
    } on DioException catch (e) {
      final detail = uploadDetail(type);
      if (detail != null) recordJourneyEvent('upload_failed', detail: detail);
      throw _mapDioError(e, fallbackError: 'upload_failed');
    }
  }

  /// Hands [onCameraUpload] the hash of the very bytes the request carried.
  /// Best-effort: a listener that fails costs the signature, never the upload.
  void _reportCameraUpload(String mediaId, Uint8List bytes) {
    final listener = onCameraUpload;
    if (listener == null) return;
    try {
      listener(mediaId, uploadSha256(bytes));
    } catch (_) {
      // Unsigned, not failed.
    }
  }

  // ── Signature drawn on screen ─────────────────────────────────────────────
  //
  // The server draws the image from the strokes and stores it as a supporting
  // document; returns its mediaId, exactly as [upload] does.
  Future<String> uploadSignature(SignatureDrawing drawing) async {
    try {
      final uploadDeviceId = await _uploadDeviceId();
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/upload/signature',
        data: drawing.toJson(),
        options: Options(
          contentType: 'application/json',
          headers: {
            if (uploadDeviceId != null) kDeviceIdHeader: uploadDeviceId,
          },
        ),
      );
      return UploadResponse.fromJson(res.data!).mediaId;
    } on DioException catch (e) {
      throw _mapDioError(e, fallbackError: 'signature_not_saved');
    }
  }

  // ── Document capture check — can the server read this side? ──────────────
  //
  // Runs an uploaded document side through the detectors the server later
  // decides with (a face on the printed photo, a readable barcode), so the
  // applicant can retake a photo now rather than be declined later.
  //
  // Best-effort by contract: any error, any non-200 and anything slower than
  // [_kCaptureCheckTimeout] returns null, which the flow reads as "no problem".
  // The check can ask for a retake; it can never block or fail the flow.
  //
  // 15 seconds since 2026-12-01: when the local scanner cannot settle the
  // country, Core reads the whole document with a model (up to ~9s, its own
  // window is 12s), and keeps that reading for the verification to reuse.

  static const Duration _kCaptureCheckTimeout = Duration(seconds: 15);

  /// The document check's own wait: 20 s since 2026-12-01, when a whole read
  /// answering at 13.2 s on a slow link arrived after a 15 s wait had given
  /// up and a passport from another country went through. A passport is
  /// usually answered from its zone in ~4 s.
  static const Duration _kDocumentCheckTimeout = Duration(seconds: 20);

  /// Whether the face comparison can read the selfie just uploaded
  /// (config/selfie_capture_check.dart). Best-effort like the document
  /// check: any error, any non-200 or anything slower than the timeout
  /// returns null, which asks nothing.
  Future<SelfieCaptureCheckResult?> checkSelfieCapture({
    required String mediaId,
    String? sessionId,
  }) async {
    try {
      final response = await _dio
          .post<Map<String, dynamic>>(
            '/api/v1/selfie-capture/check',
            data: {
              'mediaId': mediaId,
              if (sessionId != null) 'sessionId': sessionId,
            },
            options: Options(
              contentType: 'application/json',
              sendTimeout: _kCaptureCheckTimeout,
              receiveTimeout: _kCaptureCheckTimeout,
            ),
          )
          .timeout(_kCaptureCheckTimeout);
      final data = response.data;
      if (response.statusCode != 200 || data == null) return null;
      return SelfieCaptureCheckResult.fromJson(data);
    } catch (_) {
      return null;
    }
  }

  Future<DocumentCaptureCheckResult?> checkDocumentCapture({
    required String mediaId,
    required String side,
    required String country,
    required String idType,
    String? workflowId,
    String? sessionId,
    String? frontMediaId,
  }) async {
    final cancel = CancelToken();
    try {
      final response = await _dio
          .post<Map<String, dynamic>>(
            '/api/v1/document-capture/check',
            data: {
              'mediaId': mediaId,
              'side': side,
              'country': country,
              'idType': idType,
              if (workflowId != null) 'workflowId': workflowId,
              if (sessionId != null) 'sessionId': sessionId,
              // The back's check reads both sides together, as the
              // verification will, so the reading it keeps can be reused.
              if (frontMediaId != null) 'frontMediaId': frontMediaId,
            },
            cancelToken: cancel,
            options: Options(
              contentType: 'application/json',
              sendTimeout: _kDocumentCheckTimeout,
              receiveTimeout: _kDocumentCheckTimeout,
            ),
          )
          // Dio's timeouts bound each phase; this bounds the whole call,
          // connecting included (the client's connect timeout is 30s).
          .timeout(_kDocumentCheckTimeout);
      final data = response.data;
      if (response.statusCode != 200 || data == null) return null;
      final result = DocumentCaptureCheckResult.fromJson(data);
      // Attributed to the side asked about: that is the photo the mediaId is.
      return result.side == side ? result : result.forSide(side);
    } catch (_) {
      // Stops a request the timeout abandoned; harmless on one already done.
      cancel.cancel();
      return null;
    }
  }

  // ── Verify — submit verification (async) ───────────────────────────────────
  //
  // Server returns 202 with { verificationId, status: 'pending' } in ~200ms.
  // OCR, government database checks and facial comparison happen asynchronously on the server.
  // The result is delivered via webhook or polled via [status].

  Future<VerifyResponse> verify(VerifyRequest request) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/verify',
        data: request.toJson(),
        options: Options(contentType: 'application/json'),
      );
      return VerifyResponse.fromJson(response.data!);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  // ── Attempt sessions ──────────────────────────────────────────────────────
  //
  // Best-effort by contract: sessions power resumability, the dashboard's
  // live attempt view, and the registry check at selection. Verifying is
  // never conditional on one existing, so callers swallow failures.

  /// Mint (or resume) the attempt session this run is recorded under.
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    /// The same device block the submission sends, so the dashboard's
    /// in-progress row shows the device and SDK from the moment the SDK loads
    /// rather than after the applicant finishes (2026-09-08).
    Map<String, dynamic>? device,
  }) =>
      _startSession(externalUserId: externalUserId, workflowId: workflowId, deviceRef: deviceRef, device: device);

  /// [startSession] carrying a face-scope mount's biometric user token
  /// (services/mount_user_token.dart). A separate method, so a subclass that
  /// overrides [startSession] keeps compiling and a mount with no token is
  /// 4.4.0's request.
  Future<SessionStartResponse> startSessionWithUserToken({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
    required Map<String, String> headers,
  }) =>
      _startSession(
          externalUserId: externalUserId, workflowId: workflowId, deviceRef: deviceRef, device: device, headers: headers);

  /// [startSession] for KYB without a workflow: [config] names the business
  /// subject and its registry config (`business_session.dart`), which the
  /// server classifies the session by and runs the business submission from.
  /// A separate method, like [startSessionWithUserToken], so a subclass that
  /// overrides [startSession] keeps compiling and an individual mount's
  /// request is unchanged.
  Future<SessionStartResponse> startBusinessSession({
    String? externalUserId,
    String? deviceRef,
    Map<String, dynamic>? device,
    required Map<String, dynamic> config,
    Map<String, String> headers = const {},
  }) =>
      _startSession(
          externalUserId: externalUserId, deviceRef: deviceRef, device: device, config: config, headers: headers);

  Future<SessionStartResponse> _startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
    Map<String, dynamic>? config,
    Map<String, String> headers = const {},
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/session/start',
        data: {
          if (externalUserId != null) 'externalUserId': externalUserId,
          if (deviceRef != null) 'deviceRef': deviceRef,
          if (workflowId != null) 'workflowId': workflowId,
          if (device != null) 'device': device,
          if (config != null) 'config': config,
        },
        options: Options(contentType: 'application/json', headers: headers.isEmpty ? null : headers),
      );
      return SessionStartResponse.fromJson(_withRebasedSnapshot(response.data!));
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// The pinned config's asset paths (the appearance logos) rebased onto this
  /// API, as [workflow] rebases a fetched flow's: a resumed session that runs
  /// its snapshot must not lose the logo the fetched flow showed.
  Map<String, dynamic> _withRebasedSnapshot(Map<String, dynamic> json) {
    final snapshot = json['configSnapshot'];
    if (snapshot is! Map) return json;
    final rebased = rebaseServerAssets({'config': snapshot.cast<String, dynamic>()}, baseUrl);
    return {...json, 'configSnapshot': rebased['config']};
  }

  /// Save where the user has got to. Losing a save costs some re-typing on a
  /// future resume, never anything now.
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {
    try {
      await _dio.put<void>(
        '/api/v1/session/${Uri.encodeComponent(sessionId)}/progress',
        data: progress,
        options: Options(contentType: 'application/json'),
      );
    } on DioException catch (e) {
      // Not recorded as a network error: the save would ask for another save.
      throw _mapDioError(e, recordNetwork: false);
    }
  }

  /// The PAID registry check for the company the applicant identified, run at
  /// selection so the register's key people come back BEFORE the form asks
  /// for them. Never fails the flow: a short balance or a spent lookup budget
  /// returns `checked: false` and the lookup happens at submit as before.
  Future<BusinessSelectResponse> businessSelect({
    required String sessionId,
    required String country,
    required String registrationNumber,
    String? subdivisionCode,
    String? registrationName,
    String? product,
    String? sandboxOutcome,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/business/select',
        data: {
          'sessionId': sessionId,
          'country': country,
          'registrationNumber': registrationNumber,
          if (subdivisionCode != null && subdivisionCode.isNotEmpty)
            'subdivisionCode': subdivisionCode,
          if (registrationName != null && registrationName.isNotEmpty)
            'registrationName': registrationName,
          if (product != null) 'product': product,
          // Outside production only; the server ignores it in production.
          if (sandboxOutcome != null) 'sandboxOutcome': sandboxOutcome,
        },
        options: Options(contentType: 'application/json'),
      );
      return BusinessSelectResponse.fromJson(response.data!);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// Reads an uploaded company document for the people it names, so the
  /// key-people step opens with them filled in. Never blocks the flow: a
  /// `read: false` answer (with a reason) returns null, which callers ignore.
  Future<List<RegistryOfficer>?> businessDocumentPeople({
    required String sessionId,
    required String mediaId,
    required String country,
    String? group,
    String? type,
    String? registrationNumber,
    String? registrationName,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/business/documents/people',
        data: {
          'sessionId': sessionId,
          'mediaId': mediaId,
          'country': country,
          if (group != null) 'group': group,
          if (type != null) 'type': type,
          if (registrationNumber != null) 'registrationNumber': registrationNumber,
          if (registrationName != null) 'registrationName': registrationName,
        },
        options: Options(contentType: 'application/json'),
      );
      final data = response.data ?? const {};
      if (data['read'] != true) return null;
      return ((data['people'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => RegistryOfficer.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// Find a business by name. Free on most registers; where the register
  /// charges per search the org pays, so the attempt session rides along (the
  /// same id [businessSelect] sends) and the server may refuse
  /// (config/business_search.dart). Throws on a provider failure so the caller
  /// can show "unavailable" rather than an empty list, which would read as
  /// "this business is not registered".
  Future<BusinessSearchResponse> businessSearch({
    required String country,
    required String query,
    String? subdivisionCode,
    int? limit,
    String? sessionId,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/business/search',
        queryParameters: businessSearchQueryParameters(
          country: country,
          query: query,
          subdivisionCode: subdivisionCode,
          limit: limit,
          sessionId: sessionId,
        ),
      );
      return BusinessSearchResponse.fromJson(response.data!);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// Registry regions for a country. Empty when it has a single register.
  Future<BusinessRegionsResponse> businessRegions(String country) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/business/regions',
        queryParameters: {'country': country},
      );
      return BusinessRegionsResponse.fromJson(response.data!);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// The register country's company types, in their own local names
  /// (config/company_types.dart). Empty when none are known.
  Future<List<String>> businessCompanyTypes(String country) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/business/company-types',
        queryParameters: {'country': country},
      );
      return parseCompanyTypes(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  // ── Status — poll a verification's current status ──────────────────────────

  Future<StatusResponse> status(String verificationId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/status/$verificationId',
      );
      return StatusResponse.fromJson(response.data!);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  // ── Config — get the org's allowed IDs + per-ID feature flags ────────────
  //
  // Auth: API key (Bearer pk_*). The SDK calls this once on mount and uses
  // the response to filter the IdType picker and decide whether to skip
  // disabled steps (liveness, etc.).

  /// The completed-session summary — who this application is still waiting on.
  ///
  /// Read AFTER submission: the invite links returned at submit are the
  /// applicant's own list, and registry discovery can add people to it.
  Future<SessionSummaryResponse> sessionSummary(String sessionId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/session/${Uri.encodeComponent(sessionId)}/summary',
      );
      return SessionSummaryResponse.fromJson(response.data!);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// A fresh Active-Authentication challenge for a chip read — the nonce the
  /// chip signs to prove it is the original document rather than a copy of one.
  ///
  /// It has to come from the SERVER: a nonce the client chose would let a
  /// captured signature be replayed forever, which is the clone the check
  /// exists to catch. Best-effort at every call site — a chip read without one
  /// is exactly the read this SDK did before Active Authentication existed.
  Future<AaChallenge> nfcChallenge() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>('/api/v1/nfc/challenge');
      final body = response.data!;
      return AaChallenge(
        id: body['challengeId'] as String,
        bytes: base64.decode(body['challenge'] as String),
      );
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  Future<SdkConfigResponse> config() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/v1/config');
      return SdkConfigResponse.fromJson(rebaseServerAssets(response.data!, baseUrl));
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  // ── Workflow resolution — hydrate the SDK from a published flow ──────────────
  //
  // GET /api/v1/workflows/:id. Auth: publishable key (Bearer pk_*). Returns the
  // flow config + granted idTypes + branding in one round trip, so /config is
  // skipped. A wrong org / environment / unpublished / unknown id is a uniform
  // 404 (mapped to `workflow_not_found` by the server).

  Future<WorkflowResolution> workflow(String workflowId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/workflows/${Uri.encodeComponent(workflowId)}',
      );
      return WorkflowResolution.fromJson(rebaseServerAssets(response.data!, baseUrl));
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  // ── Contact verification — send + check an email/phone OTP ─────────────────

  /// Sends an OTP. [channel] is `email` | `phone`; [via] (`sms`/`whatsapp`) and
  /// [country] apply to phone. Returns the `challengeId` to check against.
  Future<ContactSendResponse> contactSend({
    required String channel,
    required String destination,
    String? country,
    String? via,
    int? codeLength,
    int? maxAttempts,
    String? sessionId,
    /// The WhatsApp opt-in the person gave on the phone step
    /// (config/whatsapp_optin.dart whatsappConsent). Phone only.
    Map<String, dynamic>? consent,
  }) =>
      _sendContactCode(channel: channel, destination: destination, country: country, via: via, codeLength: codeLength, maxAttempts: maxAttempts, sessionId: sessionId, consent: consent);

  /// Checks an OTP against a challenge. Returns the single-use proof `token`.
  /// Check the typed code. [sessionId] names the attempt, as the web SDK
  /// does, so the server can charge the step when the check completes (and,
  /// on a workflow that declines on the last attempt, decline the right one).
  Future<ContactCheckResponse> contactCheck({
    required String challengeId,
    required String code,
    String? sessionId,
    String? country,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/contact/check',
        data: {
          'challengeId': challengeId,
          'code': code,
          if (sessionId != null) 'sessionId': sessionId,
          if (country != null && country.length == 2) 'country': country,
        },
        options: Options(contentType: 'application/json'),
      );
      return ContactCheckResponse.fromJson(response.data!);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  // ── Liveness attempts — one failed check (config/liveness_attempts.dart) ──

  /// Reports one failed liveness check, so a workflow's `maxLivenessAttempts`
  /// can decline the attempt at the limit. [sessionId] names the attempt;
  /// [country] is the flow's ISO-2 country, for the liveness price. At the
  /// limit the server answers 409 `session_declined` (reason
  /// `liveness_attempts_exceeded`), thrown like any refusal. Never retried:
  /// each call is one failure.
  Future<LivenessFailedResponse> reportLivenessFailed({
    String? sessionId,
    String? country,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/kyc/liveness/failed',
        data: {
          if (sessionId != null) 'sessionId': sessionId,
          if (country != null && country.length == 2) 'country': country,
        },
        options: Options(contentType: 'application/json'),
      );
      return LivenessFailedResponse.fromJson(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// The gestures Core picked for one liveness attempt, head directions or
  /// classic (liveness/direction_plan.dart), or null when it could not say (an
  /// older Core, a refusal, or a body the SDK cannot use): the SDK then picks
  /// its own. Asked once per attempt; a retry asks again. Never throws.
  Future<DirectionPlan?> livenessDirections(PlanRequest plan) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/liveness/directions',
        data: plan.toJson(),
        options: Options(contentType: 'application/json'),
      );
      return parseDirectionPlan(response.data, plan);
    } catch (_) {
      return null;
    }
  }

  // ── Toden address book — reuse a saved address (api_address_book.dart) ──────

  /// Whether the email has a saved address this flow could take. [presence]
  /// says the flow runs a presence check, so only a recent verdict counts.
  Future<bool> addressBookLookup(String email, {required bool presence}) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/address-book/lookup',
        data: {'email': email, 'presence': presence},
        options: Options(contentType: 'application/json'),
      );
      return response.data?['recognised'] == true;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// Send a code to the email the person signs in to Toden with. Returns the
  /// challenge.
  Future<String> addressBookCode(String email) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/address-book/code',
        data: {'email': email},
        options: Options(contentType: 'application/json'),
      );
      return response.data?['challengeId'] as String? ?? '';
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// Check the code: the person's saved addresses and the one-time grant.
  Future<AddressBookListing> addressBookAddresses(String challengeId, String code) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/address-book/addresses',
        data: {'challengeId': challengeId, 'code': code},
        options: Options(contentType: 'application/json'),
      );
      return AddressBookListing.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  // ── Health check ───────────────────────────────────────────────────────────

  Future<HealthResponse> healthCheck() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/health');
      return HealthResponse.fromJson(response.data!);
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  // ── Error mapping ──────────────────────────────────────────────────────────

  VerificationApiException _mapDioError(DioException e, {String? fallbackError, bool recordNetwork = true}) {
    final statusCode = e.response?.statusCode ?? 0;
    final data = e.response?.data;
    String error = fallbackError ?? 'network_error';
    String? message;
    Map<String, dynamic>? details;

    if (data is Map<String, dynamic>) {
      // Flat `{ error, message }`, or the v1 envelope `{ error: { code, message } }`.
      final raw = data['error'];
      error = raw is String ? raw : (raw is Map && raw['code'] is String ? raw['code'] as String : error);
      final rawMessage = data['message'] ?? (raw is Map ? raw['message'] : null);
      message = rawMessage is String ? rawMessage : null;
      if (statusCode == 402) error = 'insufficient_credits';
      // A refusal the SDK words itself (a password-locked PDF): its own code,
      // and its sentence in the flow's language rather than the server's English.
      final refusal = uploadRefusalCode(data);
      if (refusal != null) {
        error = refusal;
        message = text(kUploadRefusalTextKeys[refusal]!);
      }
      details = errorDetailsFrom(statusCode, data);
    } else if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      error = 'timeout';
      message = text('general.error.timeout');
      if (recordNetwork) recordJourneyEvent('network_error', detail: 'timeout');
    } else if (e.type == DioExceptionType.connectionError) {
      error = 'network_error';
      message = text('general.error.cannotConnect');
      if (recordNetwork) recordJourneyEvent('network_error', detail: 'offline');
    }

    if (statusCode == 401) {
      error = 'invalid_api_key';
      message ??= text('general.error.invalidApiKey');
    }

    return VerificationApiException(
      statusCode: statusCode,
      error: error,
      message: message,
      details: details,
    );
  }
}

/// The parts of a refusal body the SDK acts on, by status. Pure, so the
/// mapping is testable without a network.
Map<String, dynamic>? errorDetailsFrom(int statusCode, Map<String, dynamic> data) {
  // 402 insufficient_credits returns { required, balance, currency } at the top level.
  if (statusCode == 402) {
    return {
      if (data['required'] != null) 'required': data['required'],
      if (data['balance'] != null) 'balance': data['balance'],
      if (data['currency'] != null) 'currency': data['currency'],
    };
  }
  // 422 contact_verification_required carries `missing` (email | phone): what
  // submit recovery routes on.
  // 422 missing_documents also names the missing document GROUPS.
  if (statusCode == 422 && data['missing'] is List) {
    return {
      'missing': data['missing'],
      if (data['missingGroups'] is List) 'missingGroups': data['missingGroups'],
    };
  }
  // 400 invalid_code says how many tries the code has left; 0 means it is used
  // up and the step disables its field (services/contact_errors.dart).
  if (statusCode == 400 && data['attemptsRemaining'] is num) {
    return {'attemptsRemaining': (data['attemptsRemaining'] as num).toInt()};
  }
  // 409 session_declined names why (`reasonCode`), which picks the declined
  // screen's words (config/session_declined.dart).
  if (statusCode == 409 && data['reasonCode'] is String) return {'reasonCode': data['reasonCode']};
  // 409 already_verified / verification_pending names the verification that
  // already exists and its status, which the app hears through onError
  // (config/repeat_refusal.dart).
  if (statusCode == 409 && data['verificationId'] is String) {
    return {
      'verificationId': data['verificationId'],
      if (data['status'] is String) 'status': data['status'],
    };
  }
  // 400 invalid_media names the capture it refused (`mediaKey`), which is
  // where Go back lands (config/submit_recovery.dart). Dropped, a bad upload
  // always fell back to the step before submission.
  // On a multi-ID submission it also names the ID (`idCheckIndex`, `side`),
  // so Go back reopens that ID rather than the last one.
  if (statusCode == 400 && data['mediaKey'] is String) {
    return {
      'mediaKey': data['mediaKey'],
      if (data['idCheckIndex'] is int) 'idCheckIndex': data['idCheckIndex'],
      if (data['side'] is String) 'side': data['side'],
    };
  }
  // 400 invalid_destination from a work-address-only email step carries
  // `reason: corporate_email_required` (services/contact_errors.dart).
  if (statusCode == 400 && data['reason'] is String) return {'reason': data['reason']};
  // 403 feature_disabled carries `feature` (document_verification | gov_db_check).
  // 403 id_type_not_allowed carries `country`, `idType`, `reason`.
  if (statusCode == 403) {
    final details = {
      if (data['feature'] != null) 'feature': data['feature'],
      if (data['country'] != null) 'country': data['country'],
      if (data['idType'] != null) 'idType': data['idType'],
      if (data['reason'] != null) 'reason': data['reason'],
    };
    return details.isEmpty ? null : details;
  }
  return null;
}
