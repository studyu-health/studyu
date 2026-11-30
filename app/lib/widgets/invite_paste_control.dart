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
    // The system label is drawn blank at accessibility text sizes, so show the icon only.
    final iconOnly = MediaQuery.textScalerOf(context).scale(14) >= 21;
    return SizedBox(
      width: 132,
      height: 44,
      child: UiKitView(
        key: ValueKey(iconOnly),
        viewType: invitePasteControlViewType,
        creationParams: {
          'label': label,
          'iconOnly': iconOnly,
          'backgroundColor': inviteActionColor.toARGB32(),
          'foregroundColor': Colors.white.toARGB32(),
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
