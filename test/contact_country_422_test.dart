import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_model.dart';
import 'package:toden_flutter/src/config/contact_engine_send_refusal.dart';
import 'package:toden_flutter/src/services/api_service.dart';
import 'package:toden_flutter/src/services/contact_errors.dart';

// Core answers 422 `phone_country_not_supported` for a country it cannot text.
const message =
    "We can't send a text message code to numbers in this country yet. Please verify another way.";
const body = {'error': 'phone_country_not_supported', 'message': message};
const clock = EngineClock(receivedAtMs: 0);

EngineAnswer refused(int status) => EngineAnswer.http(
      status: status,
      body: body,
      clock: clock,
      error: VerificationApiException(
          statusCode: status, error: 'phone_country_not_supported'),
    );

void main() {
  test('shows the country copy with Core\'s sentence on the phone step', () {
    final error = sendRefusalError(refused(422), false);
    expect(error.key, 'contact.error.countryNotSupported');
    expect(error.serverMessage, message);
    expect(error.source, EngineErrorSource.engine);
  });

  test('the legacy describer words it as the country copy too', () {
    expect(
      describeSendError(const VerificationApiException(
          statusCode: 422, error: 'phone_country_not_supported')),
      'Phone verification is not available for numbers in this country yet.',
    );
  });
}
