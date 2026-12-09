// What the phone shows after "Continue with automatic checks", in the OS's own words.
//
// The OS prompt cannot be retried, so the screen before it says exactly what to
// tap. That depends on the platform, on the Android version, and on whether
// location was already allowed: without it the OS asks for "while using" first,
// and only then for "all the time". Before Android 10 there is no "all the
// time" option at all; allowing location is the whole answer.
//
// In the flow's language: a phone set to that language shows its own prompt
// in it too, so the option to tap is named the way the phone names it. Pure,
// and mirrors the React Native SDK's presence/background-allow-steps.ts;
// change both together.

import '../i18n/translate.dart';

class AllowSteps {
  const AllowSteps({required this.lead, required this.tap});

  final String lead;

  /// The OS's own label for the option to tap.
  final String tap;
}

/// [androidApi] null reads as a current phone.
AllowSteps backgroundAllowSteps({
  required bool isIOS,
  int? androidApi,
  required bool foregroundGranted,
  TextFn t = defaultText,
}) {
  final willAsk = t('presence.background.allow.willAsk');
  if (isIOS) {
    return AllowSteps(
      lead:
          foregroundGranted ? willAsk : t('presence.background.allow.iosTwice'),
      tap: t('presence.background.allow.iosAlways'),
    );
  }
  if (androidApi != null && androidApi < 29) {
    return AllowSteps(lead: willAsk, tap: t('presence.background.allow.allow'));
  }
  if (androidApi == 29) {
    return AllowSteps(
      lead: foregroundGranted
          ? willAsk
          : t('presence.background.allow.android10Twice'),
      tap: t('presence.background.allow.allTheTime'),
    );
  }
  return AllowSteps(
    lead: foregroundGranted
        ? t('presence.background.allow.settings')
        : t('presence.background.allow.settingsAfterFirst'),
    tap: t('presence.background.allow.allTheTime'),
  );
}

/// Shown when the phone's answer could not be seen: where Settings has it.
AllowSteps backgroundSettingsSteps({
  required bool isIOS,
  TextFn t = defaultText,
}) =>
    AllowSteps(
      lead: t('presence.background.allow.didNotAsk'),
      tap: t(isIOS
          ? 'presence.background.allow.always'
          : 'presence.background.allow.allTheTime'),
    );
