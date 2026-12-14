import 'package:flutter/material.dart';

import '../config/document_capture_check.dart';
import '../config/id_types.dart' show countryLabel;
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../i18n/translate.dart' show TextFn, defaultText;
import 'country_flag.dart';
import 'icons/icons.dart';
import 'themed_sheet.dart';
import 'ui_button.dart';
import 'sheet_bar.dart' show UiSheetTitleMarker;

// ─── A document from another country, in a sheet ─────────────────────────────
//
// The capture check said the document was issued in another country than the
// one picked (config/document_capture_check.dart). It is put to the applicant
// in the house sheet, not under the photos (user request 2026-12-01): the
// photos are fine, the question is which country, and a sheet asks it with
// the room to show both. The document's flag leads, large and ringed in its
// own colour; under the title a comparison sets the country picked beside the
// one the document names; then the actions, one primary.
//
// Put away without an answer, the review keeps a one-line reminder with "See
// options" (WrongCountryReminder), so the question is never lost.
//
// Mirrors the web SDK's steps/WrongCountrySheet.tsx and the React Native SDK's
// screens/document/WrongCountrySheet.tsx.

/// What the applicant chose in the sheet.
enum WrongCountryAction { switchCountry, otherDocument, chooseCountry }

/// Everything the sheet and the reminder say. Country fields are ISO codes.
class WrongCountryFacts {
  /// The picked country (ISO alpha-2).
  final String picked;

  /// The country the document names, when the server said.
  final String? detected;

  /// "passport", "driver's licence" or "ID" ([captureDocumentNoun]).
  final String doc;
  final bool uploadOnly;
  final bool canSwitch;
  final bool canChangeCountry;

  const WrongCountryFacts({
    required this.picked,
    required this.detected,
    required this.doc,
    required this.uploadOnly,
    required this.canSwitch,
    required this.canChangeCountry,
  });

  /// The countries' names in [language] (a flow language code).
  String pickedName([String language = 'en']) =>
      countryLabel(picked, language: language);
  String? detectedName([String language = 'en']) =>
      detected == null ? null : countryLabel(detected!, language: language);
  bool get switchOffered => canSwitch && detected != null;

  /// The title, in the language of [t].
  String title(String language, [TextFn t = defaultText]) => wrongCountryTitle(
        doc: doc,
        picked: pickedName(language),
        detected: detectedName(language),
        t: t,
      );
}

/// Opens the sheet; null when it is put away without an answer.
Future<WrongCountryAction?> showWrongCountrySheet(BuildContext context, WrongCountryFacts facts) =>
    showUiSheet<WrongCountryAction>(
      context,
      isScrollControlled: true,
      builder: (_) => WrongCountrySheet(facts: facts),
    );

class WrongCountrySheet extends StatelessWidget {
  final WrongCountryFacts facts;

  const WrongCountrySheet({super.key, required this.facts});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final detected = facts.detected;
    final t = context.verificationText;
    final language = context.flowLanguage;
    void choose(WrongCountryAction action) => Navigator.of(context).pop(action);
    final otherDocumentLabel =
        captureOtherDocumentLabel(uploadOnly: facts.uploadOnly, t: t);
    // The country the other document must be from rides on its button.
    final pickedMark = UiFlagMark(country: facts.picked, size: 24);
    final otherDocument = UiButton.outline(
      key: const Key('wrong-country-other-document'),
      label: otherDocumentLabel,
      onPressed: () => choose(WrongCountryAction.otherDocument),
      leadingIcon: pickedMark,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(UiSpacing.lg, UiSpacing.sm, UiSpacing.lg, UiSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The chip intro's opening (2026-12-02): the document's flag in a
          // soft ring, then the title and its line, left-aligned.
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              width: 64 + 24,
              height: 64 + 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.primary.withValues(alpha: 0x14 / 255),
              ),
              child: detected == null
                  ? const _GlobeBadge(size: 64)
                  : UiFlagMark(country: detected, size: 64),
            ),
          ),
          const SizedBox(height: UiSpacing.md),
          UiSheetTitleMarker(
            title: facts.title(language, t),
            child: Semantics(
              header: true,
              child: Text(
                facts.title(language, t),
                style: text.heading2.copyWith(color: colors.textDark),
              ),
            ),
          ),
          const SizedBox(height: UiSpacing.xs),
          Text(
            wrongCountryBody(
              doc: facts.doc,
              picked: facts.pickedName(language),
              detected: facts.detectedName(language),
              canSwitch: facts.switchOffered,
              canChangeCountry: facts.canChangeCountry,
              t: t,
            ),
            style: text.bodyMedium.copyWith(color: colors.textSecondary),
          ),
          if (detected != null) ...[
            const SizedBox(height: 20),
            _Comparison(picked: facts.picked, detected: detected, doc: facts.doc),
          ],
          const SizedBox(height: UiSpacing.lg),
          if (facts.switchOffered) ...[
            UiButton(
              key: const Key('wrong-country-switch'),
              label: captureSwitchCountryLabel(facts.detectedName(language)!, t: t),
              onPressed: () => choose(WrongCountryAction.switchCountry),
              leadingIcon: UiFlagMark(country: detected, size: 24),
            ),
            const SizedBox(height: UiSpacing.sm),
            otherDocument,
          ] else
            // No switch: another document is the one way forward, so it leads.
            UiButton(
              key: const Key('wrong-country-other-document'),
              label: otherDocumentLabel,
              onPressed: () => choose(WrongCountryAction.otherDocument),
              leadingIcon: pickedMark,
            ),
          if (facts.canChangeCountry) ...[
            const SizedBox(height: UiSpacing.sm),
            UiButton.ghost(
              key: const Key('wrong-country-choose-country'),
              label: t('uploadDocument.check.chooseCountry'),
              onPressed: () => choose(WrongCountryAction.chooseCountry),
            ),
          ],
        ],
      ),
    );
  }
}

/// The country picked beside the one the document names, a swap between. Each
/// side is a centred column, so a long name ("Central African Republic")
/// wraps under its flag on a 320pt phone rather than being cut.
class _Comparison extends StatelessWidget {
  final String picked;
  final String detected;
  final String doc;

  const _Comparison({required this.picked, required this.detected, required this.doc});

  static const double _flag = 36;
  static const double _swap = 32;

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return Container(
      padding: const EdgeInsets.all(UiSpacing.md),
      decoration: BoxDecoration(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(UiRadius.lg),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _Side(
              country: picked,
              caption: context.verificationText('uploadDocument.check.youChose'),
              flag: _flag,
            ),
          ),
          Container(
            width: _swap,
            height: _swap,
            // Centred on the flags, not on the whole column.
            margin: const EdgeInsets.only(top: (_flag - _swap) / 2, left: 4, right: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.background,
              border: Border.all(color: colors.border),
            ),
            alignment: Alignment.center,
            child: ExcludeSemantics(child: UiIcon(UiIcons.swapHorizontal, size: 16, color: colors.textSecondary)),
          ),
          Expanded(
            child: _Side(
              country: detected,
              caption: captureYourDocumentCaption(doc, t: context.verificationText),
              flag: _flag,
            ),
          ),
        ],
      ),
    );
  }
}

class _Side extends StatelessWidget {
  final String country;
  final String caption;
  final double flag;

  const _Side({required this.country, required this.caption, required this.flag});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          UiFlagMark(country: country, size: flag),
          const SizedBox(height: UiSpacing.sm),
          Text(caption, textAlign: TextAlign.center, style: text.bodySmall.copyWith(color: colors.textMuted)),
          const SizedBox(height: 2),
          Text(
            context.countryName(country),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: text.label.copyWith(color: colors.textDark, height: 1.3),
          ),
        ],
      ),
    );
  }
}

/// A globe in the organisation's colour, for a document whose country the
/// server did not name.
class _GlobeBadge extends StatelessWidget {
  final double size;

  const _GlobeBadge({required this.size});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, color: colors.primary100),
        alignment: Alignment.center,
        child: UiIcon(UiIcons.globe, size: size * 0.42, color: colors.primary),
      ),
    );
  }
}

/// Left on the review when the sheet is put away without an answer: the
/// question in one line, and "See options" to open the sheet again.
class WrongCountryReminder extends StatelessWidget {
  final WrongCountryFacts facts;
  final VoidCallback onSeeOptions;

  const WrongCountryReminder({super.key, required this.facts, required this.onSeeOptions});

  @override
  Widget build(BuildContext context) {
    final colors = context.myazaColors;
    final text = context.myazaText;
    final detected = facts.detected;
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 4, 12),
        decoration: BoxDecoration(
          color: colors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            detected == null ? const _GlobeBadge(size: 32) : UiFlagMark(country: detected, size: 32),
            const SizedBox(width: UiSpacing.sm + 4),
            Expanded(
              child: Text(
                facts.title(context.flowLanguage, context.verificationText),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.label.copyWith(color: colors.textDark, fontWeight: FontWeight.w600),
              ),
            ),
            UiButton.ghost(
              key: const Key('wrong-country-see-options'),
              label: context.verificationText('uploadDocument.check.seeOptions'),
              fullWidth: false,
              onPressed: onSeeOptions,
            ),
          ],
        ),
      ),
    );
  }
}
