import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/biometric_consent.dart';
import '../config/biometric_consent_flow.dart';
import '../i18n/text_scope.dart' show flowLanguageOf, verificationTextProvider;
import '../i18n/translate.dart' show defaultText;
import '../providers/step_order.dart' show effectiveCountry;
import '../providers/theme_provider.dart' show selfieHandingOverProvider;
import '../providers/verification_provider.dart';
import '../services/api_service.dart';
import '../widgets/ui_spinner.dart';
import 'biometric_consent_screen.dart';

enum _Phase { checking, ask, clear }

/// Stands in front of the flow's first face capture (the liveness step, which
/// is also the selfie when the liveness check is off). On mount it asks the
/// server whether this session must collect biometric consent; [child] (the
/// camera) mounts only once the answer is no (or no answer came), or once the
/// person has agreed and the server has recorded it. Every flow that captures
/// a face passes through here, resumed sessions included.
/// config/biometric_consent_flow.dart holds the outcomes.
class BiometricConsentGate extends ConsumerStatefulWidget {
  const BiometricConsentGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<BiometricConsentGate> createState() => _BiometricConsentGateState();
}

class _BiometricConsentGateState extends ConsumerState<BiometricConsentGate> {
  late final VerificationNotifier _flow = ref.read(kYCNotifierProvider.notifier);
  // Blanks the step's header, as on the liveness hand-over: the screen carries its own title.
  late final StateController<bool> _headerBlank = ref.read(selfieHandingOverProvider.notifier);
  late _Phase _phase = hasAgreedInFlow(_flow, ref.read(kYCNotifierProvider).sessionId) ? _Phase.clear : _Phase.checking;
  BiometricConsentCheck? _check;
  bool _sending = false;
  bool _failed = false;

  String get _step => biometricConsentStepOf(enableLiveness: ref.read(verificationConfigProvider).enableLiveness);

  @override
  void initState() {
    super.initState();
    if (_phase == _Phase.checking) _askServer();
  }

  @override
  void dispose() {
    // After the teardown: a provider may not change while the tree is being torn down.
    if (_phase == _Phase.ask) Future.microtask(() => _setHeaderBlank(false));
    super.dispose();
  }

  void _setHeaderBlank(bool blank) {
    try {
      _headerBlank.state = blank;
    } catch (_) {
      // The flow's scope is already gone.
    }
  }

  bool _onRefusal(Object error) {
    // A closed flow's notifier refuses writes: nobody is left to tell.
    try {
      return _flow.endOnSessionRefusal(error);
    } catch (_) {
      return false;
    }
  }

  Future<void> _askServer() async {
    final config = ref.read(verificationConfigProvider);
    final state = ref.read(kYCNotifierProvider);
    final document = consentDocumentOf(
      country: effectiveCountry(config, state),
      idType: state.selectedIdType?.key,
      front: state.mediaIds.documentFront,
      back: state.mediaIds.documentBack,
    );
    final outcome = await checkBiometricConsent(
      check: () => _flow.api.biometricConsentCheck({
        if (state.sessionId != null) 'sessionId': state.sessionId,
        'step': _step,
        if (document != null) 'document': document,
      }),
      onRefusal: _onRefusal,
    );
    if (!mounted) return;
    switch (outcome) {
      case ConsentAsk(:final check):
        // After this frame: a provider must not change while the tree builds.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _phase == _Phase.ask) _setHeaderBlank(true);
        });
        setState(() {
          _check = check;
          _phase = _Phase.ask;
        });
      case ConsentSkip():
        setState(() => _phase = _Phase.clear);
      case ConsentDeclined():
        // The flow moves to its declined screen; nothing to do here.
        break;
    }
  }

  Future<void> _agree(BiometricConsentCopy copy) async {
    final check = _check;
    if (_sending || check == null) return;
    setState(() {
      _sending = true;
      _failed = false;
    });
    final config = ref.read(verificationConfigProvider);
    final sessionId = ref.read(kYCNotifierProvider).sessionId;
    final english = biometricConsentCopy(defaultText, check.retentionMonths);
    final outcome = await agreeToBiometricConsent(
      agree: () => _flow.api.biometricConsentAgree({
        if (sessionId != null) 'sessionId': sessionId,
        'textVersion': kBiometricConsentTextVersion,
        'text': copy.text,
        'locale': consentLocale(flowLanguageOf(config), copy, english),
        'step': _step,
      }),
      onRefusal: _onRefusal,
    );
    if (!mounted) return;
    if (outcome == ConsentAgreeOutcome.given) {
      rememberAgreedInFlow(_flow, sessionId);
      _setHeaderBlank(false);
    }
    setState(() {
      _sending = false;
      if (outcome == ConsentAgreeOutcome.given) _phase = _Phase.clear;
      _failed = outcome == ConsentAgreeOutcome.failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _Phase.clear:
        return widget.child;
      case _Phase.checking:
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: SizedBox(width: 32, height: 32, child: UiSpinner())),
        );
      case _Phase.ask:
        final t = ref.watch(verificationTextProvider);
        final copy = biometricConsentCopy(t, _check?.retentionMonths);
        return BiometricConsentScreen(
          copy: copy,
          policyUrl: _check?.policyUrl,
          sending: _sending,
          errorMessage: _failed ? t(kBiometricConsentErrorKey) : null,
          onAgree: () => _agree(copy),
        );
    }
  }
}
