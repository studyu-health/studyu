import 'package:flutter/foundation.dart';
import 'package:studyu_core/env.dart';

@visibleForTesting
String? debugInviteAppUrlOverride;

// Matches candidate URLs inside copied messages such as WhatsApp or email text.
final _embeddedUrlPattern = RegExp(
  r'(?:https?|studyu-app)://\S+',
  caseSensitive: false,
);
final _trailingPunctuationPattern = RegExp(r'''[.,;:!?)}\]>"'“”‘’«»‹›*`]+$''');
final _whitespacePattern = RegExp(r'\s');
final _invitePathPattern = RegExp(r'^/invite/([^/]*)/?$');
// Links without `//`. Codes such as `study:2026` have other schemes.
const _opaqueLinkSchemes = {'javascript', 'mailto', 'tel', 'sms', 'data'};

sealed class const _InviteUrlParseResult();

final class const _ValidInviteUrl(final String code)
    extends _InviteUrlParseResult;

final class const _MalformedStudyUUrl({final bool hasEmptyCode = false})
    extends _InviteUrlParseResult;

final class const _NotStudyUUrl() extends _InviteUrlParseResult;

Set<String> _supportedWebHosts() {
  final webHosts = {'app.studyu.health', 'app.dev.studyu.health'};
  try {
    final configuredHost = Uri.parse(debugInviteAppUrlOverride ?? appUrl ?? '')
        .host;
    if (configuredHost.isNotEmpty) {
      webHosts.add(configuredHost);
      if (configuredHost == 'localhost') {
        webHosts.add('127.0.0.1');
      } else if (configuredHost == '127.0.0.1') {
        webHosts.add('localhost');
      }
    }
  } catch (_) {
    // The environment is not initialized in pure parser tests.
  }
  return webHosts;
}

String? _studyUPath(Uri uri) {
  final isWeb = uri.scheme == 'http' || uri.scheme == 'https';
  if (isWeb) return _supportedWebHosts().contains(uri.host) ? uri.path : null;
  if (uri.scheme != 'studyu-app') return null;
  return switch (uri.host) {
    'invite' => '/invite${uri.path}',
    '' => uri.path,
    _ => null,
  };
}

_InviteUrlParseResult _extractInviteFromUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl);
  final path = uri == null ? null : _studyUPath(uri);
  final encodedCode = path == null
      ? null
      : _invitePathPattern.firstMatch(path)?.group(1);
  if (uri == null || encodedCode == null) return const _NotStudyUUrl();
  if (encodedCode.isEmpty) return const _MalformedStudyUUrl(hasEmptyCode: true);
  if (uri.userInfo.isNotEmpty) return const _MalformedStudyUUrl();

  try {
    final decoded = Uri.decodeComponent(encodedCode);
    if (decoded.trim().isEmpty) return const _MalformedStudyUUrl();
    return _ValidInviteUrl(decoded);
  } on FormatException {
    return const _MalformedStudyUUrl();
  }
}

String? _codeFromUrl(String url) => switch (_extractInviteFromUrl(url)) {
  _ValidInviteUrl(:final code) => code,
  _ => null,
};

/// The first StudyU invite link in [input], without and with the punctuation after it.
({String code, String? withPunctuation})? _embeddedInvite(String input) {
  for (final match in _embeddedUrlPattern.allMatches(input)) {
    final url = match.group(0)!;
    final code = _codeFromUrl(
      url.replaceFirst(_trailingPunctuationPattern, ''),
    );
    if (code != null) return (code: code, withPunctuation: _codeFromUrl(url));
  }
  return null;
}

bool _looksLikeLink(String input) {
  if (_embeddedUrlPattern.hasMatch(input)) return true;
  if (input.contains(_whitespacePattern)) return false;
  final uri = Uri.tryParse(input);
  if (uri == null) return false;
  if (uri.scheme.isEmpty) return uri.host.contains('.');
  return uri.hasAuthority || _opaqueLinkSchemes.contains(uri.scheme);
}

/// Accepts a supported invite URL (standalone or embedded in copied text) or a plain code.
String? inviteCodeFromPaste(String value) {
  final input = value.trim();
  if (input.isEmpty) return null;
  if (!input.contains(_whitespacePattern)) {
    final code = _codeFromUrl(input);
    if (code != null) return code;
  }
  final embedded = _embeddedInvite(input);
  if (embedded != null) return embedded.code;
  return _looksLikeLink(input) ? null : input;
}

/// Extracts an invite code from a supported URL or returns a raw code.
String? inviteCodeFromScan(String value) {
  final input = value.trim();
  if (input.isEmpty) return null;
  if (!input.contains(_whitespacePattern)) {
    switch (_extractInviteFromUrl(input)) {
      case _ValidInviteUrl(:final code):
        return code;
      case _MalformedStudyUUrl(:final hasEmptyCode):
        // Keep malformed percent-encoding strings for compatibility with scan tests.
        return hasEmptyCode ? null : input;
      case _NotStudyUUrl():
        break;
    }
  }
  return _embeddedInvite(input)?.code ?? input;
}

/// The second code to look up when [code], parsed from [value], does not exist.
///
/// A final period can end the sentence or belong to the code. Only a lookup can tell.
String? otherInviteCode(String value, String code) {
  final embedded = _embeddedInvite(value);
  final other = embedded?.code == code
      ? embedded?.withPunctuation
      : embedded?.code;
  return other == code ? null : other;
}
