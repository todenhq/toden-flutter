// The language picker in the flow's header (widgets/language_picker.dart). Not
// customisable, so resolveText reads them as a fallback. Mirrors the React
// Native SDK's i18n/fixed/flow.ts `welcome.language.*` (keys and wording, byte
// for byte), so the translations made for it apply here too.

const Map<String, String> kLanguagePickerTexts = {
  'welcome.language.title': 'Language',
  'welcome.language.change': 'Change language, now {language}',
  'welcome.language.search': 'Search languages',
  'welcome.language.noMatch': 'No language matches your search',
  'welcome.language.close': 'Close language picker',
};
