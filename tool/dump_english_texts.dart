// Prints every text this SDK can show, as JSON (key to English), for the
// translation pipeline (scripts/i18n/extract.mjs at the repo root). Run with:
//   dart run tool/dump_english_texts.dart
import 'dart:convert';
import 'dart:io';

import 'package:toden_flutter/src/i18n/english_texts.dart';

void main() {
  stdout.write(jsonEncode(kEnglishTexts));
}
