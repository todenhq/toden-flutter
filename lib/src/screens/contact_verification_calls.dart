part of 'contact_verification_screen.dart';

// ─── Contact verification: the calls ─────────────────────────────────────────
//
// Send, check and the engine's answers, split out of the screen for the
// 200-line rule. A `part` because the calls read and write the screen's own
// state. Every send answer, success or refusal, goes through the phone code
// engine's reducer (config/contact_engine_state.dart), which decides engine
// or legacy mode from the answer: legacy keeps 4.5.0's fields, copy and
// requests exactly (services/contact_errors.dart describeSendError).

/// The refusals of a WhatsApp send that leave SMS as the way on.
const _kWhatsappRefusals = {kWhatsappUnavailableKey, kWhatsappNoticeRefusedKey};

extension _ContactVerificationCalls on _ContactVerificationScreenState {
  /// A press of the main button while WhatsApp is on offer: sends by the
  /// channel on the "Send the code by" row. With WhatsApp ("Send code on
  /// WhatsApp") the press is the opt-in.
  void _choose(String channel) {
    if (!_canSend || _blocked) return;
    _rebuild(() => _via = channel);
    _send(pressedWhatsapp: channel == 'whatsapp');
  }

  /// Resend, optionally switching channel first. Today's link, and the code
  /// panel's other-channel link: "Text me instead" resends the same challenge
  /// by SMS (`/contact/resend` with `switchTo: 'sms'`); "Send code on WhatsApp"
  /// is a press, so a new `/contact/send` with a fresh opt-in.
  /// Before the engine (4.5.0 Core) both are a new send.
  void _resend(String? switchTo) {
    if (switchTo == 'sms' && _engine.state.isEngine) {
      _rebuild(() => _via = 'sms');
      _engine.resend(switchTo: 'sms');
      return;
    }
    recordJourneyEvent('code_resent', detail: widget.channel);
    if (switchTo != null) _rebuild(() => _via = switchTo);
    _send(pressedWhatsapp: switchTo == 'whatsapp');
  }

  /// The engine's resend. A new code out is the person asking again, as a
  /// legacy resend is (drop-off insights).
  Future<EngineAnswer> _engineResend(String id, String requestId,
      String? switchTo, SessionlessResend? sessionless) async {
    final answer = await _api.contactResend(
        challengeId: id,
        sessionId: _sessionId,
        clientRequestId: requestId,
        switchTo: switchTo,
        resendToken: sessionless?.resendToken,
        codeLength: sessionless?.codeLength);
    final status = answer.status;
    if (status != null && status >= 200 && status < 300) {
      recordJourneyEvent('code_resent', detail: widget.channel);
    }
    return answer;
  }

  /// [forEngine]: a send the engine itself asked for (a fallback or fresh
  /// send), which the step's own gate never refuses (design 1.2).
  /// [pressedWhatsapp]: a press of a control labelled "Send code on WhatsApp"
  /// (the main button or the code screen's link), the text Core records as shown. Only
  /// that press carries the opt-in (QA H3): any other new code for a WhatsApp
  /// step ("Send a new code", 4.5.0's "Resend code", the engine's own send)
  /// shows the choice again; without a notice it goes by SMS. A resend of the
  /// code on screen sends no consent: Core keeps the first one.
  Future<void> _send(
      {bool forEngine = false, bool pressedWhatsapp = false}) async {
    if (!_canSend || (!forEngine && _blocked)) return;
    final picked = _via ?? _settings.defaultChannel;
    final pressed = pressedWhatsapp && !forEngine;
    if (picked == 'whatsapp' && !pressed) {
      if (_settings.whatsappNotice != null) {
        _rebuild(() => _rechoose = true);
        return;
      }
      if (forEngine) _via = 'sms';
    }
    // The engine's fallback or fresh send stands in for the person's resend.
    if (forEngine && _challengeId != null) {
      recordJourneyEvent('code_resent', detail: widget.channel);
    }
    _rebuild(() {
      _sending = true;
      _error = null;
      _heldFor = _destination;
      _wrongTint = false;
      if (!forEngine) _rechoose = false;
    });
    final settings = _settings;
    final via = _via ?? settings.defaultChannel;
    EngineAnswer answer;
    try {
      final res = await _api.contactSend(
        channel: widget.channel,
        destination: _destination,
        via: via,
        codeLength: settings.codeLength,
        maxAttempts: settings.maxAttempts,
        sessionId: ref.read(kYCNotifierProvider).sessionId,
        // Consent is per send, with a fresh shownAt, and only from a press
        // of "Send code on WhatsApp".
        consent: _isPhone && pressed
            ? whatsappConsent(via, settings.whatsappNotice, DateTime.now())
            : null,
      );
      _sentChannel = channelFromServer(res.deliveryChannel);
      answer = sendAnswerOf(res, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      // Catch everything: a non-API failure (socket/TLS/parse) must still clear
      // the spinner, otherwise the button stays stuck mid-send with no message.
      answer = sendFailureOf(e, DateTime.now().millisecondsSinceEpoch);
    }
    if (!mounted) return;
    _sending = false;
    final error = answer.error;
    if (error != null && _endsSession(error)) {
      _rebuild(() {});
      return;
    }
    // Core refused WhatsApp for this send and SMS is offered: the row and
    // the button switch to SMS, as the refusal's words point there.
    if (via == 'whatsapp' &&
        error != null &&
        _kWhatsappRefusals.contains(legacySendKey(error)) &&
        settings.smsFallback) {
      _via = 'sms';
    }
    _engine.sendAnswered(answer);
    // It stood in for a resend the person tapped: focus follows the answer.
    if (_focus.afterFallbackSend) {
      _focus.afterFallbackSend = false;
      _afterFrame(_handOffFocus);
    }
  }

  /// The code field takes no code: used up (legacy), or locked by the view.
  bool get _codeLocked {
    final view = _engine.view;
    return view.isEngine
        ? view.codeField != CodeFieldState.enabled
        : _codeUsedUp;
  }

  Future<void> _check(String code) async {
    final value = code.trim();
    // The code this check is for: a resend that lands while it is out makes
    // a used-up answer stale (round 4 decision 1, QA3-01, SEC-13).
    final checkedEpoch = _engine.state.codeEpoch;
    // Only a send or another check holds a check back: one may run while a
    // resend is in flight or its retry is scheduled (M5R2-02).
    if (_challengeId == null ||
        _busy ||
        _codeLocked ||
        value.length < kMinCodeLength) {
      return;
    }
    _rebuild(() {
      _checking = true;
      _error = null;
    });
    try {
      final res = await _api.contactCheck(
        challengeId: _challengeId!,
        code: value,
        sessionId: ref.read(kYCNotifierProvider).sessionId,
        country: ref.read(kYCNotifierProvider).selectedCountry,
      );
      if (!mounted) return;
      if (res.verified && res.token.isNotEmpty) {
        // Clear before advancing: a stuck `true` reads as an endless spinner.
        _rebuild(() {
          _checking = false;
          _queuedSend.clear();
        });
        ref
            .read(kYCNotifierProvider.notifier)
            .setContactProof(widget.channel, res.token, _destination);
        // The drawn check holds a beat, then the step moves on.
        HapticFeedback.lightImpact();
        _rebuild(() => _verifiedBeat = true);
        _beat = Timer(kVerifiedBeat, () {
          if (mounted) _advance();
        });
      } else {
        _rebuild(() {
          _checking = false;
          _error = ref.read(verificationTextProvider)('contact.error.invalidCode');
          _code = '';
          _wrongEntries++;
          _wrongTint = true;
          recordJourneyEvent('code_invalid', detail: widget.channel);
        });
        HapticFeedback.heavyImpact();
        _runQueuedSend();
      }
    } catch (e) {
      if (!mounted) return;
      if (_endsSession(e)) {
        _rebuild(() {
          _checking = false;
          _queuedSend.clear();
        });
        return;
      }
      final usedUp = isCodeUsedUp(e);
      // Used up, but for an older code: Core reset the attempts when it
      // promoted the resent one, so that code stays open (decision 1).
      final stale = usedUp &&
          _engine.state.isEngine &&
          isStaleCheck(_engine.state, checkedEpoch);
      _rebuild(() {
        _checking = false;
        // In engine mode the engine owns the lock (CodeUsedUp below), so the
        // legacy flag stays clear, as on web and React Native (QA4-07).
        _codeUsedUp = usedUp && !_engine.state.isEngine;
        _error = stale
            ? ref.read(verificationTextProvider)('contact.error.codeInvalid')
            : describeCheckError(e, ref.read(verificationTextProvider));
        // A wrong code clears the field; a network failure keeps what was
        // typed so the applicant can simply try again.
        if (isWrongCode(e)) {
          _code = '';
          _wrongEntries++;
          _wrongTint = true;
          recordJourneyEvent('code_invalid', detail: widget.channel);
        }
      });
      if (isWrongCode(e)) HapticFeedback.heavyImpact();
      // In engine mode a used-up code is unlocked by a resend, which Core
      // answers with a fresh attempt budget.
      if (_engine.state.isEngine && usedUp && !stale) {
        _engine.codeUsedUp(checkedEpoch);
      }
      _runQueuedSend();
    }
  }

  void _advance() {
    final notifier = ref.read(kYCNotifierProvider.notifier);
    final target = stepAfterContactVerified(
      recovery: _recovery,
      expired: ref.read(kYCNotifierProvider).expiredContact,
      channel: widget.channel,
    );
    if (target != null) {
      notifier.goToStep(target);
    } else {
      notifier.nextStep();
    }
  }

  /// A cancelled or declined session ends the flow on its own screen
  /// (config/session_declined.dart); this step names the channel it was on.
  bool _endsSession(Object e) => ref
      .read(kYCNotifierProvider.notifier)
      .endOnSessionRefusal(e, channel: widget.channel);
}
