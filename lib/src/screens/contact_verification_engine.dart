part of 'contact_verification_screen.dart';

// ─── Contact verification: the engine's answers on the screen ────────────────
//
// What the screen does with each reduced engine step, the primary button's
// action, the sends the engine itself asks for and the focus hand-off. Split
// out of the calls for the 200-line rule. One rule for checks and resends
// (design 1.2 "Checks and resends", identical on web and RN): a check may run
// while a resend is out; a send the engine asks for waits for a check in
// flight and then runs once; the person's own sends wait for everything.

extension _ContactVerificationEngine on _ContactVerificationScreenState {
  /// A reduced send, resend or status answer, applied to the screen.
  void _applyEngine(EngineStep step, EngineView view, EngineCall call) {
    if (!mounted) return;
    final settings = _settings;
    final config = ref.read(verificationConfigProvider);
    _rebuild(() {
      if (step.clearCode) {
        // A new code: the challenge, its expiry and its length, an empty
        // field remounted (and focused by its own autofocus when enabled).
        _challengeId = view.challengeId;
        _expiresAt = DateTime.tryParse(view.expiresAt ?? '');
        _sentCodeLength = sentCodeLength(view.codeLength, settings.codeLength);
        _code = '';
        _codeUsedUp = false;
        _sends++;
      } else if (view.isEngine && view.expiresAt != null) {
        _expiresAt = DateTime.tryParse(view.expiresAt!);
      }
      if (call != EngineCall.status) {
        _error = engineErrorText(
          _engine.state.error,
          t: textFnFor(config),
          texts: config.texts,
          language: config.language,
          orgName: contactOrgName(
            ref.read(kYCNotifierProvider).serverConfig.branding?.companyName,
            config.appearance?.companyName,
          ),
          smsOffered: settings.smsFallback,
          nowMs: _engine.nowMs,
        );
      }
    });
    // The engine panel gives way to 4.5.0's, and the resend control with it:
    // focus goes to the code field rather than the top of the sheet (A11Y-05).
    if (step.effect == EngineEffect.fallbackSend) {
      _focus.afterFallbackSend = true;
      _afterFrame(() => _focus.handOff(fieldEnabled: true));
    }
    if (step.effect == EngineEffect.fallbackSend ||
        step.effect == EngineEffect.freshSend) {
      _engineSend();
    }
  }

  void _afterFrame(VoidCallback fn) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) fn();
      });

  /// A send the engine asked for (a resend 404 `feature_unavailable` or
  /// 410). Behind a check in flight it is queued for this challenge and runs
  /// once that check has answered, or is dropped after 15 s (SEC-14).
  void _engineSend() {
    if (_checking) return _queuedSend.queue(_challengeId);
    _send(forEngine: true);
  }

  /// The check answered without verifying the code or ending the session
  /// (either clears the queue): the queued send runs once, unless the
  /// challenge on screen has changed meanwhile.
  void _runQueuedSend() {
    final queued = _queuedSend.take();
    if (queued != null && mounted && queued == _challengeId) {
      _send(forEngine: true);
    }
  }

  /// The primary button's action for the current state, or null to disable.
  VoidCallback? _submitAction(EngineView? engine, bool hasChallenge) {
    if (_busy) return null;
    final verify = _canVerify ? () => _check(_code) : null;
    // Verify may run beside a resend or its retry.
    if (engine?.primary == PrimaryAction.verify) return verify;
    // A send or resend the person taps waits for every request (SEC-01).
    if (_blocked) return null;
    if (!hasChallenge) return _canSend ? _send : null;
    if (engine == null) return _codeUsedUp ? () => _resend(null) : verify;
    return switch (engine.primary) {
      PrimaryAction.sendNew => _canSend ? _sendNew : null,
      PrimaryAction.resendNew =>
        engine.resend == ResendState.ready ? _engine.resend : null,
      _ => verify,
    };
  }

  /// "Send a new code" tapped. With a code already on screen it is the person
  /// asking again (drop-off insights), recorded before the send as on web and
  /// RN; the flag-off path records it through [_resend].
  void _sendNew() {
    if (!_canSend || _blocked) return;
    if (_challengeId != null) {
      recordJourneyEvent('code_resent', detail: widget.channel);
    }
    _send();
  }

  /// The resend control emptied while a screen reader was on it, or the
  /// send a resend 404 fell back to has answered.
  void _handOffFocus() => _focus.handOff(fieldEnabled: !_busy && !_codeLocked);

  /// Core named a wait for the number on screen (a send limit, 429): Send,
  /// "Send a new code" and both WhatsApp choice buttons wait for it, as on
  /// web and RN. A different number is not held.
  bool get _sendHeld =>
      _engine.view.errorWaitSeconds != null && _heldFor == _destination;

  /// The wait's live words, or null when nothing is held.
  String? _liveWaitText() {
    if (!_sendHeld) return null;
    final config = ref.read(verificationConfigProvider);
    return engineErrorText(_engine.state.error,
        t: textFnFor(config), language: config.language, nowMs: _engine.nowMs);
  }

  /// The wait ran out, or the person changed the number: its alert goes.
  void _followSendWait() {
    final held = _sendHeld;
    if (_wasHeld && !held) _afterFrame(() => _rebuild(() => _error = null));
    _wasHeld = held;
  }
}
