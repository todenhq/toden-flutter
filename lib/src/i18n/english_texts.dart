import 'business_variants.dart';
import 'customisable_texts.dart';
import 'defaults_address_book.dart';
import 'defaults_address_screens.dart';
import 'defaults_bank_account.dart';
import 'defaults_biometric_consent.dart';
import 'defaults_business_documents.dart';
import 'defaults_config.dart';
import 'defaults_contact_attempts.dart';
import 'defaults_contact_delivery.dart';
import 'defaults_contact_whatsapp.dart';
import 'defaults_country_poa.dart';
import 'defaults_language_picker.dart';
import 'defaults_leave.dart';
import 'defaults_liveness.dart';
import 'defaults_presence_guidance.dart';
import 'defaults_screens.dart';
import 'defaults_services.dart';
import 'defaults_contact_code_screen.dart';
import 'defaults_contact_send_by.dart';
import 'defaults_test_contacts.dart';
import 'defaults_test_ids.dart';
import 'defaults_test_result.dart';
import 'defaults_upload_error.dart';
import 'defaults_welcome_variants.dart';
import 'defaults_widgets.dart';

/// Every text this SDK can show by key, with its English wording: the
/// customisable defaults plus the fixed texts. Where two lists hold the same
/// key the earlier list in the resolver's order wins (kDefaultTexts first). The
/// translation pipeline reads this map (tool/dump_english_texts.dart), and
/// every per-language file is built from it.
final Map<String, String> kEnglishTexts = Map.unmodifiable(<String, String>{
  ...kContactDeliveryTexts,
  ...kContactWhatsappTexts,
  ...kLeaveTexts,
  ...kTestResultTexts,
  ...kUploadErrorTexts,
  ...kTestIdsTexts,
  ...kTestContactsTexts,
  ...kContactSendByTexts,
  ...kContactCodeScreenTexts,
  ...kLanguagePickerTexts,
  ...kBankAccountTexts,
  ...kBiometricConsentTexts,
  ...kContactAttemptsTexts,
  ...kWelcomeVariantTexts,
  ...kPresenceGuidanceTexts,
  ...kCountryPoaTexts,
  ...kBusinessDocumentTexts,
  ...kAddressBookTexts,
  ...kConfigTexts,
  ...kServiceTexts,
  ...kScreenTexts,
  ...kLivenessTexts,
  ...kAddressScreenTexts,
  ...kWidgetTexts,
  ...kBusinessVariantTexts,
  ...kDefaultTexts,
});
