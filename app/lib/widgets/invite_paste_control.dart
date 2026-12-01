import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const invitePasteControlViewType = 'studyu/invite_paste_control';

/// The iOS system paste button. iOS lets it read the clipboard without a prompt.
class const InvitePasteControl({
  super.key,
  required final String label,
  required final ValueChanged<String?> onPaste,
}) extends StatefulWidget {
  @override
  State<InvitePasteControl> createState() => _InvitePasteControlState();
}

class _InvitePasteControlState() extends State<InvitePasteControl> {
  MethodChannel? _channel;

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 132,
      height: 44,
      child: UiKitView(
        viewType: invitePasteControlViewType,
        creationParams: {
          'label': widget.label,
          // Low emphasis like the TextButton on Android and web: Continue stays the main action.
          'backgroundColor': Theme.of(context).colorScheme.surfaceContainerHigh
              .toARGB32(),
          'foregroundColor': Theme.of(context).colorScheme.primary.toARGB32(),
        },
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: (id) {
          _channel = MethodChannel('${invitePasteControlViewType}_$id')
            ..setMethodCallHandler((call) async {
              if (call.method == 'paste') {
                widget.onPaste(call.arguments as String?);
              }
            });
        },
      ),
    );
  }
}
