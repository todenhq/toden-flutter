import 'package:flutter/material.dart';
import '../liveness/liveness_types.dart';
import 'business.dart';
import 'contact_verification.dart';
import 'nfc_config.dart';
import 'address_collection.dart';
import 'bank_account.dart';
import 'proof_of_address.dart';
import 'questionnaire.dart';
import 'supporting_documents.dart';
import '../providers/step_resubmit.dart';
import 'multi_id.dart';
import 'biometric_options.dart';
import '../i18n/translate.dart' show WorkflowTexts;
import 'screen_content.dart';
import 'id_selection_layout.dart';
import '../presence/user_token.dart' show TodenUserTokenProvider;

export 'screen_content.dart';
export 'id_selection_layout.dart' show IdSelectionLayout;

// ─── Environment ────────────────────────────────────────────────────────────

enum VerificationEnvironment { development, sandbox, production }

// ─── Theme mode ─────────────────────────────────────────────────────────────

/// `system` follows the device's platform brightness (live).
enum VerificationThemeMode { light, dark, system }

/// How flow progress is drawn — see [VerificationConfig.progressStyle].
enum VerificationProgressStyle {
  /// Numbered circles, one per step.
  steps,

  /// A thin bar on the header's bottom edge.
  bar,

  /// No progress element in the header at all. The brand row and controls
  /// stay; only the step circles / bar are dropped.
  none;

  /// Parse the wire value a published workflow carries. Anything unrecognised
  /// falls back to [steps] rather than throwing: a newer server adding a fourth
  /// style must not break an older SDK.
  /// An unknown value takes the default, the bar.
  static VerificationProgressStyle fromJson(String? value) => switch (value) {
        'steps' => VerificationProgressStyle.steps,
        'none' => VerificationProgressStyle.none,
        _ => VerificationProgressStyle.bar,
      };
}

// ─── Appearance ─────────────────────────────────────────────────────────────

class VerificationAppearance {
  /// Brand color — drives buttons, selected states, progress, the shield hero.
  /// Null falls back to the built-in theme primary (differs light/dark).
  final Color? primaryColor;

  /// Text/icon color rendered on top of [primaryColor] (e.g. button labels).
  final Color? primaryTextColor;

  /// Accent color for subtle fills/selected surfaces.
  final Color? accentColor;

  /// Modal background color.
  final Color? backgroundColor;

  /// Elevated surface color for cards/panels.
  final Color? surfaceColor;

  /// Border + input outline color.
  final Color? borderColor;

  /// Primary text color.
  final Color? textColor;

  final String companyName;

  /// Local asset path for the company logo (rendered with `Image.asset`).
  final String? logoAsset;

  /// Network logo URL to render in the header, or the literal `'default'` to
  /// use the org's own logo from the server config response. Takes precedence
  /// over [logoAsset]. Null (with no [logoAsset]) shows the organisation's
  /// logo, as `'default'` does. An empty string shows no logo at all (not even
  /// [logoAsset]): a workflow's "None" logo is this, and it wins over the app's.
  final String? logo;

  /// Corner radius in px for buttons, inputs and cards. The whole radius scale
  /// derives from it, so 0 squares the flow off and 20 softens it. Circular
  /// elements (avatars, the camera oval) are never affected. Null = the SDK
  /// default (12).
  final double? borderRadius;

  /// Body font family. Resolved through `google_fonts` by name, so any Google
  /// font works; an unknown name falls back to a family bundled by the host app,
  /// then to the SDK default. Null = Geist.
  final String? fontFamily;

  /// Heading font family. Falls back to [fontFamily], then to Bricolage Grotesque.
  final String? headingFontFamily;

  /// Colour overrides applied only in DARK mode.
  ///
  /// The colours above are the LIGHT palette. Without this the appearance is
  /// applied on top of whichever base scheme is active, so an org's light
  /// background simply overwrote the dark one and the theme toggle stopped
  /// working for any branded flow.
  final VerificationAppearance? dark;

  /// The mode the flow opens in. Defaults to [VerificationThemeMode.system]
  /// (decision 2026-11-13): with no theme from the workflow or the app, the
  /// applicant's device setting decides. A workflow's own theme wins.
  final VerificationThemeMode theme;

  const VerificationAppearance({
    this.primaryColor,
    this.primaryTextColor,
    this.accentColor,
    this.backgroundColor,
    this.surfaceColor,
    this.borderColor,
    this.textColor,
    this.companyName = 'Toden',
    this.logoAsset,
    this.logo,
    this.borderRadius,
    this.fontFamily,
    this.headingFontFamily,
    this.dark,
    this.theme = VerificationThemeMode.system,
  });

  /// The palette for [isDark], with the dark overrides folded in when present.
  /// Returns `this` unchanged in light mode, or when no dark block was given.
  VerificationAppearance forBrightness(bool isDark) {
    final d = dark;
    if (!isDark || d == null) return this;
    return VerificationAppearance(
      primaryColor: d.primaryColor ?? primaryColor,
      primaryTextColor: d.primaryTextColor ?? primaryTextColor,
      accentColor: d.accentColor ?? accentColor,
      backgroundColor: d.backgroundColor ?? backgroundColor,
      surfaceColor: d.surfaceColor ?? surfaceColor,
      borderColor: d.borderColor ?? borderColor,
      textColor: d.textColor ?? textColor,
      // Non-colour settings never differ by mode.
      companyName: companyName,
      logoAsset: logoAsset,
      logo: logo,
      borderRadius: borderRadius,
      fontFamily: fontFamily,
      headingFontFamily: headingFontFamily,
      theme: theme,
    );
  }

  /// Shallow-merges a resolved workflow's `appearance` map over [base]
  /// (flow keys win per-field, matching the web SDK's shallow appearance
  /// merge). Colors are hex strings (`#5645F5`); `theme` is
  /// `'light'`/`'dark'`/`'system'`.
  /// Returns [base] unchanged when [flow] is null/empty.
  static VerificationAppearance? mergeFromJson(
    VerificationAppearance? base,
    Map<String, dynamic>? flow,
  ) {
    if (flow == null || flow.isEmpty) return base;
    final b = base ?? const VerificationAppearance();
    final themeStr = (flow['theme'] as String?)?.toLowerCase();
    return VerificationAppearance(
      primaryColor: parseHexColor(flow['primaryColor']) ?? b.primaryColor,
      primaryTextColor:
          parseHexColor(flow['primaryTextColor']) ?? b.primaryTextColor,
      accentColor: parseHexColor(flow['accentColor']) ?? b.accentColor,
      backgroundColor:
          parseHexColor(flow['backgroundColor']) ?? b.backgroundColor,
      surfaceColor: parseHexColor(flow['surfaceColor']) ?? b.surfaceColor,
      borderColor: parseHexColor(flow['borderColor']) ?? b.borderColor,
      textColor: parseHexColor(flow['textColor']) ?? b.textColor,
      companyName: (flow['companyName'] as String?) ?? b.companyName,
      logoAsset: b.logoAsset,
      logo: (flow['logo'] as String?) ?? b.logo,
      // num, not double: JSON decodes 12 as int and 12.0 as double.
      borderRadius:
          (flow['borderRadius'] as num?)?.toDouble() ?? b.borderRadius,
      fontFamily: (flow['fontFamily'] as String?) ?? b.fontFamily,
      headingFontFamily:
          (flow['headingFontFamily'] as String?) ?? b.headingFontFamily,
      dark: flow['dark'] is Map<String, dynamic>
          ? VerificationAppearance.mergeFromJson(
              b.dark ?? const VerificationAppearance(),
              flow['dark'] as Map<String, dynamic>,
            )
          : b.dark,
      theme: switch (themeStr) {
        'dark' => VerificationThemeMode.dark,
        'light' => VerificationThemeMode.light,
        'system' => VerificationThemeMode.system,
        _ => b.theme,
      },
    );
  }
}

/// Parses a `#RRGGBB` / `#AARRGGBB` (or without the `#`) hex string into a
/// [Color]. Returns null for null/blank/malformed input so callers keep their
/// existing value.
Color? parseHexColor(Object? value) {
  if (value is! String) return null;
  var hex = value.trim().replaceFirst('#', '');
  if (hex.length == 6) hex = 'FF$hex';
  if (hex.length != 8) return null;
  final n = int.tryParse(hex, radix: 16);
  return n == null ? null : Color(n);
}

// ─── Liveness config ────────────────────────────────────────────────────────

class LivenessConfig {
  final int challengeCount;
  final List<ChallengeConfig>? challengePool;
  final int timeoutPerChallenge;

  /// Has no effect: the gesture avatar it once switched is gone. The face
  /// icon that acts out each gesture is switched by
  /// [VerificationConfig.livenessGestureGuide]. Kept so existing code compiles.
  final bool enableAvatar;

  const LivenessConfig({
    this.challengeCount = 2,
    this.challengePool,
    this.timeoutPerChallenge = 8,
    this.enableAvatar = true,
  });
}

// ─── Voice guidance config ────────────────────────────────────────────────────

/// Configuration for the spoken liveness instructions ("nod your head",
/// "blink", …). This is text-to-speech **output** played to the user for
/// accessibility — it never records audio, so no microphone permission is
/// involved. ([VerificationConfig.documentAudio] and
/// [VerificationConfig.livenessAudio] are what use the microphone.)
///
/// Structured as an object (rather than a bare boolean) so a [language] can be
/// added without a breaking change — Myaza operates across NG/GH/KE/ZA/CI, and
/// French guidance for CI is a likely future need. Mirrors the web SDK's
/// `VoiceGuidanceConfig`.
///
/// Each key left unset here takes the workflow's value (see [over]), so a
/// host that passes only `VoiceGuidanceConfig(voice: 'rory')` keeps the
/// workflow's [enabled] and [language].
class VoiceGuidanceConfig {
  /// Whether spoken guidance plays. Default `true` (on for accessibility).
  bool get enabled => _enabled ?? true;
  final bool? _enabled;

  /// BCP-47 language tag for the spoken voice (e.g. `'en-US'`, `'fr-FR'`).
  /// Defaults to `'en-US'`. Selects the device voice, and the language of the
  /// Toden voice's clips (its primary subtag). The spoken text still mirrors
  /// the on-screen instruction.
  final String? language;

  /// Who speaks to everyone the person's country and its neighbours have no
  /// Toden voice for: a Toden voice id (e.g. `'lyra'`), normally chosen per
  /// workflow, or `'device'` for the device's own voice for everyone. Null: an
  /// American Toden voice is the last fallback.
  ///
  /// From 4.4.0 the prompts are spoken, in order, by a Toden voice from the
  /// country of the document being verified, a neighbouring country's, this
  /// voice, then an American one, with the device voice for any phrase without
  /// a clip. Before 4.4.0 a null voice meant the device's voice.
  final String? voice;

  /// How the voice is matched to the person's country: `'any'` (the default),
  /// `'female'` or `'male'` of that country's Toden voices, or `'off'` to skip
  /// their country and its neighbours. Where the country has no voice of the
  /// gender asked for, one of its other voices speaks. One voice per person,
  /// kept for the session.
  final String? localVoice;

  /// Whether a person whose country Toden has no voice from hears a
  /// neighbouring country's voice (Toden's own short list). Default `true`.
  bool get localVoiceNeighbours => _localVoiceNeighbours ?? true;
  final bool? _localVoiceNeighbours;

  const VoiceGuidanceConfig({
    bool? enabled,
    this.language,
    this.voice,
    this.localVoice,
    bool? localVoiceNeighbours,
  })  : _enabled = enabled,
        _localVoiceNeighbours = localVoiceNeighbours;

  /// The `voice` that means the device's own speech, chosen by the admin.
  static const String deviceVoiceId = 'device';

  /// The admin chose the device's own voice: no Toden voice speaks.
  bool get deviceVoice => voice == deviceVoiceId;

  /// The workflow's own Toden voice; null for none, or with the device's voice.
  String? get workflowVoice => deviceVoice ? null : voice;

  /// How the voice is matched to the person's country: `any` unless set otherwise.
  String get resolvedLocalVoice =>
      const {'female', 'male', 'off'}.contains(localVoice)
          ? localVoice!
          : 'any';

  /// Resolved BCP-47 language, defaulting to `en-US`.
  String get resolvedLanguage => language ?? 'en-US';

  /// Convenience: a config that disables spoken guidance.
  static const VoiceGuidanceConfig off = VoiceGuidanceConfig(enabled: false);

  /// This config over [base], key by key: what this one sets wins, and what
  /// it leaves unset comes from [base]. How the SDK prop sits over the
  /// workflow.
  VoiceGuidanceConfig over(VoiceGuidanceConfig base) => VoiceGuidanceConfig(
        enabled: _enabled ?? base._enabled,
        language: language ?? base.language,
        voice: voice ?? base.voice,
        localVoice: localVoice ?? base.localVoice,
        localVoiceNeighbours:
            _localVoiceNeighbours ?? base._localVoiceNeighbours,
      );

  /// Parses a resolved workflow's `voiceGuidance` value, which may be a bare
  /// bool (`true`/`false`, which sets [enabled] alone) or an object
  /// (`{ enabled?, language?, voice?, localVoice?, localVoiceNeighbours? }`). Returns null for anything
  /// unrecognized so the caller keeps its existing value.
  static VoiceGuidanceConfig? fromDynamic(Object? value) {
    if (value is bool) return VoiceGuidanceConfig(enabled: value);
    if (value is Map) {
      String? text(Object? v) =>
          v is String && v.trim().isNotEmpty ? v.trim() : null;
      final enabled = value['enabled'];
      final neighbours = value['localVoiceNeighbours'];
      return VoiceGuidanceConfig(
        enabled: enabled is bool ? enabled : null,
        language: text(value['language']),
        voice: text(value['voice']),
        localVoice: text(value['localVoice']),
        localVoiceNeighbours: neighbours is bool ? neighbours : null,
      );
    }
    return null;
  }
}

// ─── User data ───────────────────────────────────────────────────────────────

class UserData {
  final String? firstName;
  final String? lastName;
  final String? dateOfBirth;
  final String? gender;
  final String? address;
  /// The applicant's phone number in international format (a plus, the
  /// country code, then the number, e.g. +2348012345678). The phone
  /// verification step opens filled in with it, and the person can change it.
  /// A session started by the organisation's server carries it as `phone`.
  final String? phoneNumber;

  /// The business's display name, for `{businessName}` tokens in consent copy
  /// on KYB flows. Registration details aren't collected until after consent,
  /// so this resolves only when the integrator passes it in — mirrors the web
  /// SDK. Display-only: never submitted.
  final String? businessName;

  /// The applicant's email, when you already hold it. The email verification
  /// step opens filled in with it (the person can change it), and it is
  /// submitted so your organisation can have the applicant emailed about a
  /// decision, for example once their verification is approved.
  final String? email;

  const UserData({
    this.firstName,
    this.lastName,
    this.dateOfBirth,
    this.gender,
    this.address,
    this.phoneNumber,
    this.businessName,
    this.email,
  });

  factory UserData.fromJson(Map<String, dynamic> json) => UserData(
        firstName: json['firstName'] as String?,
        lastName: json['lastName'] as String?,
        dateOfBirth: json['dateOfBirth'] as String?,
        gender: json['gender'] as String?,
        address: json['address'] as String?,
        // `phone` is the session's own key (core userData.phone); `phoneNumber` the SDK's.
        phoneNumber: (json['phoneNumber'] ?? json['phone']) as String?,
        businessName: json['businessName'] as String?,
        email: json['email'] as String?,
      );

  Map<String, dynamic> toJson() => {
        if (firstName != null) 'firstName': firstName,
        if (lastName != null) 'lastName': lastName,
        if (dateOfBirth != null) 'dateOfBirth': dateOfBirth,
        if (gender != null) 'gender': gender,
        if (address != null) 'address': address,
        if (phoneNumber != null) 'phoneNumber': phoneNumber,
        if (email != null) 'email': email,
        // A business's own name: on a business check its proof of address is
        // checked for this name, not the person's (Core proof-of-address
        // reference-name.ts, 2026-12-08). Core ignores it on a person's check.
        if (businessName != null) 'businessName': businessName,
      };
}

// ─── Multi-region country option ──────────────────────────────────────────────

/// One offered country in a multi-region workflow. When a config carries more
/// than one, the SDK inserts a country-select step; the picked entry's
/// [idTypes] (when set) narrow the ID picker for that country.
class WorkflowCountryOption {
  /// ISO-3166 alpha-2 code.
  final String country;

  /// Per-country ID-type subset (null/empty = every granted ID for the country).
  final List<String>? idTypes;

  /// Multi-ID: which IDs THIS country offers for each check in the run. A
  /// pinned entry keeps its list; an absent one offers everything.
  final List<List<String>?>? multiIdSlots;

  /// Multi-ID in this country: `false` runs an ordinary single-ID verification
  /// here; null (absent) or `true` follows the workflow's [VerificationConfig.multiId].
  final bool? multiId;

  const WorkflowCountryOption({
    required this.country,
    this.idTypes,
    this.multiIdSlots,
    this.multiId,
  });

  factory WorkflowCountryOption.fromJson(Map<String, dynamic> json) =>
      WorkflowCountryOption(
        country: json['country'] as String,
        idTypes: (json['idTypes'] as List?)
            ?.map((e) => e as String)
            .toList(growable: false),
        multiIdSlots: (json['multiIdSlots'] as List?)
            ?.map((slot) => (slot is Map<String, dynamic>
                ? (slot['idTypes'] as List?)
                    ?.map((e) => e as String)
                    .toList(growable: false)
                : null))
            .toList(growable: false),
        multiId: json['multiId'] is bool ? json['multiId'] as bool : null,
      );
}

// ─── Main SDK config ────────────────────────────────────────────────────────

class VerificationConfig {
  /// Bearer token sent on every request. The key prefix is the single source of
  /// truth for the environment — the SDK derives it (and the base URL)
  /// automatically: `pk_dev_…` → development, `pk_test_…` → sandbox,
  /// `pk_live_…` → production. An unrecognized prefix throws on mount.
  final String apiKey;

  /// ISO-3166 alpha-2 country code (e.g. `'NG'`). Any granted ISO country is
  /// accepted — the SDK is no longer limited to the gov-DB provider countries
  /// (Global Documents). The org's grants gate what's actually available.
  ///
  /// OPTIONAL when [workflowId] is set — the resolved workflow supplies it (and
  /// wins over this value). Mirrors the React SDK, where `country?: C` is
  /// "required unless workflowId is set".
  ///
  /// It was `required` while this comment already claimed it could be omitted, so
  /// the documented mount did not compile: a workflow user had to invent a country
  /// purely to satisfy the constructor, then watch the workflow overwrite it.
  ///
  /// Null only in the window before the merge. `effectiveCountry` is what the flow
  /// reads, and the launcher refuses to mount without one.
  final String? country;

  /// Run from a published dashboard workflow (`wf_…`). The SDK resolves it via
  /// `GET /api/v1/workflows/:id` on launch and the **flow config wins** over
  /// overlapping props (country, idTypes, step toggles, appearance, consent,
  /// success copy, …). Runtime data (userId, userData, metadata, callbacks)
  /// always stays code-side. Null = configure the flow from props directly.
  final String? workflowId;

  /// KYB only: the mapped applicant workflow's id
  /// (`business.applicant.workflowId`, resolved server-side). Set by the
  /// workflow gate after overlaying its capture template; stamped on the
  /// applicant's own submission so the server applies that workflow's gates,
  /// pricing and decision graph. Internal — never set this yourself.
  final String? applicantWorkflowId;

  /// Dev-only base-URL override. Only applied for **development** keys
  /// (`pk_dev_…`); ignored for sandbox/production. Defaults to a platform-aware
  /// localhost (`http://10.0.2.2:3001` on Android emulators,
  /// `http://localhost:3001` elsewhere).
  final String? devUrl;

  /// Multi-region offering. When more than one entry is present the SDK inserts
  /// a country-select step and the picked entry's `idTypes` apply. Normally set
  /// by a resolved workflow; null/single-entry behaves like a single-country
  /// flow. The picked country becomes the effective country for the rest of the
  /// flow.
  final List<WorkflowCountryOption>? countries;

  /// With [country], on a flow that offers several countries: fix the flow to
  /// that country, with no country picker at all. Ignored when no [country] is
  /// passed, or when the flow does not offer it (the picker then shows as
  /// usual). On such a flow [country] itself opens the picker on the country
  /// your app already knows this person is from, when the flow offers it
  /// (config/app_country.dart).
  final bool lockCountry;

  /// Set by the SDK, never by your code: the offered country your [country]
  /// named on a multi-country flow, so the country step can mark it and list
  /// it first (config/app_country.dart).
  final String? appCountry;

  /// Multi-ID policy: several ID checks in one run, judged by a pass policy.
  /// KYC only — publish rejects it on a KYB workflow.
  final MultiIdConfig? multiId;

  /// Subset of ID-type keys to offer (e.g. `['bvn', 'passport']`). Empty or
  /// null means "offer everything the org is granted". Intersected with the
  /// server's granted list.
  final List<String>? idTypes;

  /// On a multi-country flow, where the ID's country is picked: a country row
  /// on the ID-type step ([IdSelectionLayout.combined], the default when
  /// null) or a country step of its own ([IdSelectionLayout.separate]). See
  /// config/id_selection_layout.dart. Normally set by a resolved workflow.
  final IdSelectionLayout? idSelectionLayout;
  final bool enableSelfie;
  final bool enableDocumentCapture;

  /// Allow picking a document photo from the device gallery as an alternative
  /// to the live camera capture. Default `true`. When `false`, the
  /// "upload a photo instead" affordances are hidden and the user must capture
  /// with the camera.
  final bool allowDocumentUpload;

  /// Use the live camera (viewfinder + auto-capture) for document capture.
  /// Default `true`. When `false`, the camera is never opened on the document
  /// step: the user picks a photo of each side from their device instead. At
  /// least one of this and [allowDocumentUpload] stays on, so when both are
  /// `false` the camera is used. Read them through `documentCaptureMethodsFor`
  /// (config/document_capture_methods.dart), never raw.
  final bool allowDocumentScan;

  /// Show the captured document, with Retake and Continue, before moving on.
  /// Default `false`: a camera scan moves straight on. The screen
  /// still appears for a photo that was uploaded, a failed upload, or a photo
  /// the capture check could not read. Normally set by a workflow
  /// (`documentReview`).
  final bool documentReview;

  /// Record sound in the side clips while the document is scanned. Default
  /// `false`, normally set by a workflow (`documentAudio`). Needs `NSMicrophoneUsageDescription` on iOS and
  /// `RECORD_AUDIO` on Android, declared by the host app. Best-effort: without
  /// them, or if the microphone is refused, the clip is silent and nothing
  /// fails.
  final bool documentAudio;

  final bool enableLiveness;

  /// Record sound in the liveness video. Default `false`, normally set by a
  /// workflow (`livenessAudio`), on the same terms as [documentAudio]: a silent
  /// clip when the microphone is not
  /// declared or is refused.
  final bool livenessAudio;

  /// Presence Intelligence liveness method: `'gestures'` (default, randomized
  /// head-gesture challenges, always including a head turn), `'flash'`
  /// (screen-reflection), `'both'`, or `'passive'` (Passive Liveness: hold
  /// still for a moment while the server's liveness model decides).
  /// Affects billing (flash is priced lower than gestures; `both` charges both).
  /// Normally set by a resolved workflow. Sent on the verify body.
  final String livenessMode;

  /// Flash-liveness sequence length — how many colours the screen-reflection
  /// challenge uses (for `livenessMode` `'flash'`/`'both'`). More colours are
  /// harder to spoof but hold the user a little longer; clamped to the 5-colour
  /// palette. Default 4. Normally set by a resolved workflow.
  final int flashSequenceLength;

  /// The most failed liveness checks one verification attempt may have, 1 to
  /// 3. Null means no limit. A resolved workflow sets it (`maxLivenessAttempts`,
  /// 3 when the workflow leaves it out, null when it turns the limit off). Each failed check is reported to the server,
  /// which counts them; the failed check's panel says how many attempts are
  /// left, and at the limit the server declines the session
  /// (`session_declined`, reason `liveness_attempts_exceeded`) and the flow
  /// ends on the declined screen. The server reads the limit from the
  /// published workflow, so setting it here alone limits nothing.
  final int? maxLivenessAttempts;

  /// Show a light/dark mode toggle button in the modal header. Default `true`.
  /// When `false`, the flow stays on the theme from [appearance] (its `theme`
  /// field) and the user can't switch it. Mirrors the web/RN SDKs'
  /// `showThemeToggle`.
  final bool showThemeToggle;

  /// How progress through the flow is drawn in the header.
  ///
  ///   • [VerificationProgressStyle.steps] — numbered circles, one per step,
  ///     connected. Shows WHICH step you are on and how many there are, and
  ///     collapses to a window when they no longer fit.
  ///   • [VerificationProgressStyle.bar] (default) — a single thin bar pinned to the header's
  ///     bottom edge. Quieter, and unaffected by step count, so it suits long
  ///     flows and hosts who would rather the chrome said less.
  ///   • [VerificationProgressStyle.none] — no progress in the header at all. For
  ///     hosts whose own surface already communicates progress, or short flows
  ///     where a step count is more noise than reassurance.
  ///
  /// [VerificationProgressStyle.steps] and [VerificationProgressStyle.bar] convey the same
  /// fraction; the choice is how much room it takes. [VerificationProgressStyle.none]
  /// opts out of conveying it here.
  /// Mirrors the RN SDK's `progressStyle`.
  final VerificationProgressStyle progressStyle;

  /// Hide the close (X) button and block all user-initiated dismissal — the X
  /// button, the Android back gesture, and (on iOS) the bottom-sheet swipe-down
  /// drag / barrier tap. When `true`, the flow can only be closed
  /// programmatically by popping the route the launcher returns (see
  /// [Verification.show], whose Future completes on close). Default `false`. The
  /// terminal "Submitted" step is already non-dismissible regardless.
  final bool disableClose;

  final VerificationAppearance? appearance;

  /// Overrides for the consent (welcome) screen copy (title + description).
  final VerificationConsentContent? consent;

  /// Overrides for the success (submitted) screen copy (title + description).
  final VerificationSuccessContent? success;

  /// The org's own reference for the person being verified (e.g. your internal
  /// user id). It is NOT matched during verification — it becomes
  /// `Entity.externalUserId` at the KYC seam, so repeat checks of the same user
  /// collapse onto one entity and you can correlate results back to your record.
  /// Optional; when omitted the server falls back to the provider record id.
  final String? userId;

  /// With a scoped publishable key: asks your server for a short-lived user
  /// token for the signed-in user. Your server mints it with a secret key
  /// (`POST /user-tokens/presence` or `POST /user-tokens/biometric`) for the
  /// user in ITS OWN session; the SDK passes no user id, only the purpose.
  /// Presence tokens let address presence report after the flow. A biometric
  /// token is fetched fresh before a face check or face enrolment starts
  /// (each start spends one use), held in memory for that flow only and never
  /// stored. Omit it with a legacy key: every request is then 4.4.0's.
  final TodenUserTokenProvider? getUserToken;

  /// Arbitrary, free-form metadata forwarded verbatim with every verification
  /// request. Nothing here is required or interpreted by the SDK/server — use
  /// [userId] for the user reference, not a `userId` key in here.
  final Map<String, dynamic>? metadata;
  final LivenessConfig? livenessConfig;

  /// Spoken liveness instructions (accessibility). Speech output only — no
  /// microphone is used. Default: enabled (`en-US`). Pass
  /// `VoiceGuidanceConfig.off` to mute, `VoiceGuidanceConfig(language: …)`
  /// to pick a voice language, or `VoiceGuidanceConfig(voice: 'lyra')` for a
  /// Toden voice. Unlike other keys, what this sets wins over the workflow,
  /// key by key.
  final VoiceGuidanceConfig voiceGuidance;

  /// Pre-fills form fields and personalises the welcome screen.
  final UserData? userData;

  /// Device Intelligence — device + IP fraud analysis (a soft signal server
  /// side). On by default. When `false`, the SDK skips fingerprint collection
  /// and the server skips the analysis + charge. Normally set by a workflow.
  final bool deviceIntelligence;

  /// KYB success screen: after submitting with key people still to verify,
  /// tapping Done offers the session's own web page so the applicant can
  /// reach the invite links again after the app closes. Default true;
  /// workflow opt-out `keyPeopleLinkRecovery: false`.
  final bool keyPeopleLinkRecovery;

  /// Show the consent (welcome) screen as the flow's first step. Default true.
  /// `false` is for a host app that has already collected the person's
  /// consent: the flow then opens straight on its first real step (the
  /// contact codes, the country picker, the ID list, the business form, or a
  /// scoped flow's own check). Normally set by a workflow (`consentStep`). It
  /// does not change what the organisation attests to the provider.
  final bool consentStep;

  /// Silent capture: up to three unposed photos of the applicant, taken from
  /// the front camera while it is already open for the selfie. On by default;
  /// `false` switches it off. Normally set by a workflow (`silentCapture`,
  /// where an absent key means on). Never runs on a scoped flow other than the
  /// two biometric scopes. See config/silent_capture.dart.
  final bool silentCapture;

  /// Bright screen during liveness: from the moment the selfie camera screen
  /// shows until the liveness step is left (the selfie review included, the
  /// ready and camera-permission primers before it excluded), the flow renders
  /// in the light theme (the organisation's light palette) and raises this
  /// app's screen brightness to full, so the phone's screen lights the
  /// person's face. Both are put back when the step is left. On by default;
  /// `false` switches off both. Normally set by a workflow
  /// (`livenessBrightScreen`, where an absent key means on). The flash check's
  /// black baseline between colours is not governed by this: it always runs.
  final bool livenessBrightScreen;

  /// Gesture guide: on the liveness camera, a face icon pops up in the
  /// window, acts out the gesture being asked for once, then goes, coming back
  /// only if the person stops responding. The instruction is shown in words
  /// either way. On by default; `false` turns it off. Normally set by a
  /// workflow (`livenessGestureGuide`, where an absent key means on).
  final bool livenessGestureGuide;

  /// Which gestures the liveness camera asks for (3D Active Motion and Dual
  /// Check). `'directions'`: head turns and looks up or down, as many as
  /// [livenessDirectionCount] (3 unless set), always with a turn, in an order
  /// picked for the session (by Core, when it answers; see
  /// liveness/direction_plan.dart). `'classic'`: two or three of nod, turn,
  /// blink and smile. Unset is `'classic'`. Normally set by a workflow
  /// (`livenessGestureSet`), where new workflows start on `'directions'`.
  final String? livenessGestureSet;

  /// How many head directions the camera asks for with
  /// `livenessGestureSet: 'directions'`: 2, 3 or 4. Unset (or anything else)
  /// is 3. Every run includes at least one head turn, left or right. Normally
  /// set by a workflow (`livenessDirectionCount`).
  final int? livenessDirectionCount;

  /// Show the captured selfie, with Retake and Continue, before moving on.
  /// Off by default: the liveness capture hands straight over. Normally set
  /// by a workflow (`selfieReview`). An upload that fails still shows the
  /// screen, which is where its retry lives. Null means "not set here".
  final bool? selfieReview;

  /// The biometric scopes' flow options (workflow-driven, or passed here on a
  /// prop-configured mount): `selfieReview` shows the captured selfie with
  /// Retake and Continue before submitting (off by default on both biometric
  /// scopes); `resultDelivery` says where a re-authentication's verdict lands,
  /// 'both' (the default: the SDK holds the person on one loading screen until
  /// the check settles, and the org's webhook receives it too), 'app' (the
  /// same wait, but the server sends no webhook for the check) or 'webhook'
  /// (fire-and-forget); `doneButton` (default true) hides the final screen's
  /// Done when the host app closes the flow itself from `onResult`. A flow key
  /// wins per field. See config/biometric_options.dart.
  final BiometricFlowConfig? biometric;

  /// Extra-info / compliance questionnaire asked after capture, before
  /// submission. Null or empty = no questionnaire step. Normally set by a
  /// resolved workflow.
  final QuestionnaireConfig? questionnaire;

  /// Proof-of-address document collection (after capture). Null or disabled =
  /// no PoA step. Normally set by a resolved workflow.
  final ProofOfAddressConfig? proofOfAddress;

  /// Artefacts the organisation keeps on file, each one named by the org.
  /// NOT the identity evidence the verification is decided on — the step is
  /// collection, and an unreadable upload never fails the check.
  /// Null or disabled = no step. Normally set by a resolved workflow.
  final SupportingDocumentsConfig? supportingDocuments;

  /// Address Intelligence — smart-address capture (map pin + optional door
  /// photo and directions). Null or disabled = no step. On a KYB flow the pin
  /// is the business premises. Normally set by a resolved workflow.
  final AddressCollectionConfig? addressCollection;

  /// The bank account step (config/bank_account.dart). Null or disabled = no
  /// step. Set by a resolved workflow.
  final WorkflowBankAccountConfig? bankAccount;

  /// A reviewer sent this attempt back to redo specific steps.
  ///
  /// Never set by a consumer and never part of a published workflow — it is
  /// stamped onto ONE session's config snapshot when somebody clicks "Send
  /// back", so it arrives through the hosted bootstrap like any other session
  /// config. Null means the ordinary full flow.
  final ResubmitConfig? resubmit;

  /// Email OTP verification step (after consent). Null or disabled = no step.
  final EmailVerificationConfig? emailVerification;

  /// Phone OTP verification step (after consent, after email). Null or disabled
  /// = no step.
  final PhoneVerificationConfig? phoneVerification;

  /// eMRTD chip (NFC) verification for chip-capable IDs (after document
  /// capture). Null or disabled = no step. Normally set by a resolved workflow.
  final NfcConfig? nfc;

  /// What the flow verifies: `'individual'` (default) or `'business'` (KYB).
  /// Normally set by a resolved workflow. Without one, `'business'` with
  /// [business] runs KYB from this config: the session is started as a business
  /// one, and the organisation needs KYB without a workflow switched on by
  /// Toden. When `'business'`, [business] carries the registry
  /// config and the flow is consent → business-details → (questionnaire) →
  /// submitted (no capture/liveness).
  final String subjectType;

  /// Workflow scope — what this flow verifies (null = the full verification).
  /// Only ever set by a resolved workflow config / hosted session snapshot.
  final String? scope;

  /// KYB registry config — present when [subjectType] is `'business'`.
  final WorkflowBusinessConfig? business;

  /// Custom copy by language then key, e.g. `{'en': {'common.continue':
  /// 'Next'}}`. Keys are the shared catalogue's (see lib/src/i18n/); unset or
  /// blank texts keep the SDK default. Normally set by a resolved workflow.
  final WorkflowTexts? texts;

  /// The language [texts] are shown in (BCP-47, e.g. `en`, `fr`). Default `en`.
  final String? language;

  /// Lets the person change the flow's language: a globe and the current
  /// language's code in the flow's header, on every screen but the
  /// full-screen cameras, opening a searchable list of every language. A
  /// workflow may set it; this wins over the workflow's. Default off.
  final bool? languageSelector;

  const VerificationConfig({
    required this.apiKey,
    this.country,
    this.workflowId,
    this.applicantWorkflowId,
    this.devUrl,
    this.countries,
    this.lockCountry = false,
    this.appCountry,
    this.multiId,
    this.idTypes,
    this.idSelectionLayout,
    this.enableSelfie = true,
    this.enableDocumentCapture = true,
    this.allowDocumentUpload = true,
    this.allowDocumentScan = true,
    this.documentReview = false,
    this.documentAudio = false,
    this.livenessAudio = false,
    this.enableLiveness = true,
    this.livenessMode = 'gestures',
    this.flashSequenceLength = 4,
    this.maxLivenessAttempts,
    this.showThemeToggle = true,
    this.progressStyle = VerificationProgressStyle.bar,
    this.disableClose = false,
    this.appearance,
    this.consent,
    this.success,
    this.userId,
    this.getUserToken,
    this.metadata,
    this.livenessConfig,
    this.voiceGuidance = const VoiceGuidanceConfig(),
    this.userData,
    this.deviceIntelligence = true,
    this.keyPeopleLinkRecovery = true,
    this.consentStep = true,
    this.silentCapture = true,
    this.livenessBrightScreen = true,
    this.livenessGestureGuide = true,
    this.livenessGestureSet,
    this.livenessDirectionCount,
    this.selfieReview,
    this.biometric,
    this.questionnaire,
    this.resubmit,
    this.proofOfAddress,
    this.supportingDocuments,
    this.addressCollection,
    this.bankAccount,
    this.emailVerification,
    this.phoneVerification,
    this.nfc,
    this.subjectType = 'individual',
    this.scope,
    this.business,
    this.texts,
    this.language,
    this.languageSelector,
  });

  /// Returns a copy with the given fields replaced. Used by the workflow merge
  /// to produce the effective config (flow-wins) before the flow mounts. Only
  /// the flow-controlled keys are exposed here; runtime data (apiKey, userId,
  /// userData, metadata) is never overridden by a workflow.
  VerificationConfig copyWith({
    String? country,
    List<WorkflowCountryOption>? countries,
    String? appCountry,
    MultiIdConfig? multiId,
    List<String>? idTypes,

    /// Set `idTypes` to null instead of keeping the current value.
    ///
    /// The workflow merge needs it: a multi-region flow declares its ID types
    /// PER COUNTRY and leaves the top-level list unset, so the consumer's prop
    /// has to be dropped — and `idTypes: null` cannot say that in a copyWith,
    /// where null means "keep".
    bool clearIdTypes = false,
    IdSelectionLayout? idSelectionLayout,
    bool? enableSelfie,
    bool? enableDocumentCapture,
    bool? allowDocumentUpload,
    bool? allowDocumentScan,
    bool? documentReview,
    bool? documentAudio,
    bool? livenessAudio,
    bool? enableLiveness,
    String? livenessMode,
    int? flashSequenceLength,
    int? maxLivenessAttempts,
    bool? showThemeToggle,
    VerificationProgressStyle? progressStyle,
    bool? disableClose,
    VerificationAppearance? appearance,
    VerificationConsentContent? consent,
    VerificationSuccessContent? success,
    VoiceGuidanceConfig? voiceGuidance,
    bool? deviceIntelligence,
    bool? keyPeopleLinkRecovery,
    bool? consentStep,
    bool? silentCapture,
    bool? livenessBrightScreen,
    bool? livenessGestureGuide,
    String? livenessGestureSet,
    int? livenessDirectionCount,
    bool? selfieReview,
    BiometricFlowConfig? biometric,
    QuestionnaireConfig? questionnaire,
    ResubmitConfig? resubmit,
    ProofOfAddressConfig? proofOfAddress,
    SupportingDocumentsConfig? supportingDocuments,
    AddressCollectionConfig? addressCollection,
    WorkflowBankAccountConfig? bankAccount,
    EmailVerificationConfig? emailVerification,
    PhoneVerificationConfig? phoneVerification,
    NfcConfig? nfc,
    String? subjectType,
    String? scope,
    WorkflowBusinessConfig? business,
    String? applicantWorkflowId,
    WorkflowTexts? texts,
    String? language,
    bool? languageSelector,
  }) =>
      VerificationConfig(
        apiKey: apiKey,
        country: country ?? this.country,
        workflowId: workflowId,
        applicantWorkflowId: applicantWorkflowId ?? this.applicantWorkflowId,
        devUrl: devUrl,
        countries: countries ?? this.countries,
        lockCountry: lockCountry,
        appCountry: appCountry ?? this.appCountry,
        multiId: multiId ?? this.multiId,
        idTypes: clearIdTypes ? null : (idTypes ?? this.idTypes),
        idSelectionLayout: idSelectionLayout ?? this.idSelectionLayout,
        enableSelfie: enableSelfie ?? this.enableSelfie,
        enableDocumentCapture:
            enableDocumentCapture ?? this.enableDocumentCapture,
        allowDocumentUpload: allowDocumentUpload ?? this.allowDocumentUpload,
        allowDocumentScan: allowDocumentScan ?? this.allowDocumentScan,
        documentReview: documentReview ?? this.documentReview,
        documentAudio: documentAudio ?? this.documentAudio,
        livenessAudio: livenessAudio ?? this.livenessAudio,
        enableLiveness: enableLiveness ?? this.enableLiveness,
        livenessMode: livenessMode ?? this.livenessMode,
        flashSequenceLength: flashSequenceLength ?? this.flashSequenceLength,
        maxLivenessAttempts: maxLivenessAttempts ?? this.maxLivenessAttempts,
        showThemeToggle: showThemeToggle ?? this.showThemeToggle,
        progressStyle: progressStyle ?? this.progressStyle,
        disableClose: disableClose ?? this.disableClose,
        appearance: appearance ?? this.appearance,
        consent: consent ?? this.consent,
        success: success ?? this.success,
        userId: userId,
        getUserToken: getUserToken,
        metadata: metadata,
        livenessConfig: livenessConfig,
        voiceGuidance: voiceGuidance ?? this.voiceGuidance,
        userData: userData,
        deviceIntelligence: deviceIntelligence ?? this.deviceIntelligence,
        keyPeopleLinkRecovery:
            keyPeopleLinkRecovery ?? this.keyPeopleLinkRecovery,
        consentStep: consentStep ?? this.consentStep,
        silentCapture: silentCapture ?? this.silentCapture,
        livenessBrightScreen: livenessBrightScreen ?? this.livenessBrightScreen,
        livenessGestureGuide: livenessGestureGuide ?? this.livenessGestureGuide,
        livenessGestureSet: livenessGestureSet ?? this.livenessGestureSet,
        livenessDirectionCount:
            livenessDirectionCount ?? this.livenessDirectionCount,
        selfieReview: selfieReview ?? this.selfieReview,
        biometric: biometric ?? this.biometric,
        questionnaire: questionnaire ?? this.questionnaire,
        resubmit: resubmit ?? this.resubmit,
        proofOfAddress: proofOfAddress ?? this.proofOfAddress,
        supportingDocuments: supportingDocuments ?? this.supportingDocuments,
        addressCollection: addressCollection ?? this.addressCollection,
        bankAccount: bankAccount ?? this.bankAccount,
        emailVerification: emailVerification ?? this.emailVerification,
        phoneVerification: phoneVerification ?? this.phoneVerification,
        nfc: nfc ?? this.nfc,
        subjectType: subjectType ?? this.subjectType,
        scope: scope ?? this.scope,
        business: business ?? this.business,
        texts: texts ?? this.texts,
        language: language ?? this.language,
        languageSelector: languageSelector ?? this.languageSelector,
      );
}

// ─── Submission callback ─────────────────────────────────────────────────────
//
// Fires immediately when the user completes the flow (the SDK has POSTed to
// /api/v1/verify and got back 202 with { verificationId, status: 'pending' }).
// This does NOT mean verification is done — the final result arrives later via
// webhook to the org's backend, or via polling /api/v1/status/:id.

class VerificationSubmission {
  final String verificationId;

  /// Always 'pending' at this point.
  final String status;
  final Map<String, dynamic> metadata;
  final DateTime submittedAt;

  const VerificationSubmission({
    required this.verificationId,
    required this.status,
    required this.metadata,
    required this.submittedAt,
  });
}

// ─── Error callback ──────────────────────────────────────────────────────────
//
// Fires only on TECHNICAL errors (network failure, invalid API key,
// insufficient credits, upload failure). It is NOT used for verification
// failures — those arrive asynchronously via webhook.

class VerificationError {
  /// Typed, documented error category. IDENTICAL to the web SDK's `VerificationErrorCode`
  /// so integrators get one consistent contract across platforms. One of:
  ///   • 'network_error'            — connection failure / timeout (after retries)
  ///   • 'invalid_api_key'          — server returned 401
  ///   • 'insufficient_credits'     — server returned 402 (see [details])
  ///   • 'upload_failed'            — /api/v1/upload failed (after retries)
  ///   • 'camera_permission_denied' — the user denied / the OS blocks camera access
  ///   • 'feature_disabled'         — server returned 403 (ID type / feature not enabled)
  ///   • 'invalid_workflow'         — the workflow is unknown, unpublished, or
  ///                                  can't be run by this SDK (KYB subject /
  ///                                  country / product mismatch)
  ///   • 'session_cancelled'        — the organisation (or Myaza support)
  ///                                  cancelled this verification session; it
  ///                                  cannot continue until it is uncancelled.
  ///                                  Reported once, beside the SDK's own
  ///                                  cancelled screen
  ///   • 'session_declined'         — the server declined this verification
  ///                                  session (a contact code used up on a
  ///                                  step with `declineOnLastAttempt`); it
  ///                                  cannot continue. Reported once, beside
  ///                                  the SDK's own declined screen
  ///   • 'already_verified'         — the workflow refuses a repeat and this
  ///                                  person is already approved on it. The
  ///                                  flow ends on the SDK's own "already
  ///                                  verified" screen; reported once, with
  ///                                  [verificationId] naming the existing
  ///                                  verification
  ///   • 'verification_pending'     — the workflow refuses a repeat and this
  ///                                  person's verification on it is still
  ///                                  being checked. Same screen, neutral
  ///                                  words; reported once, with
  ///                                  [verificationId]
  ///   • 'unknown'                  — anything else
  ///
  /// Voice guidance is text-to-speech *output* — it never records audio, and a
  /// refused microphone for document audio only silences the clip, so there is
  /// no microphone-permission code.
  final String code;
  final String message;

  /// For 'insufficient_credits': { required, balance, currency }.
  /// For 'already_verified' / 'verification_pending': { verificationId, status }.
  final Map<String, dynamic>? details;

  /// The verification this error is about, when the server named one. Set for
  /// 'already_verified' and 'verification_pending': the verification that
  /// already exists, so the app can update its own records. Null otherwise.
  final String? verificationId;

  const VerificationError({
    required this.code,
    required this.message,
    this.details,
    this.verificationId,
  });
}
