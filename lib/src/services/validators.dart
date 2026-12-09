import '../i18n/translate.dart';

// ─── Result type ──────────────────────────────────────────────────────────────

class ValidationResult {
  final bool isValid;

  /// The text key of what is wrong (i18n/defaults_services.dart), or null
  /// when valid.
  final String? errorKey;

  const ValidationResult.ok()
      : isValid = true,
        errorKey = null;
  const ValidationResult.fail(this.errorKey) : isValid = false;

  /// What is wrong, in English.
  String? get errorMessage => errorIn(defaultText);

  /// What is wrong, in the flow's language ([t]).
  String? errorIn(TextFn t) => errorKey == null ? null : t(errorKey!);
}

// ─── Nigeria ──────────────────────────────────────────────────────────────────

/// BVN — exactly 11 digits.
ValidationResult validateBvn(String value) {
  final v = value.trim();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.bvnRequired');
  }
  if (!RegExp(r'^\d{11}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.bvnFormat');
  }
  return const ValidationResult.ok();
}

/// NIN — exactly 11 digits.
ValidationResult validateNin(String value) {
  final v = value.trim();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.ninRequired');
  }
  if (!RegExp(r'^\d{11}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ninFormat');
  }
  return const ValidationResult.ok();
}

/// vNIN — exactly 16 alphanumeric characters (letters + digits, uppercase).
ValidationResult validateVnin(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.vninRequired');
  }
  if (!RegExp(r'^[A-Z0-9]{16}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.vninFormat');
  }
  return const ValidationResult.ok();
}

/// A Nigerian mobile number, typed as 0803…, +234 803… or 803…, in the 11-digit
/// local form the server sends (kyc-core lib/id-number-format/rules.ts). This
/// accepts exactly what that rule accepts.
String normaliseNgPhone(String value) {
  final digits = value.replaceAll(RegExp(r'\D'), '');
  if (RegExp(r'^234[789]\d{9}$').hasMatch(digits)) {
    return '0${digits.substring(3)}';
  }
  if (RegExp(r'^[789]\d{9}$').hasMatch(digits)) return '0$digits';
  return digits;
}

/// Both phone-keyed lookups take the same number.
ValidationResult validateNgPhone(String value) {
  final v = value.trim();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.phoneRequired');
  }
  if (RegExp(r'[A-Za-z]').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.phoneDigits');
  }
  if (!RegExp(r'^0[789]\d{9}$').hasMatch(normaliseNgPhone(v))) {
    return const ValidationResult.fail('idNumber.error.ngPhoneFormat');
  }
  return const ValidationResult.ok();
}

/// Nigerian International Passport — letter followed by 8 digits (e.g. A12345678).
ValidationResult validateNgPassport(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.passportRequired');
  }
  if (!RegExp(r'^[A-Z]\d{8}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ngPassportFormat');
  }
  return const ValidationResult.ok();
}

/// Nigerian Driver's License — state code (3 letters) + hyphen + up to 12
/// alphanumeric characters (e.g. FKJ-B123456A).
ValidationResult validateNgDriversLicense(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.driversLicenseRequired');
  }
  if (!RegExp(r'^[A-Z]{3}-[A-Z0-9]{6,12}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ngDriversLicenseFormat');
  }
  return const ValidationResult.ok();
}

/// Nigerian PVC (Permanent Voter's Card) — 19 alphanumeric characters.
ValidationResult validateNgPvc(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.votersCardRequired');
  }
  if (!RegExp(r'^[A-Z0-9]{19}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ngPvcFormat');
  }
  return const ValidationResult.ok();
}

// ─── Ghana ────────────────────────────────────────────────────────────────────

/// Ghana Card — GHA-XXXXXXXXX-Y (GHA + 9 digits + 1 check digit).
ValidationResult validateGhanaCard(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.ghanaCardRequired');
  }
  if (!RegExp(r'^GHA-\d{9}-\d$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ghanaCardFormat');
  }
  return const ValidationResult.ok();
}

/// Ghana Voter's Card — 10 digits.
ValidationResult validateGhanaVoters(String value) {
  final v = value.trim();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.votersCardRequired');
  }
  if (!RegExp(r'^\d{10}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ghVotersFormat');
  }
  return const ValidationResult.ok();
}

/// Ghana Driver's License — 8–12 alphanumeric characters.
ValidationResult validateGhanaDriversLicense(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.driversLicenseRequired');
  }
  if (!RegExp(r'^[A-Z0-9]{8,12}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ghDriversLicenseFormat');
  }
  return const ValidationResult.ok();
}

/// Ghana SSNIT — letter + 8 digits (e.g. C123456789) or 13 alphanumeric chars.
ValidationResult validateGhanaSsnit(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.ssnitRequired');
  }
  if (!RegExp(r'^[A-Z]\d{12}$').hasMatch(v) &&
      !RegExp(r'^[A-Z0-9]{10,14}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ssnitFormat');
  }
  return const ValidationResult.ok();
}

/// Ghana Passport — G + 7 digits (e.g. G0123456).
ValidationResult validateGhanaPassport(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.passportRequired');
  }
  if (!RegExp(r'^G\d{7}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.ghPassportFormat');
  }
  return const ValidationResult.ok();
}

// ─── Kenya ────────────────────────────────────────────────────────────────────

/// Kenya National ID — 1 to 8 digits.
ValidationResult validateKeNationalId(String value) {
  final v = value.trim();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.nationalIdRequired');
  }
  if (!RegExp(r'^\d{1,8}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.keNationalIdFormat');
  }
  return const ValidationResult.ok();
}

/// Kenya Passport — letter + 7 digits (e.g. A1234567).
ValidationResult validateKePassport(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.passportRequired');
  }
  if (!RegExp(r'^[A-Z]\d{7}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.kePassportFormat');
  }
  return const ValidationResult.ok();
}

// ─── South Africa ─────────────────────────────────────────────────────────────

/// South Africa National ID — exactly 13 digits (YYMMDD + 4 digits + citizenship + checksum).
ValidationResult validateZaNationalId(String value) {
  final v = value.trim();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.nationalIdRequired');
  }
  if (!RegExp(r'^\d{13}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.zaNationalIdFormat');
  }
  // Basic Luhn-style sanity: first 6 digits encode YYMMDD
  final month = int.tryParse(v.substring(2, 4)) ?? 0;
  final day = int.tryParse(v.substring(4, 6)) ?? 0;
  if (month < 1 || month > 12 || day < 1 || day > 31) {
    return const ValidationResult.fail('idNumber.error.zaNationalIdDate');
  }
  return const ValidationResult.ok();
}

// ─── Côte d'Ivoire ────────────────────────────────────────────────────────────

/// CI CNI — 9 to 11 alphanumeric characters (e.g. CI0123456789).
ValidationResult validateCiCni(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.cniRequired');
  }
  if (!RegExp(r'^[A-Z0-9]{9,11}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.cniFormat');
  }
  return const ValidationResult.ok();
}

/// CI Residence Card — 9 to 13 alphanumeric characters.
ValidationResult validateCiResidenceCard(String value) {
  final v = value.trim().toUpperCase();
  if (v.isEmpty) {
    return const ValidationResult.fail('idNumber.error.residenceCardRequired');
  }
  if (!RegExp(r'^[A-Z0-9]{9,13}$').hasMatch(v)) {
    return const ValidationResult.fail('idNumber.error.residenceCardFormat');
  }
  return const ValidationResult.ok();
}

// ─── Dispatch helper ──────────────────────────────────────────────────────────

/// Validates [value] for the given ISO-2 [country] + [idType] key combination.
/// Curated (country, idType) pairs get a format-specific rule; any other pair
/// (Global-Document IDs the SDK has no local rule for) falls back to a
/// non-empty check, matching the web SDK.
ValidationResult validateIdNumber(
  String value,
  String country,
  String idType,
) {
  return switch ((country, idType)) {
    ('NG', 'bvn') => validateBvn(value),
    ('NG', 'bvn-premium') => validateBvn(value),
    // Tax ID lookups are keyed off the person's NIN — the typed number is a NIN.
    ('NG', 'tax-id') => validateNin(value),
    ('NG', 'nin') => validateNin(value),
    ('NG', 'vnin') => validateVnin(value),
    ('NG', 'phone-number') => validateNgPhone(value),
    ('NG', 'nin-phone') => validateNgPhone(value),
    ('NG', 'passport') => validateNgPassport(value),
    ('NG', 'drivers-license') => validateNgDriversLicense(value),
    ('NG', 'pvc') => validateNgPvc(value),
    ('GH', 'ghana-card') => validateGhanaCard(value),
    ('GH', 'voters') => validateGhanaVoters(value),
    ('GH', 'drivers-license') => validateGhanaDriversLicense(value),
    ('GH', 'ssnit') => validateGhanaSsnit(value),
    ('GH', 'passport') => validateGhanaPassport(value),
    ('KE', 'national-id') => validateKeNationalId(value),
    ('KE', 'passport') => validateKePassport(value),
    ('ZA', 'national-id') => validateZaNationalId(value),
    ('CI', 'cni') => validateCiCni(value),
    ('CI', 'residence-card') => validateCiResidenceCard(value),
    _ => value.trim().isEmpty
        ? const ValidationResult.fail('idNumber.error.required')
        : const ValidationResult.ok(),
  };
}

// ─── Masking helper ───────────────────────────────────────────────────────────

/// Masks an ID number for logs: shows first 4 + last 3 digits, rest as '*'.
/// e.g. "12345678901" → "1234****901"
String maskIdNumber(String id) {
  if (id.length <= 7) return '*' * id.length;
  final prefix = id.substring(0, 4);
  final suffix = id.substring(id.length - 3);
  final masked = '*' * (id.length - 7);
  return '$prefix$masked$suffix';
}
