// The bank account step (screens/bank_account_screen.dart). The fields' own
// labels, placeholders and hints come from the server with each country's
// bank list, so they are not here; this is the step's own copy around them.
//
// None of these is customisable: the editor's list stays at its 300 cap (user
// decision 2026-11-29), so the shared contract
// (test/customisable_texts_vectors.json) carries none of them. kBankAccountTexts
// holds them all and resolveText reads it as a fallback.
// kBankAccountTextDefaults is the header, labels and consent row; the rest is
// the country row, the bank list's placeholder and loading line, the load
// error, the Sandbox hint and the field problems.
// Both mirror the web SDK's i18n/groups/bankAccount.ts and welcome-process.ts
// (keys and wording, byte for byte), pinned by bank_account_texts_test.dart.

const Map<String, String> kBankAccountTextDefaults = {
  'bankAccount.title': 'Your bank account',
  'bankAccount.title.business': "Your business's bank account",
  'bankAccount.description': 'The account you want to be paid into. It must be in your name.',
  'bankAccount.description.business':
      "The account the business is paid into. It must be in the business's registered name.",
  'bankAccount.countryLabel': 'Country of the bank account',
  'bankAccount.bankLabel': 'Bank',
  'bankAccount.bankSheetTitle': 'Your bank',
  'bankAccount.note':
      'We check with the bank that this account is in your name. The account number is never shown in full.',
  'bankAccount.note.business':
      "We check with the bank that this account is in the business's registered name. The account number is never shown in full.",
  'bankAccount.skip': 'Skip for now',
  'welcome.process.bankAccount': 'Confirm your bank account',
  'welcome.process.bankAccount.business': "Confirm the business's bank account",
};

const Map<String, String> kBankAccountTexts = {
  ...kBankAccountTextDefaults,
  'bankAccount.country.placeholder': 'Choose a country',
  'bankAccount.country.change': 'Change',
  'bankAccount.country.choose': 'Choose the country of the bank account',
  'bankAccount.country.search': 'Search countries',
  'bankAccount.country.noMatches': 'No countries match',
  'bankAccount.country.selected': 'Selected',
  'bankAccount.country.yourLocation': 'Your location',
  'bankAccount.bank.placeholder': 'Choose your bank',
  'bankAccount.bank.loading': 'Loading banks…',
  'bankAccount.sandbox':
      "Sandbox: Pick any bank. Account numbers ending 0000 match, 1111 are a close match, 2222 are someone else's, 3333 do not exist and 9999 cannot be checked.",
  'bankAccount.error.loadTitle': 'Banks not loaded',
  'bankAccount.error.load': 'We could not load the list of banks. Check your connection and try again.',
  'bankAccount.error.retry': 'Try again',
  'bankAccount.error.chooseBank': 'Choose your bank.',
  // A field the server describes, named in a sentence: `{field}` is its label.
  'bankAccount.field.the': 'the {field}',
  'bankAccount.field.choose': 'Choose {field}',
  'bankAccount.error.choose': 'Choose {field}.',
  'bankAccount.error.enter': 'Enter {field}.',
  'bankAccount.error.enterLength': 'Enter {field}: {length}.',
  'bankAccount.length.exact': '{count} {unit}',
  'bankAccount.length.range': '{min} to {max} {unit}',
  'bankAccount.length.atLeast': 'at least {min} {unit}',
  'bankAccount.length.atMost': 'at most {max} {unit}',
  'bankAccount.unit.digits': 'digits',
  'bankAccount.unit.characters': 'characters',
  // The one field this SDK names itself, for a server older than the served fields.
  'bankAccount.field.accountNumber': 'Account number',
};
