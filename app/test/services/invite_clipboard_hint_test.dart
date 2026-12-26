import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studyu_app/services/invite_clipboard_hint.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'detectClipboardInviteHint maps iOS channel hints without reading text',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      var clipboardReads = 0;
      Object? response = 'url';

      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') clipboardReads++;
        return null;
      });
      messenger.setMockMethodCallHandler(
        const MethodChannel(inviteClipboardHintChannelName),
        (call) async {
          expect(call.method, 'detectHint');
          if (response is PlatformException) throw response;
          return response;
        },
      );
      addTearDown(() {
        messenger
          ..setMockMethodCallHandler(SystemChannels.platform, null)
          ..setMockMethodCallHandler(
            const MethodChannel(inviteClipboardHintChannelName),
            null,
          );
      });

      expect(await detectClipboardInviteHint(), ClipboardInviteHint.url);
      response = 'text';
      expect(await detectClipboardInviteHint(), ClipboardInviteHint.text);
      response = 'empty';
      expect(await detectClipboardInviteHint(), ClipboardInviteHint.empty);
      response = 'other';
      expect(await detectClipboardInviteHint(), ClipboardInviteHint.unknown);
      response = PlatformException(code: 'unavailable');
      expect(await detectClipboardInviteHint(), ClipboardInviteHint.unknown);
      expect(clipboardReads, 0);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  testWidgets(
    'detectClipboardInviteHint uses Clipboard.hasStrings on Android without reading text',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      var clipboardReads = 0;
      Object? hasStringsResponse = {'value': true};

      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.getData') clipboardReads++;
        if (call.method == 'Clipboard.hasStrings') {
          if (hasStringsResponse is PlatformException) throw hasStringsResponse;
          return hasStringsResponse;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      expect(await detectClipboardInviteHint(), ClipboardInviteHint.text);
      hasStringsResponse = {'value': false};
      expect(await detectClipboardInviteHint(), ClipboardInviteHint.empty);
      hasStringsResponse = PlatformException(code: 'denied');
      expect(await detectClipboardInviteHint(), ClipboardInviteHint.unknown);
      expect(clipboardReads, 0);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
