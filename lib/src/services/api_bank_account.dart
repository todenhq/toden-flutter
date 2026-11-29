part of 'api_service.dart';

// ─── Bank account calls ──────────────────────────────────────────────────────
//
// The bank account step's one read (config/bank_account.dart). Split from
// api_service.dart (200-line rule), a `part` so it can reach the
// library-private Dio client and error mapper, like the address calls.

/// `GET /bank-account/banks`: a country's banks, and the fields its banks
/// check for this holder, which the step draws.
class BankListResponse {
  final String country;
  final List<Bank> banks;

  /// Empty from a server older than the served fields.
  final List<BankAccountField> fields;

  const BankListResponse({required this.country, this.banks = const [], this.fields = const []});

  factory BankListResponse.fromJson(Map<String, dynamic> json) => BankListResponse(
        country: json['country'] is String ? json['country'] as String : '',
        banks: json['banks'] is List
            ? [
                for (final row in (json['banks'] as List).whereType<Map>())
                  if (Bank.fromJson(row.cast<String, dynamic>()) case final Bank bank) bank,
              ]
            : const [],
        fields: json['fields'] is List
            ? [
                for (final row in (json['fields'] as List).whereType<Map>())
                  if (BankAccountField.fromJson(row.cast<String, dynamic>()) case final BankAccountField field) field,
              ]
            : const [],
      );
}

extension VerificationApiBankAccount on VerificationApiService {
  /// The banks of [country] and the fields its banks check for a person or a
  /// business ([holder] `person` or `business`).
  Future<BankListResponse> bankAccountBanks(String country, {String holder = 'person'}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/bank-account/banks',
        queryParameters: {'country': country, 'holder': holder},
      );
      return BankListResponse.fromJson(response.data ?? const {});
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }
}
