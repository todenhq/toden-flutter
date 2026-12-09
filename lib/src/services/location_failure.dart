import '../i18n/translate.dart';

// ─── Why a fix could not be taken ────────────────────────────────────────────
//
// A refused permission, a phone that cannot place itself (location switched
// off, no provider), and a fix that took longer than the window are three
// different problems with three different remedies, and one line telling
// everybody to "allow location access" sent people to a permission that was
// already granted. Mirrors the web SDK's LocationFailure and the RN SDK's.

enum LocationFailure { denied, unavailable, timeout, unsupported }

/// The message for [reason], in the flow's language ([t]). Placing the pin by
/// hand always works, so every line says so rather than leaving the applicant
/// stuck. Null (a failure the cache never recorded) reads as unsupported. The
/// keys are the web SDK's (address-search.ts); the wording is this SDK's own.
String locationFailureMessage(LocationFailure? reason,
        [TextFn t = defaultText]) =>
    t(switch (reason) {
      LocationFailure.denied => 'address.location.denied',
      LocationFailure.unavailable => 'address.location.unavailable',
      LocationFailure.timeout => 'address.location.timeout',
      LocationFailure.unsupported || null => 'address.location.unsupported',
    });
