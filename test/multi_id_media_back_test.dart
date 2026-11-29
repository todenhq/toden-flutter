import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/bank_account.dart';
import 'package:toden_flutter/src/config/document_capture_preview.dart';
import 'package:toden_flutter/src/config/multi_id.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig, VerificationStep;
import 'package:toden_flutter/src/services/api_service.dart';

// ─── Each ID submits only its own documents after Back ───────────────────────
//
// Back into a committed ID restores its documents into the working capture.
// That restore used to lay the ID's ids OVER whatever the working capture
// still held, and an ID with no back side (or no recording) left the other
// ID's in place: the reopened ID, confirmed again, was submitted with another
// ID's back photo. Each check must carry exactly what was captured for it.

class _Api extends VerificationApiService {
  _Api() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  VerifyRequest? submitted;

  @override
  Future<VerifyResponse> verify(VerifyRequest request) async {
    submitted = request;
    return const VerifyResponse(verificationId: 'ver_1', status: 'pending');
  }

  @override
  Future<SessionStartResponse> startSession({
    String? externalUserId,
    String? workflowId,
    String? deviceRef,
    Map<String, dynamic>? device,
  }) async =>
      const SessionStartResponse(sessionId: 'hs_test', resumed: false);

  @override
  Future<void> saveProgress(String sessionId, Map<String, dynamic> progress) async {}
}

// nin-slip has a front only; pvc has a front and a back; bvn is a number.
const _ids = ['bvn', 'nin-slip', 'pvc', 'passport'];

(ProviderContainer, _Api) _container() {
  final api = _Api();
  final c = ProviderContainer(overrides: [
    verificationConfigProvider.overrideWithValue(const VerificationConfig(
      apiKey: 'pk_test_stub',
      country: 'NG',
      consentStep: false,
      enableSelfie: false,
      silentCapture: false,
      multiId: MultiIdConfig(count: 2, minPassed: 2),
      bankAccount: WorkflowBankAccountConfig(enabled: true),
    )),
    verificationApiServiceProvider.overrideWithValue(api),
    preloadedServerConfigProvider.overrideWithValue(ServerSdkConfig(
      status: ServerConfigStatus.ready,
      idTypes: [
        for (final id in _ids)
          SdkConfigIdType(
            country: 'NG',
            idType: id,
            features: const SdkIdTypeFeatures(documentVerification: true, livenessCheck: false, govDbCheck: true),
          ),
      ],
    )),
  ]);
  addTearDown(c.dispose);
  return (c, api);
}

IdTypeConfig _id(String key) => kCuratedIdTypes['NG']!.firstWhere((t) => t.key == key);

final Uint8List _png = Uint8List.fromList(const [0x89, 0x50, 0x4E, 0x47]);

/// Photographs [key] on its capture screen, as the screen does: the old
/// capture's ids are dropped, each side's photo and recording uploaded, and
/// the review handed over. Stays on the capture; the caller continues.
void _photograph(ProviderContainer c, String key, {required String take}) {
  final notifier = c.read(kYCNotifierProvider.notifier);
  final id = _id(key);
  notifier.setIdType(id);
  notifier.goToStep(VerificationStep.documentCapture);
  notifier.clearDocumentMedia();
  notifier.setDocumentMediaId('${key}_front_$take', side: 'front');
  notifier.setMediaId('documentFrontVideo', '${key}_front_video_$take');
  final twoSided = id.scanSides == ScanSides.frontAndBack;
  if (twoSided) {
    notifier.setDocumentMediaId('${key}_back_$take', side: 'back');
    notifier.setMediaId('documentBackVideo', '${key}_back_video_$take');
  }
  notifier.keepDocumentPreview(DocumentCapturePreview(
    idType: key,
    front: _png,
    back: twoSided ? _png : null,
  ));
}

Future<List<Map<String, dynamic>>> _submittedChecks(ProviderContainer c, _Api api) async {
  await c.read(kYCNotifierProvider.notifier).submitAsync();
  return [
    for (final check in api.submitted!.toJson()['idChecks'] as List)
      (check as Map).cast<String, dynamic>(),
  ];
}

void main() {
  test('Back into a front-only ID after a two-sided one restores no back', () async {
    final (c, api) = _container();
    final notifier = c.read(kYCNotifierProvider.notifier);

    _photograph(c, 'nin-slip', take: '1');
    notifier.nextStep();
    _photograph(c, 'pvc', take: '1');
    notifier.nextStep();
    expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.bankAccount);

    // Back into the PVC, back to its picker, and back again into the slip.
    notifier.previousStep();
    expect(c.read(kYCNotifierProvider).selectedIdType?.key, 'pvc');
    notifier.previousStep();
    expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.idType);
    notifier.previousStep();

    final reopened = c.read(kYCNotifierProvider);
    expect(reopened.currentStep, VerificationStep.documentCapture);
    expect(reopened.selectedIdType?.key, 'nin-slip');
    expect(reopened.mediaIds.documentFront, 'nin-slip_front_1');
    expect(reopened.mediaIds.documentFrontVideo, 'nin-slip_front_video_1');
    expect(reopened.mediaIds.documentBack, isNull, reason: "the PVC's back stayed behind");
    expect(reopened.mediaIds.documentBackVideo, isNull,
        reason: "the PVC's back recording stayed behind");
    expect(documentPreviewToRestore(reopened), isNotNull);

    // Continue on the slip's review (nothing uploaded again), then the PVC
    // is captured again as the second ID.
    notifier.nextStep();
    _photograph(c, 'pvc', take: '2');
    notifier.nextStep();

    final s = c.read(kYCNotifierProvider);
    expect(s.currentStep, VerificationStep.bankAccount);
    final slip = s.multiIdSlots[0];
    expect(slip.idType, 'nin-slip');
    expect(slip.documentFront, 'nin-slip_front_1');
    expect(slip.documentFrontVideo, 'nin-slip_front_video_1');
    expect(slip.documentBack, isNull);
    expect(slip.documentBackVideo, isNull);
    final pvc = s.multiIdSlots[1];
    expect(pvc.documentFront, 'pvc_front_2');
    expect(pvc.documentBack, 'pvc_back_2');

    final checks = await _submittedChecks(c, api);
    expect(checks, [
      {
        'idType': 'nin-slip',
        'documentFront': 'nin-slip_front_1',
        'documentFrontVideo': 'nin-slip_front_video_1',
      },
      {
        'idType': 'pvc',
        'documentFront': 'pvc_front_2',
        'documentBack': 'pvc_back_2',
        'documentFrontVideo': 'pvc_front_video_2',
        'documentBackVideo': 'pvc_back_video_2',
      },
    ]);
  });

  test('a number-only ID picked in place of a photographed one carries no photo', () async {
    final (c, api) = _container();
    final notifier = c.read(kYCNotifierProvider.notifier);

    _photograph(c, 'nin-slip', take: '1');
    notifier.nextStep();
    // The PVC is photographed, then the person goes back to the picker and
    // picks a BVN for this ID instead.
    _photograph(c, 'pvc', take: '1');
    notifier.previousStep();
    expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.idType);
    notifier.setIdType(_id('bvn'));
    notifier.goToStep(VerificationStep.idInput);
    notifier.setIdNumber('22222222222');
    notifier.nextStep();

    final s = c.read(kYCNotifierProvider);
    expect(s.currentStep, VerificationStep.bankAccount);
    final bvn = s.multiIdSlots[1];
    expect(bvn.idType, 'bvn');
    expect(bvn.documentFront, isNull, reason: "the PVC's photo was filed under the BVN");
    expect(bvn.documentBack, isNull);
    expect(bvn.documentFrontVideo, isNull);
    expect(bvn.documentBackVideo, isNull);

    final checks = await _submittedChecks(c, api);
    expect(checks[1], {'idType': 'bvn', 'idNumber': '22222222222'});
  });

  test('a chip read stays with its passport when another ID is picked instead', () {
    final (c, _) = _container();
    final notifier = c.read(kYCNotifierProvider.notifier);

    _photograph(c, 'nin-slip', take: '1');
    notifier.nextStep();
    _photograph(c, 'passport', take: '1');
    notifier.setNfcChipData(const NfcChipData(dg1Base64: 'passport-dg1'));
    notifier.previousStep();
    notifier.setIdType(_id('bvn'));
    notifier.goToStep(VerificationStep.idInput);
    notifier.setIdNumber('22222222222');
    notifier.nextStep();

    final bvn = c.read(kYCNotifierProvider).multiIdSlots[1];
    expect(bvn.idType, 'bvn');
    expect(bvn.chipData, isNull, reason: "the passport's chip was filed under the BVN");
  });

  test("Back into an ID with no chip read leaves the next ID's chip behind", () {
    final (c, _) = _container();
    final notifier = c.read(kYCNotifierProvider.notifier);

    _photograph(c, 'nin-slip', take: '1');
    notifier.nextStep();
    _photograph(c, 'passport', take: '1');
    notifier.setNfcChipData(const NfcChipData(dg1Base64: 'passport-dg1'));
    // Back from the passport to its picker, and back again into the slip.
    notifier.previousStep();
    expect(c.read(kYCNotifierProvider).currentStep, VerificationStep.idType);
    notifier.previousStep();

    final s = c.read(kYCNotifierProvider);
    expect(s.selectedIdType?.key, 'nin-slip');
    expect(s.nfcChipData, isNull, reason: "the passport's chip stayed behind");
    expect(s.mediaIds.documentFront, 'nin-slip_front_1');
    notifier.nextStep();
    expect(c.read(kYCNotifierProvider).multiIdSlots.single.chipData, isNull);
  });

  test('the same ID picked again keeps what it captured', () {
    final (c, _) = _container();
    final notifier = c.read(kYCNotifierProvider.notifier);

    _photograph(c, 'pvc', take: '1');
    notifier.previousStep();
    notifier.setIdType(_id('pvc'));
    final s = c.read(kYCNotifierProvider);
    expect(s.mediaIds.documentFront, 'pvc_front_1');
    expect(s.mediaIds.documentBack, 'pvc_back_1');
    expect(documentPreviewToRestore(s), isNotNull);
  });

  test("the entrance photo survives Back into an ID and that ID's Continue", () {
    final (c, _) = _container();
    final notifier = c.read(kYCNotifierProvider.notifier);

    _photograph(c, 'nin-slip', take: '1');
    notifier.nextStep();
    _photograph(c, 'pvc', take: '1');
    notifier.nextStep();
    notifier.setAddressPhoto('door_1');
    notifier.setProofOfAddress('poa_1', 'utility_bill');

    notifier.previousStep();
    expect(c.read(kYCNotifierProvider).selectedIdType?.key, 'pvc');
    notifier.nextStep();

    final s = c.read(kYCNotifierProvider);
    expect(s.currentStep, VerificationStep.bankAccount);
    expect(s.mediaIds.addressPhoto, 'door_1');
    expect(s.mediaIds.proofOfAddress, 'poa_1');
  });
}
