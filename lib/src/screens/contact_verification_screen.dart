import 'dart:async';

import '../config/contact_prefill.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/contact_code_screen.dart'
    show codeSentCustomised, codeSentKey, companyName, contactEntryCopy, kVerifiedBeat;
import '../config/contact_engine_copy.dart';
import '../config/contact_engine_state.dart';
import '../config/contact_engine_answer.dart' show channelFromServer;
import '../config/contact_engine_view.dart';
import '../config/whatsapp_optin.dart';
import '../config/contact_recovery.dart';
import '../config/test_contacts.dart';
import '../i18n/text_scope.dart';
import '../providers/verification_provider.dart';
import '../services/api_service.dart';
import '../services/contact_errors.dart';
import '../widgets/otp_input.dart' show OtpTone;
import '../widgets/phone_number_input.dart' show PhoneNumberInputController;
import '../widgets/test_contacts_picker.dart';
import 'contact_engine_controller.dart';
import 'contact_engine_focus.dart';
import 'contact_error_card.dart';
import 'contact_send_answer.dart';
import 'contact_test_data.dart';
import 'contact_header_sync.dart';
import 'contact_queued_send.dart';
import 'contact_verification_actions.dart';
import 'contact_verification_entry.dart';
import 'contact_verification_parts.dart';
import 'contact_verification_verified.dart';
import 'contact_verified_beat.dart';
import 'contact_verification_settings.dart';
import 'contact_send_by.dart';
import 'contact_verification_channel.dart' show channelLabel;
import '../utils/journey_client.dart' show recordJourneyEvent;

part 'contact_verification_calls.dart';
part 'contact_verification_engine.dart';
part 'contact_verification_panels.dart';

// ─── Contact verification screen (email / phone OTP) ──────────────────────────
//
// One component, two mounts (channel: 'email' | 'phone'): enter a destination →
// send a code → enter the OTP → verify → advance. The calls live in
// contact_verification_calls.dart, the engine's answers in
// contact_verification_engine.dart and the code-phase widgets in
// contact_verification_panels.dart; with Core's phone code engine (4.9.0) the
// engine controller adds delivery status, the server's resend cooldown and
// the status poll, and a step whose answers carry no `delivery` is 4.5.0's.
// NOTE: each mount needs a distinct key — see _screenForStep.

class ContactVerificationScreen extends ConsumerStatefulWidget {
  final String channel; // 'email' | 'phone'
  const ContactVerificationScreen({super.key, required this.channel});

  @override
  ConsumerState<ContactVerificationScreen> createState() =>
      _ContactVerificationScreenState();
}

class _ContactVerificationScreenState
    extends ConsumerState<ContactVerificationScreen> {
  final _emailCtrl = TextEditingController();
  String _destination = '';
  bool _phoneValid = false;

  /// The number the phone field opens on, read once (see initState).
  String? _phoneSeed;

  /// The tester's Test data (config/test_contacts.dart): the rows, the phone
  /// field's controller (a pick fills it; its country picks the list) and
  /// the field's focus, given back after a pick.
  late final _testData = ContactTestData(
      channel: _isPhone ? TestContactChannel.phone : TestContactChannel.email);
  final _phoneInput = PhoneNumberInputController();
  final _fieldFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Both open on what the organisation passed when it started the session
    // (`userData.email`, `userData.phone`, 2026-11-30); the person can change them.
    final state = ref.read(kYCNotifierProvider);
    final user = ref.read(verificationConfigProvider).userData;
    if (_isPhone) {
      final seed = seededPhone(
          state.phoneNumber ?? user?.phoneNumber, _settings.defaultCountry);
      if (seed.e164.isNotEmpty) {
        _phoneSeed = seed.e164;
        _destination = seed.e164;
        _phoneValid = seed.valid;
      }
    } else {
      final email = (state.emailAddress ?? user?.email ?? '').trim();
      _emailCtrl.text = email;
      _destination = email;
    }
    if (_isPhone) {
      _phoneInput.addListener(_loadTestContacts);
      _phoneInput.addListener(_followCountryChannels);
    } else {
      _loadTestContacts();
    }
  }

  /// A new dial code whose channels or default differ: back to its default.
  void _followCountryChannels() {
    final settings = _settings;
    final key = '${settings.offeredChannels.join(',')}:${settings.defaultChannel}';
    if (key == _channelsKey || !mounted) return;
    final changed = _channelsKey != null;
    _channelsKey = key;
    setState(() {
      if (changed) _via = null;
    });
  }

  void _loadTestContacts() => _testData.load(_api,
      environment: ref.read(kYCNotifierProvider).serverConfig.environment,
      country: _phoneInput.country);

  /// A picked test contact goes in as if typed; nothing is sent.
  void _fillTestContact(TestContact row) {
    if (_isPhone) {
      _phoneInput.fill(row.value, country: row.country);
    } else {
      _emailCtrl.text = row.value;
      setState(() => _destination = row.value);
    }
  }

  /// At the end of the field's label row, in Sandbox and Development when
  /// the server lists test contacts; null anywhere else.
  Widget? _testDataControl() {
    final rows = _testData.rows;
    if (!testContactsControlShown(
        environment: ref.read(kYCNotifierProvider).serverConfig.environment,
        testContacts: rows)) {
      return null;
    }
    return TestContactsControl(
      channel: _testData.channel,
      testContacts: rows,
      value: _destination,
      onFill: _fillTestContact,
      focusNode: _fieldFocus,
    );
  }

  String? _challengeId;
  DateTime? _expiresAt;
  String _code = '';
  bool _sending = false;
  bool _checking = false;
  String? _error;

  /// The number the last send was for, and whether a send limit's known wait
  /// held it at the last build (contact_verification_engine.dart _sendHeld).
  String? _heldFor;
  bool _wasHeld = false;

  /// The current code is used up (services/contact_errors.dart isCodeUsedUp):
  /// the field is read-only and the primary action sends a new code. Cleared
  /// only by a code sent successfully. Engine mode reads the view instead.
  bool _codeUsedUp = false;

  /// Codes sent so far; each one remounts the code field empty.
  int _sends = 0;

  /// Wrong codes entered; each one also remounts the field empty, so the
  /// applicant types the next try into a clean field.
  int _wrongEntries = 0;

  /// User-picked delivery channel; null leaves the default for the number's
  /// country (WhatsApp whenever Core serves it, config/whatsapp_optin.dart),
  /// and goes back to null when the country's channels change. Only a press
  /// of the main button while it reads "Send code on WhatsApp" opts in.
  String? _via;

  /// The country's channels and default at the last check, so a new dial
  /// code that changes them starts the step on its own default.
  String? _channelsKey;

  /// The channel Core says carried the last code sent (`deliveryChannel`).
  String? _sentChannel;

  /// The entry screen shows again over a code that is out: the engine wanted
  /// a fresh code while WhatsApp was the channel (consent is per send and
  /// only a press gives it), or the person pressed Change. Any new send
  /// clears it.
  bool _rechoose = false;

  /// The last check was a wrong code and nothing is typed since: the cells
  /// wear the error tint.
  bool _wrongTint = false;

  /// The code checked: the drawn check holds for kVerifiedBeat, then the
  /// step moves on ([_beat] cancelled with the screen).
  bool _verifiedBeat = false;
  Timer? _beat;

  /// Change: back to the number or address, still filled, with focus on it.
  void _changeDestination() {
    if (!mounted || _busy || _verifiedBeat) return;
    setState(() {
      _rechoose = true;
      _error = null;
      if (_isPhone) _phoneSeed = _destination;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fieldFocus.requestFocus();
    });
  }

  /// Core refused the notice the person saw: SMS is offered.

  /// What the server actually sent, which its pinned workflow decides.
  int? _sentCodeLength;

  /// A send the engine asked for, waiting at most 15 s for the check in
  /// flight to answer (contact_verification_engine.dart).
  final _queuedSend = QueuedEngineSend();
  final _focus = ContactEngineFocus();

  late final ContactEngineController _engine =
      ContactEngineController(ContactEngineHooks(
    resend: _engineResend,
    status: (id, token) => _api.contactChallengeStatus(id,
        sessionId: _sessionId, challengeToken: token),
    requestInFlight: () => _sending || _checking,
    endsSession: _endsSession,
    resendStarting: () => _rebuild(() => _error = null),
    apply: _applyEngine,
  ), emailStep: widget.channel != 'phone');

  void _rebuild(VoidCallback fn) => setState(fn);

  bool get _isPhone => widget.channel == 'phone';
  ContactChannelSettings get _settings => ContactChannelSettings.resolve(
        ref.read(verificationConfigProvider),
        widget.channel,
        geoCountry: ref.read(kYCNotifierProvider).serverConfig.geoCountry,
        country: _isPhone ? _phoneInput.country : null,
      );

  /// A send or check in flight: the loader, the field lock and the only
  /// thing that holds a check back. A resend in flight, or its retry, blocks
  /// the person's sends and resends too ([_blocked]), never a check.
  bool get _busy => _sending || _checking;
  bool get _blocked => _busy || _engine.resending;
  bool get _canSend =>
      (_isPhone ? _phoneValid : isPlausibleContactEmail(_destination)) &&
      !_sendHeld;
  bool get _canVerify => _code.trim().length >= kMinCodeLength;
  VerificationApiService get _api => ref.read(kYCNotifierProvider.notifier).api;
  String? get _sessionId => ref.read(kYCNotifierProvider).sessionId;

  /// Entered via submit recovery? (The server refused this channel's proof at
  /// submit — the token had expired or was already claimed.) Captured once:
  /// verifying clears the flag, and Continue must still route back to
  /// `submitted` afterwards (which auto-submits with the fresh proof).
  late final bool _recovery =
      ref.read(kYCNotifierProvider).expiredContact.contains(widget.channel);

  @override
  void dispose() {
    _beat?.cancel();
    _engine.dispose();
    _queuedSend.clear();
    _focus.dispose();
    _emailCtrl.dispose();
    _testData.dispose();
    _phoneInput.dispose();
    _fieldFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([_engine, _testData]),
      builder: (context, _) => _body());

  Widget _body() {
    final settings = _settings;
    final state = ref.watch(kYCNotifierProvider);
    final verifiedToken = _isPhone ? state.phoneToken : state.emailToken;

    if (_verifiedBeat) {
      return ContactVerifiedBeat(isPhone: _isPhone);
    }
    if (verifiedToken != null) {
      return ContactVerifiedView(
        isPhone: _isPhone,
        destination: _isPhone ? state.phoneNumber : state.emailAddress,
        onContinue: _advance,
      );
    }

    _followSendWait();
    // No code panel while the choice shows again (_rechoose).
    final hasChallenge = _challengeId != null && !_rechoose;
    final view = _engine.view;
    final engine = hasChallenge && view.isEngine ? view : null;
    final picked = _via ?? settings.defaultChannel ?? '';
    final shown = _shownChannel(engine, picked);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ContactHeaderSync(
          channel: widget.channel,
          via: !_isPhone ? '' : shown,
          destination: hasChallenge ? _destination : '',
        ),
        if (!hasChallenge)
          ContactEntryPanel(
            isPhone: _isPhone,
            recovery: _recovery,
            copy: contactEntryCopy(context.verificationText,
                isPhone: _isPhone,
                offered: settings.offeredChannels,
                scopedBusiness: context.scopedBusinessFlow),
            emailController: _emailCtrl,
            phoneValue: _phoneSeed,
            defaultCountry: settings.defaultCountry,
            geoCountry: settings.geoCountry,
            dialCountries: settings.dialCountries,
            enabled: !_busy,
            onEmailChanged: (v) => setState(() => _destination = v.trim()),
            onPhoneChanged: (e164, valid) => setState(() {
              _destination = e164;
              _phoneValid = valid;
            }),
            channelRow: _channelRow(settings),
            phoneController: _phoneInput,
            focusNode: _fieldFocus,
            labelAccessory: _testDataControl(),
          )
        else
          _codePanel(settings, engine),
        _actions(settings, engine, hasChallenge),
      ],
    );
  }
}
