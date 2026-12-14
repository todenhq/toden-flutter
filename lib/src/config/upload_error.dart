import 'dart:async' show TimeoutException;
import 'dart:io' show HttpException, SocketException;

import 'package:dio/dio.dart';

import '../services/api_service.dart' show VerificationApiException;
import '../services/upload_refusal.dart';

// ─── Why an upload failed, as one of a few kinds ─────────────────────────────
//
// A failed upload opens the error sheet (widgets/upload_error_sheet.dart): an
// icon, the kind as its title and one line on what to do. The kinds are a
// small closed set, the same in the web and React Native SDKs, so a person
// reads the same words for the same failure on every platform. Pure, so the
// order of the rules is testable without a network.

/// The kinds of upload failure the sheet names.
enum UploadErrorKind { offline, timeout, tooLarge, fileType, server, other }

/// A failure, classified: its kind, the keys of the sheet's title and line,
/// and the server's own sentence when the line should be that instead.
class UploadErrorInfo {
  const UploadErrorInfo({
    required this.kind,
    required this.titleKey,
    required this.messageKey,
    this.serverMessage,
  });

  final UploadErrorKind kind;
  final String titleKey;
  final String messageKey;

  /// The API's own message, for a refusal the kinds have no words for. Shown
  /// in place of [messageKey] when set.
  final String? serverMessage;
}

/// The title and line keys of each kind.
const Map<UploadErrorKind, ({String title, String body})> kUploadErrorKeys = {
  UploadErrorKind.offline: (title: 'uploadError.offline.title', body: 'uploadError.offline.body'),
  UploadErrorKind.timeout: (title: 'uploadError.timeout.title', body: 'uploadError.timeout.body'),
  UploadErrorKind.tooLarge: (title: 'uploadError.tooLarge.title', body: 'uploadError.tooLarge.body'),
  UploadErrorKind.fileType: (title: 'uploadError.fileType.title', body: 'uploadError.fileType.body'),
  UploadErrorKind.server: (title: 'uploadError.server.title', body: 'uploadError.server.body'),
  UploadErrorKind.other: (title: 'uploadError.other.title', body: 'uploadError.other.body'),
};

UploadErrorInfo _info(UploadErrorKind kind, {String? messageKey, String? serverMessage}) {
  final keys = kUploadErrorKeys[kind]!;
  return UploadErrorInfo(
    kind: kind,
    titleKey: keys.title,
    messageKey: messageKey ?? keys.body,
    serverMessage: serverMessage,
  );
}

/// The same failure with a step's own line for some kinds: the selfie says
/// "Your selfie could not be sent" where a document says "Your document has
/// not been sent". A server sentence, when there is one, still wins.
UploadErrorInfo withMessageKeys(UploadErrorInfo info, Map<UploadErrorKind, String>? messageKeys) {
  final own = messageKeys?[info.kind];
  if (own == null || info.serverMessage != null) return info;
  return UploadErrorInfo(kind: info.kind, titleKey: info.titleKey, messageKey: own);
}

/// The selfie's line where the document wording would say "document"
/// (presence.upload.failed).
const Map<UploadErrorKind, String> kSelfieUploadMessageKeys = {
  UploadErrorKind.offline: 'presence.upload.failed',
  UploadErrorKind.timeout: 'presence.upload.failed',
  UploadErrorKind.other: 'presence.upload.failed',
};

/// Whether the sheet offers "Choose another file": the file itself was the
/// problem, so sending it again cannot help.
bool uploadErrorSuggestsAnotherFile(UploadErrorKind kind) =>
    kind == UploadErrorKind.tooLarge || kind == UploadErrorKind.fileType;

/// Classifies a failed upload. [offline]: the device already knows it has no
/// connection. The rules, in order: offline, a timeout, no answer at all, a
/// locked PDF, too large, a file type refused, a server fault, anything else.
UploadErrorInfo classifyUploadError(Object error, {bool offline = false}) {
  if (offline) return _info(UploadErrorKind.offline);

  final status = _status(error);
  if (_timedOut(error) || status == 408 || status == 504) {
    return _info(UploadErrorKind.timeout);
  }
  if (_noAnswer(error, status)) return _info(UploadErrorKind.offline);

  if (_refusalCode(error) == kPdfPasswordProtected) {
    return _info(UploadErrorKind.fileType,
        messageKey: kUploadRefusalTextKeys[kPdfPasswordProtected]);
  }
  final said = _serverText(error);
  final lower = said?.toLowerCase() ?? '';
  if (status == 413 || lower.contains('too large')) {
    return _info(UploadErrorKind.tooLarge);
  }
  if (status == 415 ||
      lower.contains('mimetype') ||
      lower.contains('mime type') ||
      lower.contains('unsupported')) {
    return _info(UploadErrorKind.fileType);
  }
  if (status != null && status >= 500) return _info(UploadErrorKind.server);
  final fourXx = status != null && status >= 400 && status < 500;
  return _info(UploadErrorKind.other,
      serverMessage: fourXx ? _sentence(said) : null);
}

/// The HTTP status the failure carries; 0 or null when nothing answered.
int? _status(Object error) => switch (error) {
      VerificationApiException(:final statusCode) => statusCode,
      DioException(:final response) => response?.statusCode,
      _ => null,
    };

bool _timedOut(Object error) => switch (error) {
      TimeoutException() => true,
      VerificationApiException(error: 'timeout') => true,
      DioException(:final type) => type == DioExceptionType.connectionTimeout ||
          type == DioExceptionType.sendTimeout ||
          type == DioExceptionType.receiveTimeout,
      _ => false,
    };

/// Nothing answered: offline, the host not found, the connection refused or
/// cut. The SDK's own exception says so with a status of 0.
bool _noAnswer(Object error, int? status) => switch (error) {
      SocketException() || HttpException() => true,
      VerificationApiException() => status == 0,
      DioException(:final type, error: final cause) =>
        type == DioExceptionType.connectionError ||
            (type == DioExceptionType.unknown &&
                (cause is SocketException || cause is HttpException)),
      _ => false,
    };

/// The machine code of a refusal the SDK words itself, when there is one.
String? _refusalCode(Object error) => switch (error) {
      VerificationApiException(:final error) =>
        kUploadRefusalTextKeys.containsKey(error) ? error : null,
      DioException(:final response) => response?.data is Map<String, dynamic>
          ? uploadRefusalCode(response!.data as Map<String, dynamic>)
          : null,
      _ => null,
    };

/// What the server said: its message, else its `error` when that is words.
String? _serverText(Object error) => switch (error) {
      VerificationApiException(:final message, :final error) =>
        message ?? (error.contains(' ') ? error : null),
      DioException(:final response) => _bodyText(response?.data),
      _ => null,
    };

String? _bodyText(Object? data) {
  if (data is! Map) return null;
  for (final field in const ['message', 'error']) {
    final value = data[field];
    if (value is String) return value;
  }
  return null;
}

/// [text] when it reads as a sentence the person can be shown, else null.
String? _sentence(String? text) {
  final trimmed = text?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (!trimmed.contains(' ') || trimmed.length > 240) return null;
  if (trimmed.startsWith('Request failed with status')) return null;
  return trimmed;
}
