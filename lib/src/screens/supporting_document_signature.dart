import 'package:flutter/material.dart';

import '../config/signature.dart';
import '../i18n/text_scope.dart';
import '../widgets/ui_button.dart';
import '../widgets/signature_pad.dart';
import '../widgets/signature_pad_parts.dart';

// The sign-on-screen half of a supporting document: the pad, and one button
// that keeps what was drawn. The button stays disabled until there is real
// ink, so nobody saves a dot. MIRRORS the web SDK's SupportingDocumentSignature.
// The wording is fixed: only the texts in the shared customisable contract go
// through the text catalogue.

class SupportingDocumentSignature extends StatefulWidget {
  const SupportingDocumentSignature({
    super.key,
    required this.label,
    required this.saving,
    required this.onSave,
    this.onUploadInstead,
    this.initial,
  });

  final String label;
  final bool saving;

  /// The signature being edited, when there is one.
  final SignatureDrawing? initial;
  final ValueChanged<SignatureDrawing> onSave;

  /// Offered when the workflow also takes a photo of a signature on paper.
  final VoidCallback? onUploadInstead;

  @override
  State<SupportingDocumentSignature> createState() =>
      _SupportingDocumentSignatureState();
}

class _SupportingDocumentSignatureState
    extends State<SupportingDocumentSignature> {
  late SignatureDrawing? _drawing = widget.initial;

  @override
  Widget build(BuildContext context) {
    final ready = _drawing?.hasSignature ?? false;
    final t = context.verificationText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SignaturePad(
          label: t('supportingDocuments.signature.padLabel',
              vars: {'document': widget.label}),
          hint: t('supportingDocuments.signature.hint'),
          clearLabel: t('supportingDocuments.signature.clear'),
          enabled: !widget.saving,
          initial: widget.initial,
          onChanged: (drawing) => setState(() => _drawing = drawing),
        ),
        const SizedBox(height: 8),
        UiButton(
          label: widget.saving
              ? t('supportingDocuments.signature.saving')
              : t('supportingDocuments.signature.save'),
          isLoading: widget.saving,
          onPressed:
              ready && !widget.saving ? () => widget.onSave(_drawing!) : null,
        ),
        if (widget.onUploadInstead != null) ...[
          const SizedBox(height: 8),
          SignatureTextAction(
            label: t('supportingDocuments.signature.uploadInstead'),
            fullWidth: true,
            onPressed: widget.saving ? null : widget.onUploadInstead,
          ),
        ],
      ],
    );
  }
}
