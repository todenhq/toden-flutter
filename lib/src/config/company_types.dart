// ─── The company type picker ─────────────────────────────────────────────────
//
// The server keeps a free catalogue of each register country's company types,
// in their own local names (`GET /business/company-types?country=XX`). Where
// the country has some, the details screen's company type is a choice of them
// plus "Other", which opens a text box; where it has none (or the catalogue
// cannot be reached), the field stays the text box it always was. The labels
// are shown and sent exactly as served, never translated. Whether the field is
// required is unchanged: the workflow and a register gap decide that.
//
// Mirrors the web SDK's lib/company-types.ts and the RN SDK's
// config/companyTypes.ts. Change all three together.

/// The "Other" option's value: no served label can be this.
const String companyTypeOther = '\u0000other';

/// The served list: strings only, trimmed, non-empty, each once. Anything
/// else (a missing or malformed answer) is an empty list.
List<String> parseCompanyTypes(Object? body) {
  if (body is! Map) return const [];
  final served = body['companyTypes'];
  if (served is! List) return const [];
  final labels = <String>{};
  for (final v in served) {
    if (v is! String) continue;
    final label = v.trim();
    if (label.isNotEmpty) labels.add(label);
  }
  return List.unmodifiable(labels);
}

/// The register country the catalogue is asked about: the ISO-2 code, never
/// a region (CA-BC asks for CA). Empty when there is none.
String companyTypesCountry(String? country) {
  final code = (country ?? '').trim().split('-').first.toUpperCase();
  return RegExp(r'^[A-Z]{2}$').hasMatch(code) ? code : '';
}

// One answer per country for the life of the app: the catalogue does not
// change while somebody fills in a form. Only a non-empty list is kept. A
// failed read, or an empty one (a body that is not the list, such as an
// error the API client did not throw on), is forgotten once it settles, so
// the next screen asks again. A read still in flight is shared, so screens
// mounting together ask once.
final Map<String, Future<List<String>>> _cache = {};

/// The country's company types, read once per country; empty on any error.
Future<List<String>> loadCompanyTypes(
  Future<List<String>> Function(String country) fetchTypes,
  String? country,
) {
  final code = companyTypesCountry(country);
  if (code.isEmpty) return Future.value(const []);
  final known = _cache[code];
  if (known != null) return known;
  late final Future<List<String>> pending;
  pending = Future(() => fetchTypes(code))
      .catchError((Object _) => const <String>[])
      .then((types) {
    if (types.isEmpty && identical(_cache[code], pending)) _cache.remove(code);
    return types;
  });
  _cache[code] = pending;
  return pending;
}

/// Forget every country's answer (tests).
void clearCompanyTypesCache() => _cache.clear();

/// The listed type a value names, compared without case, or null.
String? listedCompanyType(String value, List<String> types) {
  final wanted = value.trim().toLowerCase();
  if (wanted.isEmpty) return null;
  for (final type in types) {
    if (type.toLowerCase() == wanted) return type;
  }
  return null;
}

/// Which option the picker shows: "Other" once chosen, else the listed type
/// the value names, else "Other" for a value no type matches (typed before,
/// or the register's own wording), else nothing.
String? companyTypeSelection(
    String value, List<String> types, bool otherChosen) {
  if (otherChosen) return companyTypeOther;
  final listed = listedCompanyType(value, types);
  if (listed != null) return listed;
  return value.trim().isNotEmpty ? companyTypeOther : null;
}

/// The company type after an option is chosen. A listed type is stored as
/// its exact label. "Other" keeps text that names no listed type (it is
/// already the applicant's own) and otherwise starts empty, for them to type.
({String value, bool other}) companyTypeAfterPick(
    String option, String current, List<String> types) {
  if (option != companyTypeOther) return (value: option, other: false);
  return (
    value: listedCompanyType(current, types) == null ? current : '',
    other: true,
  );
}
