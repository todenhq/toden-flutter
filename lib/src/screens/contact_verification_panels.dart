part of 'contact_verification_screen.dart';

// ─── Contact verification: the code phase's widgets ──────────────────────────
//
// The code panel and the footer, built from the screen's state and, in
// engine mode, the phone code engine's view. Split out of the screen for the
// 200-line rule; a `part` because both read the screen's own state.

extension _ContactVerificationPanels on _ContactVerificationScreenState {
  /// The channel Core says carried the code: the engine's latest word (a
  /// resend can change it), else the send's own answer, else [picked].
  String _shownChannel(EngineView? engine, String picked) =>
      engine != null && engine.channel != 'requested'
          ? engine.channel
          : _sentChannel ?? picked;

  /// The channel the main button sends by while WhatsApp is on offer and no
  /// code is out (the "Send the code by" row's), or null for the plain Send.
  String? _whatsappChoice(ContactChannelSettings settings, bool hasChallenge) =>
      !hasChallenge &&
              settings.choice(_via, _via ?? '').showsChoice &&
              settings.whatsappNotice != null
          ? _via ?? settings.defaultChannel ?? 'sms'
          : null;

  /// The "Send the code by" row under the phone field, or null: shown while
  /// the choice is, when the number's country has more than one channel.
  Widget? _channelRow(ContactChannelSettings settings) {
    final picked = _whatsappChoice(settings, false);
    if (picked == null || !settings.showsChannelRow) return null;
    return ContactSendByRow(
      channel: picked,
      onChange: _busy ? null : () => _openSendBy(settings, picked),
    );
  }

  /// The sheet of the channels Core serves; a pick changes the channel.
  Future<void> _openSendBy(ContactChannelSettings settings, String picked) async {
    final next = await showContactSendBySheet(context,
        offered: settings.offeredChannels, picked: picked);
    if (next != null && mounted) _rebuild(() => _via = next);
  }

  Widget _codePanel(ContactChannelSettings settings, EngineView? engine) =>
      ContactCodePanel(
        codeLength: _sentCodeLength ?? settings.codeLength,
        style: settings.inputStyle,
        alphanumeric: settings.alphanumeric,
        enabled: !_busy,
        challengeId: _challengeId!,
        // Each send remounts the field empty; a wrong code empties it in
        // place (wrongCount), so it can shake.
        sendCount: _sends,
        codeUsedUp: _codeUsedUp,
        expiresAt: engine == null
            ? _expiresAt
            : DateTime.tryParse(engine.expiresAt ?? ''),
        onChanged: (c) => _rebuild(() {
          _code = c;
          if (c.isNotEmpty) _wrongTint = false;
        }),
        onCompleted: _check,
        // In engine mode only the other-channel link uses it: it waits for
        // the cooldown like Resend, so taps cannot buy sends or polls.
        onResend: _blocked || (engine != null && !engine.otherChannelOpen)
            ? null
            : _resend,
        // After Core texted the code by itself, only Resend: another channel
        // would send a second code. "Text me instead" is a resend by SMS, so
        // only while Core still allows another code.
        otherChannel: otherChannelShown(
            settings
                .choice(
                    _via,
                    _shownChannel(
                        engine, _via ?? settings.defaultChannel ?? ''))
                .otherChannel,
            engine),
        engine: engine,
        resendBusy: _blocked,
        onEngineResend: _engine.resend,
        codeEpoch: _engine.state.codeEpoch,
        codeFocus: _focus.codeField,
        onResendEmptied: _handOffFocus,
        isPhone: _isPhone,
        shown: _shownChannel(engine, _via ?? settings.defaultChannel ?? 'sms'),
        wrongCount: _wrongEntries,
        tone: _wrongTint ? OtpTone.error : OtpTone.normal,
        environment: ref.read(kYCNotifierProvider).serverConfig.environment,
        destination: _destination,
        onChangeDestination: _changeDestination,
        customSent: _customSent(settings, engine),
        // The error sits under the pills while a code is out, as in React
        // Native; the entry screen keeps it above its button (_actions).
        alert: _error == null
            ? null
            : ContactErrorCard(
                error: _error!, live: _liveWaitText(), engine: engine != null),
        company: companyName(
            ref.read(verificationConfigProvider).appearance?.companyName,
            ref.read(kYCNotifierProvider).serverConfig.branding?.companyName),
      );

  /// The organisation's own codeSent words for the line under the title, or
  /// null for where to look.
  String? _customSent(ContactChannelSettings settings, EngineView? engine) {
    final config = ref.read(verificationConfigProvider);
    if (!codeSentCustomised(config.texts, isPhone: _isPhone)) return null;
    final shown = _shownChannel(engine, _via ?? settings.defaultChannel ?? '');
    final named = shown == 'sms' || shown == 'whatsapp';
    return context.verificationText(
        codeSentKey(
            isPhone: _isPhone,
            alphanumeric: settings.alphanumeric,
            channelNamed: named),
        vars: {
          'codeLength': _sentCodeLength ?? settings.codeLength,
          'destination': _destination,
          'channel': named ? channelLabel(shown, context.verificationText) : null,
        });
  }

  Widget _actions(
      ContactChannelSettings settings, EngineView? engine, bool hasChallenge) {
    final sendNew = engine != null &&
        (engine.primary == PrimaryAction.sendNew ||
            engine.primary == PrimaryAction.resendNew);
    // A "Send a new code" still waiting for the cooldown, or for its resend
    // in flight, keeps one static name led by its visible words (A11Y-08).
    final waiting = engine?.primary == PrimaryAction.resendNew &&
        (engine?.resend != ResendState.ready || _blocked);
    return ContactActions(
      error: hasChallenge ? null : _error,
      liveError: hasChallenge ? null : _liveWaitText(),
      hasChallenge: hasChallenge,
      isBusy: _busy,
      isPhone: _isPhone,
      codeUsedUp: engine == null ? hasChallenge && _codeUsedUp : sendNew,
      waiting: waiting,
      onSubmit: _submitAction(engine, hasChallenge),
      engine: engine != null,
      primaryFocus: _focus.primary,
      onSkip: settings.required ? null : _advance,
      // Only a press while the button reads "Send code on WhatsApp" sends the opt-in.
      choice: _whatsappChoice(settings, hasChallenge),
      onChoose: _canSend && !_blocked ? _choose : null,
    );
  }
}
