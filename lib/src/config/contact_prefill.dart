import 'phone_seed.dart';

/// A phone number the contact step opens on (the one the organisation passed
/// as `userData.phone`, 2026-11-30), as E.164, with whether it can be sent to
/// as it stands. Empty and invalid when there is none or it cannot be read.
/// Mirrors the web and React Native SDKs' `seededPhone`.
({String e164, bool valid}) seededPhone(String? value, String fallbackIso) {
  final raw = value?.trim() ?? '';
  if (raw.isEmpty) return (e164: '', valid: false);
  final seed = splitPhoneSeed(raw, fallbackIso);
  if (seed.iso == null || seed.digits.isEmpty) return (e164: '', valid: false);
  final dial = raw.replaceAll(RegExp(r'\D'), '');
  return (e164: '+$dial', valid: phoneDigitsValid(seed.digits, seed.iso!));
}
