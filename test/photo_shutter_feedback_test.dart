import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/toden_flutter.dart';
import 'package:toden_flutter/src/config/photo_mode.dart';
import 'package:toden_flutter/src/config/photo_save.dart';
import 'package:toden_flutter/src/config/theme.dart';
import 'package:toden_flutter/src/config/upload_capture.dart';
import 'package:toden_flutter/src/providers/verification_provider.dart';
import 'package:toden_flutter/src/providers/verification_state.dart'
    show ServerConfigStatus, ServerSdkConfig;
import 'package:toden_flutter/src/screens/photo_camera.dart';
import 'package:toden_flutter/src/screens/supporting_documents_screen.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/widgets/immersive_controls.dart'
    show kDocumentShutterKey;
import 'package:toden_flutter/src/widgets/photo_saving_preview.dart';
import 'package:toden_flutter/src/widgets/photo_viewfinder.dart';
import 'package:toden_flutter/src/widgets/upload_error_sheet.dart';

// ─── The moment after the shutter ────────────────────────────────────────────
//
// A tester pressed the shutter on a supporting document and waited one to
// three seconds on a live camera, unsure whether to keep holding the document
// (user, 2026-12-12). The press is now answered in the same frame (haptic,
// flash, dimmed feed), the frame freezes as soon as the camera has the
// picture ("Got it. You can put the document down."), and the photo comes
// back at once: its preview shows while it is re-encoded and uploaded, with
// "Saving…" on Continue and a failure on the preview with Try again and
// Retake. The web's and RN's shutter tests pin the same.

/// A valid 1×1 PNG, so a frozen frame that gets decoded decodes.
final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
  0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

const _taken = 'Got it. You can put the document down.';
const _holdStill = 'Hold still…';
const _saving = 'Saving…';

void _phone(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 852);
  tester.view.viewPadding = const FakeViewPadding(top: 59, bottom: 34);
  tester.view.padding = const FakeViewPadding(top: 59, bottom: 34);
  addTearDown(tester.view.reset);
}

double _veil(WidgetTester tester) =>
    tester.widget<AnimatedOpacity>(find.byKey(kPhotoVeilKey)).opacity;

Widget _viewfinder(PhotoShotState shot, {bool reduceMotion = false}) =>
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Scaffold(
          body: PhotoViewfinder(
            controller: null,
            isLoading: false,
            error: null,
            title: 'Employment letter',
            instruction: 'Fit the whole document in view',
            onCapture: () {},
            onBack: () {},
            shot: shot,
          ),
        ),
      ),
    );

final _android = TargetPlatformVariant.only(TargetPlatform.android);

/// The upload the test holds open, then answers.
class _HeldApi extends VerificationApiService {
  _HeldApi() : super(baseUrl: 'http://stub', apiKey: 'pk_test_stub');

  final uploads = <({Uint8List bytes, UploadCapture? capture})>[];
  Completer<String> answer = Completer<String>();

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

  @override
  Future<String> upload(Uint8List bytes, String mimeType, String type,
      {UploadCapture? capture}) {
    uploads.add((bytes: bytes, capture: capture));
    return answer.future;
  }
}

void main() {
  group('the shot state', () {
    test('a press veils and flashes, with no words before the still is late',
        () {
      final pressed = PhotoShotState.live.pressed();
      expect(pressed.phase, PhotoShotPhase.taking);
      expect(pressed.flash, 1);
      expect(pressed.veiled, isTrue);
      expect(pressed.statusKey, isNull);
      expect(pressed.late().statusKey, PhotoCopyKeys.holdStill);
      expect(kPhotoHoldStillAfter, const Duration(milliseconds: 150));
    });

    test('taken freezes with the still and says the document can go down', () {
      final taken = PhotoShotState.live.pressed().late().taken(frozen: _png);
      expect(taken.phase, PhotoShotPhase.taken);
      expect(taken.veiled, isFalse);
      expect(taken.frozen, same(_png));
      expect(taken.statusKey, PhotoCopyKeys.taken);
      // A late "hold still" never comes after the picture is secured.
      expect(taken.late().statusKey, PhotoCopyKeys.taken);
    });

    test('a failed still goes back to the live feed, and flashes again', () {
      final failed = PhotoShotState.live.pressed().failed();
      expect(failed.phase, PhotoShotPhase.live);
      expect(failed.veiled, isFalse);
      expect(failed.statusKey, isNull);
      expect(failed.pressed().flash, 2);
    });
  });

  group('the viewfinder over a press', () {
    testWidgets('pressed: the veil and the flash, the instruction kept',
        (tester) async {
      _phone(tester);
      await tester.pumpWidget(_viewfinder(PhotoShotState.live.pressed()));
      await tester.pump();
      expect(_veil(tester), 1);
      expect(find.byKey(kPhotoFlashKey), findsOneWidget);
      expect(find.text('Fit the whole document in view'), findsOneWidget);
      // The flash is gone in a quarter of a second.
      await tester.pump(kPhotoFlashDuration);
      expect(find.byKey(kPhotoFlashKey), findsNothing);
    });

    testWidgets('reduced motion: no flash, the veil fades in instead',
        (tester) async {
      _phone(tester);
      await tester.pumpWidget(
          _viewfinder(PhotoShotState.live.pressed(), reduceMotion: true));
      await tester.pump();
      expect(find.byKey(kPhotoFlashKey), findsNothing);
      expect(_veil(tester), 1);
      expect(
          tester
              .widget<AnimatedOpacity>(find.byKey(kPhotoVeilKey))
              .duration
              .inMilliseconds,
          greaterThan(100));
    });

    testWidgets('a late still says Hold still…', (tester) async {
      _phone(tester);
      await tester
          .pumpWidget(_viewfinder(PhotoShotState.live.pressed().late()));
      expect(find.text(_holdStill), findsOneWidget);
    });

    testWidgets('taken: the frozen still over the feed and "Got it"',
        (tester) async {
      _phone(tester);
      await tester.pumpWidget(
          _viewfinder(PhotoShotState.live.pressed().taken(frozen: _png)));
      await tester.pump();
      expect(find.byKey(kPhotoFrozenKey), findsOneWidget);
      expect(find.text(_taken), findsOneWidget);
      expect(find.text('Fit the whole document in view'), findsNothing);
      expect(_veil(tester), 0);
    });
  });

  group('the camera route', () {
    const permissions =
        MethodChannel('flutter.baseflow.com/permissions/methods');
    const native = MethodChannel('kyc_sdk_flutter/document_camera');
    late Completer<Uint8List?> still;
    late int stills;
    late List<String> haptics;

    setUp(() {
      still = Completer<Uint8List?>();
      stills = 0;
      haptics = [];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(permissions, (call) async {
        if (call.method == 'checkPermissionStatus') return 1;
        return null;
      });
      messenger.setMockMethodCallHandler(native, (call) async {
        switch (call.method) {
          case 'start':
            return {
              'textureId': 7,
              'rotation': 90,
              'previewWidth': 1920,
              'previewHeight': 1080,
            };
          case 'hasTorch':
            return false;
          case 'captureStill':
            stills++;
            return still.future;
        }
        return null;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform,
          (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        }
        return null;
      });
    });

    tearDown(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(permissions, null);
      messenger.setMockMethodCallHandler(native, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    Future<List<PhotoCameraResult>> open(WidgetTester tester) async {
      _phone(tester);
      final results = <PhotoCameraResult>[];
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => results.add(
                    await openPhotoCamera(context, title: 'Proof of address')),
                child: const Text('Take a photo'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Take a photo'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return results;
    }

    testWidgets(
        'the press is answered in the same frame, the still freezes, '
        'and the photo comes straight back', variant: _android,
        (tester) async {
      final results = await open(tester);
      await tester.tap(find.byKey(kDocumentShutterKey));
      await tester.pump();
      // The same frame: the haptic, the flash and the veil, the still not in.
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
      expect(find.byKey(kPhotoFlashKey), findsOneWidget);
      expect(_veil(tester), 1);
      expect(find.text(_holdStill), findsNothing);
      expect(results, isEmpty);

      // Slow to come: "Hold still…".
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text(_holdStill), findsOneWidget);

      // The still arrives: drawn over the feed, "Got it", and back at once.
      await tester.runAsync(() async {
        still.complete(_png);
        for (var i = 0; i < 40; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
          if (find.text(_taken).evaluate().isNotEmpty) break;
        }
      });
      expect(find.text(_taken), findsOneWidget);
      expect(find.byKey(kPhotoFrozenKey), findsOneWidget);
      await tester.runAsync(() async {
        for (var i = 0; i < 40 && results.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(results.single.exit, PhotoCameraExit.photo);
      // The still as the camera wrote it, for the preview, no re-encode yet.
      final still0 = results.single.still!;
      expect(await tester.runAsync(still0.readAsBytes), _png);
      // The upload's photo is made from it, once.
      final prepared = await tester.runAsync(results.single.prepare);
      expect(prepared!.mimeType, 'image/jpeg');
      expect(identical(results.single.prepare(), results.single.prepare()),
          isTrue);
    });

    testWidgets('a failed still clears the veil and the shutter works again',
        variant: _android, (tester) async {
      await open(tester);
      await tester.tap(find.byKey(kDocumentShutterKey));
      await tester.pump();
      expect(_veil(tester), 1);
      await tester.runAsync(() async {
        still.complete(null);
        for (var i = 0; i < 40 && _veil(tester) != 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          await tester.pump();
        }
      });
      await tester.pump(const Duration(milliseconds: 300));
      expect(_veil(tester), 0);
      expect(find.text(_holdStill), findsNothing);
      expect(find.byType(PhotoCameraScreen), findsOneWidget);
      still = Completer<Uint8List?>();
      await tester.tap(find.byKey(kDocumentShutterKey));
      await tester.pump();
      expect(stills, 2);
      expect(_veil(tester), 1);
      await tester.runAsync(() async {
        still.complete(null);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 300));
    });
  });

  group('the photo is saved behind its preview', () {
    test('prepared once, so Try again sends the same photo', () async {
      var made = 0;
      final photo = PendingPhoto<int>('/tmp/still.jpg', () async => ++made);
      expect(photo.saving, isTrue);
      expect(await photo.prepared(), 1);
      expect(await photo.prepared(), 1);
      expect(made, 1);
      photo.fail('Upload failed. Please try again.');
      expect(photo.failed, isTrue);
      expect(photo.error, 'Upload failed. Please try again.');
      photo.retrying();
      expect(photo.saving, isTrue);
      expect(photo.error, isNull);
    });

    test('a prepare that failed is tried afresh', () async {
      var calls = 0;
      final photo = PendingPhoto<int>('/tmp/still.jpg', () async {
        calls++;
        if (calls == 1) throw const PhotoSaveException('Too large');
        return calls;
      });
      await expectLater(photo.prepared(), throwsA(isA<PhotoSaveException>()));
      expect(await photo.prepared(), 2);
    });

    group('on the supporting documents step', () {
      const permissions =
          MethodChannel('flutter.baseflow.com/permissions/methods');
      const native = MethodChannel('kyc_sdk_flutter/document_camera');

      setUp(() {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(permissions, (call) async {
          if (call.method == 'checkPermissionStatus') return 1;
          return null;
        });
        messenger.setMockMethodCallHandler(native, (call) async {
          switch (call.method) {
            case 'start':
              return {
                'textureId': 7,
                'rotation': 90,
                'previewWidth': 1920,
                'previewHeight': 1080,
              };
            case 'hasTorch':
              return false;
            case 'captureStill':
              return _png;
          }
          return null;
        });
      });

      tearDown(() {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(permissions, null);
        messenger.setMockMethodCallHandler(native, null);
      });

      Future<void> settleReal(WidgetTester tester, bool Function() done) =>
          tester.runAsync(() async {
            for (var i = 0; i < 100 && !done(); i++) {
              await Future<void>.delayed(const Duration(milliseconds: 10));
              await tester.pump();
            }
          });

      testWidgets(
          'the preview and "Saving…" come before the upload ends; a failure '
          'stays on the preview with Try again and Retake', variant: _android,
          (tester) async {
        _phone(tester);
        final api = _HeldApi();
        await tester.pumpWidget(ProviderScope(
          overrides: [
            verificationConfigProvider.overrideWithValue(VerificationConfig(
              apiKey: 'pk_test_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
              country: 'NG',
              supportingDocuments: SupportingDocumentsConfig.fromJson({
                'enabled': true,
                'types': [
                  {
                    'key': 'employment_letter',
                    'label': 'Employment letter',
                    'capture': 'camera',
                  },
                ],
              }),
            )),
            verificationApiServiceProvider.overrideWithValue(api),
            preloadedServerConfigProvider.overrideWithValue(
              const ServerSdkConfig(
                  status: ServerConfigStatus.ready,
                  environment: 'PRODUCTION'),
            ),
          ],
          child: MaterialApp(
            theme: ThemeData(extensions: const [UiColorScheme.light]),
            home: const Scaffold(
              body: SingleChildScrollView(child: SupportingDocumentsScreen()),
            ),
          ),
        ));
        await tester.pump();
        await tester.pump();

        await tester.tap(find.text('Take a photo'));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(find.byKey(kDocumentShutterKey));
        await tester.pump();

        // Back on the step: the photo's preview and "Saving…" on Continue,
        // while the upload is still held open.
        await settleReal(tester, () => api.uploads.isNotEmpty);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(PhotoCameraScreen), findsNothing);
        expect(find.byKey(kPhotoSavingPreviewKey), findsOneWidget);
        expect(find.text(_saving), findsNWidgets(2));
        final saving = tester.widget<UiButton>(
            find.byKey(const ValueKey('kyc.photoSaving.continue')));
        expect(saving.onPressed, isNull);
        expect(api.uploads.first.capture, UploadCapture.camera);
        expect(api.uploads.first.bytes, _png);

        // The upload fails: said on the preview, with Try again and Retake.
        api.answer.completeError(Exception('offline'));
        await tester.pump();
        await tester.pump();
        expect(find.byKey(kPhotoSavingPreviewKey), findsOneWidget);
        expect(find.text('Upload failed. Please try again.'), findsOneWidget);
        expect(find.byKey(kPhotoSavingRetryKey), findsOneWidget);
        expect(find.byKey(kPhotoSavingRetakeKey), findsOneWidget);
        expect(find.text(_saving), findsNothing);
        // The failure is also in the upload error sheet over the step
        // (upload_error_test.dart); closed, the preview is as it was.
        expect(find.byType(UploadErrorSheet), findsOneWidget);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.tap(find.byKey(kUploadErrorSecondaryKey));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(UploadErrorSheet), findsNothing);

        // Try again sends the same photo, and this time it lands.
        api.answer = Completer<String>();
        final sent = api.uploads.length;
        await tester.ensureVisible(find.byKey(kPhotoSavingRetryKey));
        await tester.pump();
        await tester.tap(find.byKey(kPhotoSavingRetryKey));
        await settleReal(tester, () => api.uploads.length > sent);
        await tester.pump();
        expect(api.uploads.length, greaterThan(sent));
        expect(api.uploads.last.bytes, _png);
        expect(find.text(_saving), findsNWidgets(2));
        api.answer.complete('media_1');
        await tester.pump();
        await tester.pump();
        expect(find.byKey(kPhotoSavingPreviewKey), findsNothing);
        expect(find.text(_saving), findsNothing);
        await tester.pumpWidget(const SizedBox());
      });
    });
  });
}
