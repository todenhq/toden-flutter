/// "Switch to {country}", for a document issued in another country than the
/// one picked (user decision 2026-12-01).
///
/// The capture check names the country the document itself names
/// (`issuingCountry`, beside `country: false`). When this flow offers that
/// country, and the same kind of ID in it, the applicant can switch with one
/// tap and keep the photos they just took: Core keeps the reading it made at
/// the check, and the verification reuses it instead of reading (and paying
/// for) the document again. Nothing is captured or uploaded twice.
///
/// Choosing another country by hand gets the same treatment when the country
/// picked is the one the document names: [DocumentCountryHint] carries the ID
/// and the review there, and the provider's `setCountry` restores them.
///
/// Mirrored in the web and React Native SDKs.
library;

import '../providers/step_order.dart';
import '../providers/verification_state.dart';
import 'country_id_types.dart';
import 'document_capture_preview.dart';
import 'id_types.dart';
import 'nin_slip.dart';
import 'verification_config.dart';

/// What "Choose another country" leaves behind, so picking the country the
/// document names keeps the ID and the photos.
class DocumentCountryHint {
  /// ISO alpha-2, upper case: the country the document names.
  final String country;

  /// The same ID, as that country offers it.
  final IdTypeConfig idType;

  /// The review to reopen on. Its sides are already uploaded and checked.
  final DocumentCapturePreview preview;

  const DocumentCountryHint({
    required this.country,
    required this.idType,
    required this.preview,
  });
}

/// The IDs [country] offers in this flow, before a multi-ID plan narrows
/// them: the server's granted rows for the country, narrowed by the
/// workflow's pinned IDs, the NIN beside its slip dropped, and document IDs
/// dropped when Document Intelligence is off. The ID-type picker builds its
/// list from this, so the switch and the picker cannot disagree. Empty while
/// the server config is not ready (a switch is then not offered; the picker
/// keeps its own fallback for an errored config).
List<IdTypeConfig> idTypesOfferedIn(
  VerificationConfig config,
  VerificationState state,
  String country,
) {
  final serverConfig = state.serverConfig;
  if (serverConfig.status != ServerConfigStatus.ready) return const [];
  final pinned = pinnedIdTypesFor(config, country);
  bool allowed(String key) =>
      pinned == null || pinned.isEmpty || pinned.contains(key);
  final available = [
    for (final row in serverConfig.idTypes)
      if (row.country == country && allowed(row.idType))
        resolveIdTypeDefinition(
          country,
          row.idType,
          label: row.label,
          requiresDocumentCapture: row.requiresDocumentCapture,
          scanSides: row.scanSides,
          supportsNfc: row.supportsNfc,
        ),
  ];
  final offered = withoutNinBesideSlip(country, available, (t) => t.key);
  return config.enableDocumentCapture
      ? offered
      : offered.where((t) => !t.requiresDocumentCapture).toList();
}

/// The ID to switch to in [detected], or null when no switch can be offered:
/// the country is locked (or a multi-ID run, whose first check settled it),
/// [detected] is the country already picked or one this flow does not offer,
/// or it does not offer the same kind of ID there.
IdTypeConfig? documentCountrySwitchTarget(
  VerificationConfig config,
  VerificationState state,
  String? detected,
) {
  final code = detected?.toUpperCase();
  final idType = state.selectedIdType;
  if (code == null || code.isEmpty || idType == null) return null;
  if (countryChangeStep(config, state) == null) return null;
  if (code == effectiveCountry(config, state).toUpperCase()) return null;
  final offered = countrySelectOptions(config, state)
      .map((c) => c.toUpperCase())
      .contains(code);
  if (!offered) return null;
  for (final candidate in idTypesOfferedIn(config, state, code)) {
    if (candidate.key == idType.key) return candidate;
  }
  return null;
}
