import 'package:flutter/material.dart';

import '../config/verification_config.dart';
import '../i18n/language_pack.dart';
import 'workflow_gate.dart' show WorkflowResolveLoader;

/// Holds a flow back, behind the same loader a workflow resolves behind, until
/// its language pack is on the device (i18n/language_pack.dart), for at most
/// [kLanguagePackWait]. Passes straight through for English or a pack already
/// held, so most flows never see it.
class LanguagePackGate extends StatefulWidget {
  const LanguagePackGate({super.key, required this.config, required this.child});

  final VerificationConfig config;
  final Widget child;

  @override
  State<LanguagePackGate> createState() => _LanguagePackGateState();
}

class _LanguagePackGateState extends State<LanguagePackGate> {
  late bool _waiting = needsLanguagePack(widget.config);

  @override
  void initState() {
    super.initState();
    if (_waiting) {
      preloadFlowLanguage(widget.config).whenComplete(() {
        if (mounted) setState(() => _waiting = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) =>
      _waiting ? WorkflowResolveLoader(config: widget.config) : widget.child;
}
