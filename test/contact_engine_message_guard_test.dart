import 'package:flutter_test/flutter_test.dart';
import 'package:toden_flutter/src/config/contact_engine_copy.dart';
import 'package:toden_flutter/src/config/contact_engine_model.dart';
import 'package:toden_flutter/src/i18n/translate.dart';

// ─── Core's message: only when it is 1 to 200 characters ─────────────────────
//
// Round 5 decision 11, F5: a server `message` shows only when it is 1 to 200
// characters after trimming, and the trimmed text is what is shown;
// otherwise the SDK's own copy is used. Same rule
// on web and React Native. A customer's own override is never length-checked.

const _key = 'contact.error.engineUnavailable';
final _default = defaultText(_key);

String _shown(String? message, {WorkflowTexts? texts}) => refusalText(
    key: _key,
    serverMessage: message,
    texts: texts,
    language: 'en',
    t: defaultText);

void main() {
  test('1 to 200 characters after trimming is shown', () {
    expect(_shown('x'), 'x');
    expect(_shown('a' * 200), 'a' * 200);
    expect(_shown('  ${'a' * 200}  '), 'a' * 200);
  });

  test('the shown message is the trimmed one that was measured (SEC6-05)', () {
    expect(_shown('  hello \n'), 'hello');
    expect(_shown('\tx'), 'x');
    String? alert(String message) => engineErrorText(
        EngineError.engine(_key, message),
        t: defaultText);
    expect(alert('  padded  '), 'padded');
  });

  test('201 characters, or none after trimming, uses the SDK copy', () {
    expect(_shown('a' * 201), _default);
    expect(_shown('  ${'a' * 201}'), _default);
    expect(_shown('   '), _default);
    expect(_shown(''), _default);
    expect(_shown(null), _default);
  });

  test('the same rule holds on the engine alert', () {
    String? alert(String message) => engineErrorText(
        EngineError.engine(_key, message),
        t: defaultText);
    expect(alert('b' * 200), 'b' * 200);
    expect(alert('b' * 201), _default);
  });

  test('a customer override still wins over a long server message', () {
    final texts = parseWorkflowTexts({
      'en': {_key: 'c' * 300}
    });
    expect(_shown('d' * 300, texts: texts), 'c' * 300);
  });
}
