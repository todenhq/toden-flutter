import 'package:uuid/uuid.dart';

// ─── Resend request ids ──────────────────────────────────────────────────────
//
// `POST /contact/resend` carries a `clientRequestId`, one per tap. Core stores
// the outcome under it and answers a repeat with that outcome, so reusing the
// id after a request that got no answer from Core means a resend that did
// reach Core is replayed, never sent twice. The lifecycle (mint on a tap,
// reuse only after no answer from Core) is the reducer's `pendingRequestId`
// (config/contact_engine_resend.dart). Mirrored by the web and React Native
// SDKs (lib/contact-request-id.ts).

/// What Core accepts as a request id.
final RegExp kClientRequestIdPattern = RegExp(r'^[A-Za-z0-9_-]{8,64}$');

bool isClientRequestId(String value) => kClientRequestIdPattern.hasMatch(value);

/// A fresh id for a new tap: a v4 UUID (36 characters). [mint] is for tests;
/// a value that ever fails the pattern is replaced by a fresh v4.
String newClientRequestId([String Function()? mint]) {
  final id = (mint ?? const Uuid().v4)();
  return isClientRequestId(id) ? id : const Uuid().v4();
}
