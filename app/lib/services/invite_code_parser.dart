import 'package:flutter/foundation.dart';
import 'package:studyu_core/env.dart';

@visibleForTesting
String? debugInviteAppUrlOverride;

// Matches candidate URLs inside copied messages such as WhatsApp or email text.
final _embeddedUrlPattern = RegExp(
  r'(?:https?|studyu-app)://\S+',
  caseSensitive: false,
);
final _trailingPunctuationPattern = RegExp(r'''[.,;:!?)}\]>"']+$''');
const _rejectedLinkSchemes = {
  'http',
  'https',
  'studyu-app',
  'studyu',
  'javascript',
  'mailto',
  'tel',
  'sms',
  'ftp',
  'file',
  'data',
};

sealed class const _InviteUrlParseResult();

final class const _ValidInviteUrl(final String code)
    extends _InviteUrlParseResult;

final class const _MalformedStudyUUrl() extends _InviteUrlParseResult;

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

_InviteUrlParseResult _extractInviteFromUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null) return const _NotStudyUUrl();

  final webHosts = _supportedWebHosts();
  final rawPathSegments = uri.path.split('/');
  final isWebHost =
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      webHosts.contains(uri.host);
  final isAppInviteScheme = uri.scheme == 'studyu-app';

  String? encodedCode;
  var matchedStudyUInvitePath = false;

  if (isWebHost) {
    final segments =
        rawPathSegments.length == 4 &&
            rawPathSegments[1] == 'invite' &&
            rawPathSegments[3].isEmpty
        ? rawPathSegments.sublist(0, 3)
        : rawPathSegments;
    if (segments.length == 3 && segments[1] == 'invite') {
      matchedStudyUInvitePath = true;
      encodedCode = segments[2];
    }
  } else if (isAppInviteScheme) {
    if (uri.host == 'invite') {
      final segments = rawPathSegments.length == 3 && rawPathSegments[2].isEmpty
          ? rawPathSegments.sublist(0, 2)
          : rawPathSegments;
      if (segments.length == 2) {
        matchedStudyUInvitePath = true;
        encodedCode = segments[1];
      }
    } else if (uri.host.isEmpty) {
      final segments =
          rawPathSegments.length == 4 &&
              rawPathSegments[1] == 'invite' &&
              rawPathSegments[3].isEmpty
          ? rawPathSegments.sublist(0, 3)
          : rawPathSegments;
      if (segments.length == 3 && segments[1] == 'invite') {
        matchedStudyUInvitePath = true;
        encodedCode = segments[2];
      }
    }
  }

  if (!matchedStudyUInvitePath) return const _NotStudyUUrl();
  if (uri.userInfo.isNotEmpty || encodedCode == null || encodedCode.isEmpty) {
    return const _MalformedStudyUUrl();
  }

  try {
    final decoded = Uri.decodeComponent(encodedCode);
    if (decoded.trim().isEmpty) return const _MalformedStudyUUrl();
    return _ValidInviteUrl(decoded);
  } on FormatException {
    return const _MalformedStudyUUrl();
  }
}

/// Accepts a supported invite URL (standalone or embedded in copied text) or a plain code.
String? inviteCodeFromPaste(String value) {
  final input = value.trim();
  if (input.isEmpty) return null;

  final hasWhitespace = input.contains(RegExp(r'\s'));
  if (!hasWhitespace) {
    final uri = Uri.tryParse(input);
    if (uri == null) return input;
    if (uri.userInfo.isNotEmpty) return null;

    switch (_extractInviteFromUrl(input)) {
      case _ValidInviteUrl(:final code):
        return code;
      case _MalformedStudyUUrl():
        return null;
      case _NotStudyUUrl():
        // Designer codes may contain ':', so only reject text that is clearly a link.
        return uri.hasAuthority || _rejectedLinkSchemes.contains(uri.scheme)
            ? null
            : input;
    }
  }

  final urlMatches = _embeddedUrlPattern.allMatches(input).toList();
  if (urlMatches.isNotEmpty) {
    for (final match in urlMatches) {
      final rawCandidate = match.group(0)!;
      final candidate = rawCandidate.replaceFirst(
        _trailingPunctuationPattern,
        '',
      );
      if (candidate.isEmpty) continue;
      if (_extractInviteFromUrl(candidate) case _ValidInviteUrl(:final code)) {
        return code;
      }
    }
    return null;
  }

  return input;
}

/// Extracts an invite code from a supported URL or returns a raw code.
String? inviteCodeFromScan(String value) {
  final input = value.trim();
  if (input.isEmpty) return null;

  final hasWhitespace = input.contains(RegExp(r'\s'));
  if (!hasWhitespace) {
    switch (_extractInviteFromUrl(input)) {
      case _ValidInviteUrl(:final code):
        return code;
      case _MalformedStudyUUrl():
        final uri = Uri.tryParse(input);
        final segments = uri?.path.split('/') ?? const <String>[];
        final hasEmptyCode =
            uri != null &&
            ((uri.scheme == 'studyu-app' &&
                    uri.host == 'invite' &&
                    (segments.length < 2 || segments[1].isEmpty)) ||
                segments.length == 3 &&
                    segments[1] == 'invite' &&
                    segments[2].isEmpty ||
                segments.length == 4 &&
                    segments[1] == 'invite' &&
                    segments[2].isEmpty &&
                    segments[3].isEmpty);
        // Keep malformed percent-encoding strings for compatibility with scan tests.
        return hasEmptyCode ? null : input;
      case _NotStudyUUrl():
        return input;
    }
  }

  final urlMatches = _embeddedUrlPattern.allMatches(input).toList();
  for (final match in urlMatches) {
    final candidate = match
        .group(0)!
        .replaceFirst(_trailingPunctuationPattern, '');
    if (candidate.isEmpty) continue;
    if (_extractInviteFromUrl(candidate) case _ValidInviteUrl(:final code)) {
      return code;
    }
  }

  return input;
}
