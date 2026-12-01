import 'package:studyu_core/env.dart';

/// Accepts a supported invite URL or a plain code.
String? inviteCodeFromPaste(String value) {
  final input = value.trim();
  if (input.isEmpty) return null;
  final uri = Uri.tryParse(input);
  if (uri == null) return input;
  if (uri.userInfo.isNotEmpty) return null;
  final code = inviteCodeFromScan(input);
  if (code != input) return code == null || code.trim().isEmpty ? null : code;
  // Designer codes may contain ':', so only reject text that is clearly a link.
  const linkSchemes = {'http', 'https', 'studyu-app', 'javascript'};
  return uri.hasAuthority || linkSchemes.contains(uri.scheme) ? null : input;
}

/// Extracts an invite code from a supported URL or returns a raw code.
String? inviteCodeFromScan(String value) {
  final input = value.trim();
  if (input.isEmpty) return null;

  final uri = Uri.tryParse(input);
  if (uri == null) return input;

  final rawPathSegments = uri.path.split('/');
  final webHosts = {'app.studyu.health'};
  try {
    final configuredHost = Uri.parse(appUrl ?? '').host;
    if (configuredHost.isNotEmpty) webHosts.add(configuredHost);
  } catch (_) {
    // The environment is not initialized in pure parser tests.
  }
  final isWebInvite =
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      webHosts.contains(uri.host) &&
      rawPathSegments.length == 3 &&
      rawPathSegments[1] == 'invite';
  final isAppInvite =
      uri.scheme == 'studyu-app' &&
      ((uri.host == 'invite' && rawPathSegments.length == 2) ||
          (uri.host.isEmpty &&
              rawPathSegments.length == 3 &&
              rawPathSegments[1] == 'invite'));

  if (isWebInvite || isAppInvite) {
    final encodedCode = isAppInvite && uri.host == 'invite'
        ? rawPathSegments[1]
        : rawPathSegments[2];
    if (encodedCode.isEmpty) return null;
    try {
      return Uri.decodeComponent(encodedCode);
    } catch (_) {
      return input;
    }
  }

  return input;
}
