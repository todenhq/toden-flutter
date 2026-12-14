import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/sample_documents.dart';
import '../config/theme.dart';
import '../i18n/text_scope.dart';
import '../providers/verification_provider.dart';
import '../services/api_service.dart';
import 'icons/icons.dart';
import 'sheet_parts.dart';
import 'themed_sheet.dart';
import 'ui_button.dart';
import 'sheet_bar.dart' show UiSheetTitleMarker;

// ─── "Use a sample document" ─────────────────────────────────────────────────
//
// Beside a document input, in Sandbox only (the server's list is refused
// anywhere else, and this draws nothing). One sample for the input is used at
// once; more open a small sheet in the chip intro's language. A secondary
// action: the capture stays the screen's main one. Mirrors the web SDK's
// components/SampleDocumentAction.tsx.

// One list per API client: the samples change only with a server deploy.
final Expando<Future<List<SampleDocument>>> _lists = Expando('sampleDocuments');

Future<List<SampleDocument>> _listFor(VerificationApiService api) {
  return _lists[api] ??= api.sampleDocuments().catchError((Object _) {
    // A failed list offers nothing and is asked again next time.
    _lists[api] = null;
    return const <SampleDocument>[];
  });
}

class SampleDocumentAction extends ConsumerStatefulWidget {
  const SampleDocumentAction({
    super.key,
    required this.type,
    required this.onPick,
    this.passport = false,
    this.document,
    this.documents = const [],
    this.withBack = false,
    this.disabled = false,
  });

  /// The upload type the input makes (`document_front`, `proof_of_address`…).
  final String type;

  /// The front of a passport: the passport page, not an ID card.
  final bool passport;

  /// The specific document asked for (a proof of address kind, a supporting
  /// document's key): only a sample that is that document is offered.
  final String? document;

  /// Any of these documents, for an input that takes one of several: a
  /// company document group, whose ticked documents are alternatives.
  final List<String> documents;

  /// Picked for an ID card's front, the matching back comes too, second.
  final bool withBack;
  final bool disabled;
  final void Function(List<PickedSample> picked) onPick;

  @override
  ConsumerState<SampleDocumentAction> createState() => _SampleDocumentActionState();
}

class _SampleDocumentActionState extends ConsumerState<SampleDocumentAction> {
  List<SampleDocument> _samples = const [];
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    final environment = ref.read(kYCNotifierProvider).serverConfig.environment;
    if (!sampleDocumentsOffered(environment)) return;
    _listFor(ref.read(kYCNotifierProvider.notifier).api).then((list) {
      if (mounted) setState(() => _samples = list);
    });
  }

  Future<void> _use(SampleDocument sample) async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final api = ref.read(kYCNotifierProvider.notifier).api;
      final back = widget.withBack ? backSampleFor(_samples, sample) : null;
      final picked = await Future.wait([sample, if (back != null) back].map(api.downloadSample));
      if (!mounted) return;
      setState(() => _loading = false);
      widget.onPick(picked);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _start(List<SampleDocument> fitting) async {
    if (fitting.length == 1) return _use(fitting.first);
    final chosen = await showUiSheet<SampleDocument>(
      context,
      builder: (sheetContext) => _SamplePicker(samples: fitting),
    );
    if (chosen != null && mounted) await _use(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final environment = ref.watch(kYCNotifierProvider.select((s) => s.serverConfig.environment));
    final fitting = sampleDocumentsOffered(environment)
        ? samplesForInput(_samples, widget.type,
            passport: widget.passport, document: widget.document, documents: widget.documents)
        : const <SampleDocument>[];
    if (fitting.isEmpty) return const SizedBox.shrink();
    final t = context.verificationText;
    return Padding(
      padding: const EdgeInsets.only(top: UiSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiButton.ghost(
            label: t('uploadDocument.sample.use'),
            leadingIcon: const UiIcon(UiIcons.flaskConical, size: 18),
            isLoading: _loading,
            onPressed: widget.disabled || _loading ? null : () => _start(fitting),
          ),
          if (_failed)
            Semantics(
              liveRegion: true,
              child: Text(
                t('uploadDocument.sample.failed'),
                textAlign: TextAlign.center,
                style: context.myazaText.bodySmall.copyWith(color: UiColors.error),
              ),
            ),
        ],
      ),
    );
  }
}

/// The small sheet of samples, when more than one fits the input.
class _SamplePicker extends StatelessWidget {
  const _SamplePicker({required this.samples});
  final List<SampleDocument> samples;

  @override
  Widget build(BuildContext context) {
    final t = context.verificationText;
    final colors = context.myazaColors;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        // The body scrolls under the sheet's pinned bar (2026-12-12).
        child: SheetBodyPadding(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiSheetTitleMarker(
              title: t('uploadDocument.sample.pickerTitle'),
              child: Semantics(header: true, child: Text(t('uploadDocument.sample.pickerTitle'), style: context.myazaText.heading2)),
            ),
            const SizedBox(height: UiSpacing.xs),
            Text(t('uploadDocument.sample.pickerBody'), style: context.myazaText.body.copyWith(color: colors.textSecondary)),
            const SizedBox(height: UiSpacing.md),
            SheetCard(
              children: [
                for (var i = 0; i < samples.length; i++)
                  SheetRow(
                    first: i == 0,
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(UiRadius.xs),
                      child: Image.network(
                        samples[i].imageUrl,
                        width: 56,
                        height: 56,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                        errorBuilder: (_, __, ___) => const SizedBox(width: 56, height: 56),
                      ),
                    ),
                    title: samples[i].label,
                    onTap: () => Navigator.of(context).pop(samples[i]),
                  ),
              ],
            ),
            const SizedBox(height: UiSpacing.sm),
            UiButton.ghost(
              label: t('common.cancel'),
              labelColor: colors.textSecondary,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      )),
    );
  }
}
