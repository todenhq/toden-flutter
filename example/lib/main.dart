import 'package:flutter/material.dart';
import 'package:toden_flutter/toden_flutter.dart';

// Credentials come from --dart-define so no real key is ever committed here.
// Against a local kyc-core, pass all three:
//
//   flutter run \
//     --dart-define=TODEN_API_KEY=pk_dev_... \
//     --dart-define=TODEN_DEV_SERVER=http://$(ipconfig getifaddr en0):3001 \
//     --dart-define=TODEN_WORKFLOW_ID=wf_...
//
// The key prefix picks the environment, so TODEN_DEV_SERVER is read only by a
// `pk_dev_*` key. A `pk_test_*` key targets staging and ignores it, which is
// why the placeholder default below cannot reach a machine on your desk.
const String kApiKey = String.fromEnvironment(
  'TODEN_API_KEY',
  defaultValue: 'pk_test_xxxxxxxxxxxxxxxxxxxxxxxx',
);
const String kDevServer = String.fromEnvironment('TODEN_DEV_SERVER');
const String kWorkflowId = String.fromEnvironment('TODEN_WORKFLOW_ID');

/// The country this person is from (ISO-2), e.g. `--dart-define=TODEN_COUNTRY=ZA`.
/// On a workflow that offers several countries the picker opens on it; with
/// `TODEN_LOCK_COUNTRY=true` there is no picker.
const String kCountry = String.fromEnvironment('TODEN_COUNTRY');
const bool kLockCountry = bool.fromEnvironment('TODEN_LOCK_COUNTRY');
// The org's user reference. Address presence reports only for a named user.
const String kUserId = String.fromEnvironment('TODEN_USER_ID', defaultValue: 'usr_123');
// The person's email, passed as userData. Optional: it also lets the flow
// offer an address they saved before without an email step.
const String kUserEmail = String.fromEnvironment('TODEN_USER_EMAIL');
// The person's name, passed as userData, so the flow greets them and checks
// the name on their ID against it. Optional, like the email.
const String kFirstName = String.fromEnvironment('TODEN_FIRST_NAME');
const String kLastName = String.fromEnvironment('TODEN_LAST_NAME');
const bool kHasUserData = kUserEmail != '' || kFirstName != '' || kLastName != '';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      title: 'Toden Identity Example',
      debugShowCheckedModeBanner: false,
      home: HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Seeded from the --dart-define values, editable on the phone: the same
  // User ID twice is the same person (a workflow refusing repeats then shows
  // "You're already verified"), and the name is compared with the ID's.
  final _userId = TextEditingController(text: kUserId);
  final _firstName = TextEditingController(text: kFirstName);
  final _lastName = TextEditingController(text: kLastName);

  @override
  void dispose() {
    _userId.dispose();
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  void _startVerification(BuildContext context) {
    FocusScope.of(context).unfocus();
    final userId = _userId.text.trim().isEmpty ? kUserId : _userId.text.trim();
    final firstName = _firstName.text.trim();
    final lastName = _lastName.text.trim();
    final hasUserData = kUserEmail != '' || firstName.isNotEmpty || lastName.isNotEmpty;
    // On-device liveness ships inside the SDK and is on by default — no setup
    // needed. The flow uploads media and submits, then returns immediately;
    // the verification result is delivered asynchronously via webhook.
    Verification.show(
      context: context,
      config: VerificationConfig(
        // The environment is derived from the key prefix — a `pk_test_*` key
        // targets staging automatically (no `environment` parameter).
        apiKey: kApiKey,
        devUrl: kDevServer.isEmpty ? null : kDevServer,
        workflowId: kWorkflowId.isEmpty ? null : kWorkflowId,
        userId: userId,
        userData: hasUserData
            ? UserData(
                firstName: firstName.isEmpty ? null : firstName,
                lastName: lastName.isEmpty ? null : lastName,
                email: kUserEmail == '' ? null : kUserEmail,
              )
            : null,
        // A workflow declares its own countries and ID types, so these are
        // omitted when one is set. Passing them anyway narrows a multi-region
        // flow to this hardcoded list: such a flow keeps its ID types per
        // country and leaves the top-level list unset, and the merge treats
        // "unset" as "the flow did not define it" and keeps the prop.
        country: kCountry.isNotEmpty ? kCountry : (kWorkflowId.isEmpty ? 'NG' : null),
        lockCountry: kLockCountry,
        idTypes: kWorkflowId.isEmpty ? const ['bvn', 'nin', 'passport'] : null,
        enableSelfie: true,
        enableDocumentCapture: true,
        enableLiveness: true,
        appearance: const VerificationAppearance(
          companyName: 'Toden',
          theme: VerificationThemeMode.light,
        ),
        metadata: {'userId': userId},
      ),
      onSubmit: (VerificationSubmission submission) {
        // Fires once the server accepts the submission. `status` is always
        // 'pending' here — the final outcome arrives later via webhook (or by
        // polling GET /api/v1/status/:verificationId).
        debugPrint('Submitted: ${submission.verificationId}');
      },
      onError: (VerificationError error) {
        // Technical errors, and a run that ends on its own screen (a cancelled
        // or declined session, or a refused repeat). Verification *failures*
        // never come through here.
        debugPrint('Error (${error.code}): ${error.message}');
      },
      onClose: () => debugPrint('KYC closed'),
    );
  }

  Widget _field(TextEditingController controller, String label, {String? hint, bool name = false}) {
    return TextField(
      controller: controller,
      autocorrect: false,
      textCapitalization: name ? TextCapitalization.words : TextCapitalization.none,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.black54);
    return Scaffold(
      appBar: AppBar(title: const Text('Toden Example')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            _field(_userId, 'User ID', hint: kUserId),
            const SizedBox(height: 6),
            Text('Sent as userId. The same ID twice is the same person.', style: muted),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(child: _field(_firstName, 'First name', hint: 'Jane', name: true)),
                const SizedBox(width: 12),
                Expanded(child: _field(_lastName, 'Last name', hint: 'Doe', name: true)),
              ],
            ),
            const SizedBox(height: 6),
            Text('Sent as userData and compared with the name on the document. Leave both empty to send no name.', style: muted),
            const SizedBox(height: 28),
            SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: () => _startVerification(context),
                child: const Text('Verify Identity'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
