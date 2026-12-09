import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/id_types.dart' show countryLabel;
import '../config/scope.dart';
import '../config/verification_config.dart';
import '../providers/verification_provider.dart';
import 'language.dart';
import 'language_pack.dart';
import 'translate.dart';

/// The supported language a config's flow is shown in: its `language`
/// (`auto` reads the device's), matched to a supported one.
String flowLanguageOf(VerificationConfig config) =>
    resolveLanguage(config.language, deviceLanguageTags());

/// The way the flow's language reads: right to left for Arabic, Hebrew and
/// Persian (the languages.json entries marked rtl), else left to right.
TextDirection flowTextDirectionOf(VerificationConfig config) =>
    isRightToLeft(flowLanguageOf(config))
        ? TextDirection.rtl
        : TextDirection.ltr;

/// [child] laid out in the way [config]'s flow language reads. The flow's own
/// route wraps itself in this; a route, sheet or dialog opened from the flow is
/// a sibling of that route, inherits the APP's direction, and so wraps itself
/// too (see [inFlowScope]).
Widget inFlowDirection(VerificationConfig config, Widget child) =>
    Directionality(textDirection: flowTextDirectionOf(config), child: child);

/// The [TextFn] for a config, in the flow's language: its custom copy in that
/// language, else this SDK's translation, else the English chain (see
/// resolveText). `{firstName}`, `{lastName}` and `{businessName}` are always
/// filled from `userData`, so any text may use them.
TextFn textFnFor(VerificationConfig config) {
  final language = flowLanguageOf(config);
  return createTextFn(
    config.texts,
    language,
    {
      'firstName': config.userData?.firstName,
      'lastName': config.userData?.lastName,
      'businessName': config.userData?.businessName,
    },
    languagePack(language),
  );
}

/// The flow's [TextFn], derived from the mounted config. Declares its
/// dependency so it is re-created inside each flow's scope, where the config
/// is overridden, rather than read from the root (which has no config).
final verificationTextProvider = Provider<TextFn>(
  (ref) => textFnFor(ref.watch(verificationConfigProvider)),
  dependencies: [verificationConfigProvider],
);

/// The flow's scope as seen from [context], or null outside a flow. A route
/// opened from inside the flow (a sheet, the cropper) is a SIBLING of the
/// flow's route, so it is handed this to keep reading the flow's texts.
ProviderContainer? flowScopeOf(BuildContext context) {
  try {
    return ProviderScope.containerOf(context, listen: false);
  } catch (_) {
    return null;
  }
}

/// [child] under [scope] when there is one, laid out in the way the flow's
/// language reads (a sibling route inherits the app's direction otherwise).
Widget inFlowScope(ProviderContainer? scope, Widget child) {
  if (scope == null) return child;
  VerificationConfig? config;
  try {
    config = scope.read(verificationConfigProvider);
  } catch (_) {
    config = null;
  }
  return UncontrolledProviderScope(
    container: scope,
    child: config == null ? child : inFlowDirection(config, child),
  );
}

extension VerificationTextContext on BuildContext {
  /// The flow's [TextFn]. Outside a flow's ProviderScope (a widget pumped on
  /// its own) it answers with the defaults, the way the web SDK's `useText`
  /// does outside its provider, so a shared widget never needs one.
  TextFn get verificationText {
    try {
      return textFnFor(ProviderScope.containerOf(this, listen: false)
          .read(verificationConfigProvider));
    } catch (_) {
      return defaultText;
    }
  }

  /// The flow's language code (`en` outside a flow), for names and formats
  /// that are not keyed texts: country names, dates, numbers.
  String get flowLanguage {
    try {
      return flowLanguageOf(ProviderScope.containerOf(this, listen: false)
          .read(verificationConfigProvider));
    } catch (_) {
      return kFallbackLanguage;
    }
  }

  /// A country's name in the flow's language (English outside a flow).
  String countryName(String code) => countryLabel(code, language: flowLanguage);

  /// Whether the flow is a SCOPED business workflow, whose screens name the
  /// company (config/scope.dart isScopedBusiness). False outside a flow.
  bool get scopedBusinessFlow {
    try {
      final config = ProviderScope.containerOf(this, listen: false)
          .read(verificationConfigProvider);
      return isScopedBusiness(config.subjectType, config.scope);
    } catch (_) {
      return false;
    }
  }
}
