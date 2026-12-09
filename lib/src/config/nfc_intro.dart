// What the chip step says BEFORE the read starts: what is about to happen and
// how to hold the document. Most people have never had a phone read a passport
// and do not know the chip is in the cover, so the read waits for them to say
// they are ready. The same wording lives in the web SDK (lib/nfc-intro.ts) and
// React Native (lib/nfcIntro.ts); keep the three in step.

import '../i18n/translate.dart';

enum NfcIntroPlatform { ios, android, other }

/// Passports keep the chip in a cover; cards keep it inside the card.
bool isPassportId(String? idKey) =>
    idKey != null && idKey.toLowerCase().contains('passport');

/// Which glyph a row shows; the view maps these to icons.
enum NfcIntroIcon { camera, passport, card, phone, hold }

class NfcIntroRow {
  const NfcIntroRow(this.icon, this.title, this.caption, {this.done = false});

  final NfcIntroIcon icon;
  final String title;
  final String caption;

  /// Already done (the photo page, read during document capture): a check.
  final bool done;
}

/// The screen, in the shape of the address-monitoring explanation (the same
/// hero, grouped rows and highlighted "before you start" card).
class NfcIntroCopy {
  const NfcIntroCopy({
    required this.title,
    required this.description,
    required this.rows,
    required this.beforeLead,
    required this.beforeTap,
  });

  final String title;
  final String description;
  final List<NfcIntroRow> rows;

  /// The highlighted card under the rows: a small lead, then the action.
  final String beforeLead;
  final String beforeTap;
}

/// Where the phone's reader is: the top edge on an iPhone, mid-back on Android.
String _restCaption(NfcIntroPlatform platform, TextFn t) =>
    t(switch (platform) {
      NfcIntroPlatform.ios => 'nfc.intro.restIphone',
      NfcIntroPlatform.android => 'nfc.intro.restAndroid',
      NfcIntroPlatform.other => 'nfc.intro.restPhone',
    });

/// The intro for this document and phone. The photo page leads either way:
/// done, with a check, when document capture already read the code that
/// unlocks the chip (the usual case), or still to do when it did not
/// ([needsCode]), so the camera opening next is no surprise. In the flow's
/// language ([t]; English by default). The passport and card wordings are
/// whole sentences each, so a language can word them its own way.
NfcIntroCopy nfcIntroCopy({
  required bool passport,
  required NfcIntroPlatform platform,
  required bool needsCode,
  TextFn t = defaultText,
}) {
  return NfcIntroCopy(
    title: t(passport ? 'nfc.intro.title.passport' : 'nfc.intro.title.card'),
    description: t(passport
        ? 'nfc.intro.description.passport'
        : 'nfc.intro.description.card'),
    rows: [
      if (needsCode)
        NfcIntroRow(NfcIntroIcon.camera, t('nfc.intro.scanPhotoPage'),
            t('nfc.intro.codeUnlocksChip'))
      else
        NfcIntroRow(NfcIntroIcon.camera, t('nfc.intro.photoPageScanned'),
            t('nfc.intro.codeUnlocksChip'),
            done: true),
      if (passport)
        NfcIntroRow(NfcIntroIcon.passport, t('nfc.intro.closePassport'),
            t('nfc.intro.layFlat'))
      else
        NfcIntroRow(NfcIntroIcon.card, t('nfc.intro.layCardFlat'),
            t('nfc.intro.flatSurface')),
      NfcIntroRow(
        NfcIntroIcon.phone,
        t(passport ? 'nfc.intro.placeOnCover' : 'nfc.intro.placeOnCard'),
        _restCaption(platform, t),
      ),
      NfcIntroRow(
        NfcIntroIcon.hold,
        t('nfc.intro.holdStill'),
        t(passport ? 'nfc.intro.tryBackCover' : 'nfc.intro.keepStill'),
      ),
    ],
    beforeLead: t('nfc.intro.beforeLead'),
    beforeTap: t('nfc.intro.beforeTap'),
  );
}
