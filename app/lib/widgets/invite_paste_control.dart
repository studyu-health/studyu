import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const invitePasteControlViewType = 'studyu/invite_paste_control';

/// The iOS system paste button. iOS lets it read the clipboard without a prompt.
class const InvitePasteControl({
  super.key,
  required final String label,
  required final ValueChanged<String?> onPaste,
  final bool enabled = true,
  final bool expand = false,
  final Color? backgroundColor,
  final Color? foregroundColor,
}) extends StatefulWidget {
  @override
  State<InvitePasteControl> createState() => _InvitePasteControlState();
}

class _InvitePasteControlState() extends State<InvitePasteControl> {
  MethodChannel? _channel;
  double _width = 148;
  double _height = 48;

  @override
  void didUpdateWidget(InvitePasteControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled) {
      unawaited(_channel?.invokeMethod<void>('setEnabled', widget.enabled));
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  void _handleSizeChanged(Object? arguments) {
    if (!mounted || arguments is! Map) return;
    final rawWidth = arguments['width'];
    final rawHeight = arguments['height'];
    if (rawWidth is! num || rawHeight is! num) return;

    final nextWidth = rawWidth.toDouble();
    final nextHeight = rawHeight.toDouble();
    if ((nextWidth - _width).abs() < 0.5 &&
        (nextHeight - _height).abs() < 0.5) {
      return;
    }

    setState(() {
      _width = nextWidth;
      _height = nextHeight;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final view = UiKitView(
      viewType: invitePasteControlViewType,
      creationParams: {
        'label': widget.label,
        'enabled': widget.enabled,
        'backgroundColor':
            (widget.backgroundColor ?? colorScheme.secondaryContainer)
                .toARGB32(),
        'foregroundColor':
            (widget.foregroundColor ?? colorScheme.onSecondaryContainer)
                .toARGB32(),
      },
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        _channel = MethodChannel('${invitePasteControlViewType}_$id')
          ..setMethodCallHandler((call) async {
            if (call.method == 'paste') {
              if (widget.enabled) {
                widget.onPaste(call.arguments as String?);
              }
            } else if (call.method == 'sizeChanged') {
              _handleSizeChanged(call.arguments);
            }
          });
      },
    );

    return Semantics(
      label: widget.label,
      button: true,
      enabled: widget.enabled,
      child: IgnorePointer(
        ignoring: !widget.enabled,
        // Avoid LayoutBuilder inside AlertDialog(scrollable: true), which asks children for dry layout.
        child: ConstrainedBox(
          constraints: widget.expand
              ? BoxConstraints(minHeight: _height, maxHeight: _height)
              : BoxConstraints(
                  maxWidth: _width,
                  minHeight: _height,
                  maxHeight: _height,
                ),
          child: SizedBox(
            width: widget.expand ? double.infinity : _width,
            height: _height,
            child: view,
          ),
        ),
      ),
    );
  }
}
