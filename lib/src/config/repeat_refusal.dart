import '../i18n/translate.dart' show TextFn, defaultTextFn;
import '../services/api_service.dart' show VerificationApiException;

// ─── A refused repeat ────────────────────────────────────────────────────────
//
// A workflow can refuse a repeat for someone it has already verified (on by
// default in Live). The session start and `/verify` then answer
// `409 { error: 'already_verified' | 'verification_pending', message,
// verificationId, status }`, naming the verification that already exists.
//
// Nothing the applicant does in this run can change that, so, like a cancelled
// or declined session (config/session_cancelled.dart,
// config/session_declined.dart), it ends the flow on its own terminal screen,
// Close only, instead of walking the applicant through captures the server
// will refuse, or showing a generic "try again". The integrator's onError
// hears the code once, with the existing verification's id. Pure, so each
// decision is testable without a network. Mirrors the web and RN SDKs; keep
// the three in lockstep.

/// Already approved on this workflow. The server's error token, and the SDK's
/// public error code for it.
const String kAlreadyVerifiedCode = 'already_verified';

/// A verification on this workflow is still being checked. The server's error
/// token, and the SDK's public error code for it.
const String kVerificationPendingCode = 'verification_pending';

// The words, by key (i18n/defaults_contact_attempts.dart holds the wording,
// keyed as the web SDK keys it, read through the flow's text function).

const String kAlreadyVerifiedTitleKey = 'general.alreadyVerified.title';
const String kAlreadyVerifiedMessageKey = 'general.alreadyVerified.description';
const String kVerificationPendingTitleKey = 'general.verificationPending.title';
const String kVerificationPendingMessageKey =
    'general.verificationPending.description';

/// What the flow keeps about a refused repeat.
class RepeatRefusal {
  /// [kAlreadyVerifiedCode] or [kVerificationPendingCode].
  final String code;

  /// The server's own sentence, or null for the catalogue default.
  final String? message;

  /// The verification that already exists, for the app to show.
  final String? verificationId;

  const RepeatRefusal({required this.code, this.message, this.verificationId});

  /// Whether the applicant is already approved (a success), rather than
  /// waiting on a check still running (neutral).
  bool get isVerified => code == kAlreadyVerifiedCode;

  @override
  bool operator ==(Object other) =>
      other is RepeatRefusal &&
      other.code == code &&
      other.message == message &&
      other.verificationId == verificationId;

  @override
  int get hashCode => Object.hash(code, message, verificationId);
}

/// Whether [code] is one of the two refused-repeat codes.
bool isRepeatRefusalCode(String? code) =>
    code == kAlreadyVerifiedCode || code == kVerificationPendingCode;

/// Whether [error] is the server refusing a repeat.
bool isRepeatRefusalError(Object? error) =>
    error is VerificationApiException && isRepeatRefusalCode(error.error);

String? _usable(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// What a refused repeat tells the flow, or null for any other error.
RepeatRefusal? repeatRefusalFrom(Object? error) {
  if (!isRepeatRefusalError(error)) return null;
  final e = error as VerificationApiException;
  final message = _usable(e.message);
  return RepeatRefusal(
    code: e.error,
    // A bare token where a sentence should be is no message at all.
    message: message == e.error ? null : message,
    verificationId: _usable(e.details?['verificationId']),
  );
}

/// The catalogue keys for the refusal's title and description.
({String title, String message}) repeatRefusalKeys(String code) =>
    code == kAlreadyVerifiedCode
        ? (title: kAlreadyVerifiedTitleKey, message: kAlreadyVerifiedMessageKey)
        : (
            title: kVerificationPendingTitleKey,
            message: kVerificationPendingMessageKey,
          );

/// The screen's title for [refusal]. [t] is the flow's text function.
String repeatRefusalTitle(RepeatRefusal refusal, {TextFn t = defaultTextFn}) =>
    t(repeatRefusalKeys(refusal.code).title);

/// The onError message for [refusal]: the server's own sentence when it sent
/// one, otherwise the catalogue default.
String repeatRefusalText(RepeatRefusal refusal, {TextFn t = defaultTextFn}) =>
    refusal.message ?? t(repeatRefusalKeys(refusal.code).message);

/// The screen's description for [refusal]: always the SDK's own words. The
/// server's sentence for an approval repeats the title word for word, so it
/// goes to the app through onError and the screen keeps words that add to
/// the title (as the RN SDK does).
String repeatRefusalScreenText(RepeatRefusal refusal,
        {TextFn t = defaultTextFn}) =>
    t(repeatRefusalKeys(refusal.code).message);

/// The still-being-checked track: received, being checked now, then the
/// result. In lockstep with the RN SDK's PENDING_TRACK.
const List<({String stage, String title, String caption})> kPendingTrack = [
  (
    stage: 'Done',
    title: 'Details received',
    caption: 'We have everything we need from you.'
  ),
  (
    stage: 'Now',
    title: 'Being checked',
    caption: 'This can take a little while.'
  ),
  (
    stage: 'Next',
    title: "You'll hear back",
    caption: "We'll let you know the result."
  ),
];

/// [kPendingTrack]'s text keys, in the same order, so the track reads in the
/// flow's language.
const List<({String stage, String title, String caption})> kPendingTrackKeys = [
  (
    stage: 'result.pendingTrack.received.stage',
    title: 'result.pendingTrack.received.title',
    caption: 'result.pendingTrack.received.caption',
  ),
  (
    stage: 'result.pendingTrack.checking.stage',
    title: 'result.pendingTrack.checking.title',
    caption: 'result.pendingTrack.checking.caption',
  ),
  (
    stage: 'result.pendingTrack.result.stage',
    title: 'result.pendingTrack.result.title',
    caption: 'result.pendingTrack.result.caption',
  ),
];
