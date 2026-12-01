import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:studyu_app/theme.dart';

const invitePasteControlViewType = 'studyu/invite_paste_control';

/// The iOS system paste button. iOS lets it read the clipboard without a prompt.
class const InvitePasteControl({
  super.key,
  required final String label,
  required final ValueChanged<String?> onPaste,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 132,
      height: 44,
      child: UiKitView(
        viewType: invitePasteControlViewType,
        creationParams: {
          'label': label,
          // Low emphasis like the TextButton on Android and web: Continue stays the main action.
          'backgroundColor': Theme.of(context).colorScheme.surfaceContainerHigh
              .toARGB32(),
          'foregroundColor': inviteActionColor.toARGB32(),
        },
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: (id) =>
            MethodChannel(
              '${invitePasteControlViewType}_$id',
            ).setMethodCallHandler((call) async {
              if (call.method == 'paste') onPaste(call.arguments as String?);
            }),
      ),
    );
  }
}
