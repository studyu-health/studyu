import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const inviteClipboardHintChannelName = 'studyu/invite_clipboard_hint';

enum ClipboardInviteHint() {
  url,
  text,
  empty,
  unknown,
}

/// Detects whether the clipboard likely has a link or text without reading it.
///
/// On iOS, this uses `UIPasteboard.general.hasStrings` and `detectPatterns`,
/// which do not trigger the system paste prompt.
/// On Android, `Clipboard.hasStrings()` checks metadata only and does not
/// show the clipboard toast.
/// On Web, this returns [ClipboardInviteHint.unknown] to avoid browser prompts.
Future<ClipboardInviteHint> detectClipboardInviteHint() async {
  if (kIsWeb) return ClipboardInviteHint.unknown;
  try {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final hint = await const MethodChannel(inviteClipboardHintChannelName)
          .invokeMethod<String>('detectHint');
      return switch (hint) {
        'url' => ClipboardInviteHint.url,
        'text' => ClipboardInviteHint.text,
        'empty' => ClipboardInviteHint.empty,
        _ => ClipboardInviteHint.unknown,
      };
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final hasStrings = await Clipboard.hasStrings();
      return hasStrings ? ClipboardInviteHint.text : ClipboardInviteHint.empty;
    }
  } catch (_) {
    return ClipboardInviteHint.unknown;
  }
  return ClipboardInviteHint.unknown;
}
