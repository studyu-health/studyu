import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/services/invite_code_parser.dart';

class const InviteQrScannerScreen({
  super.key,
  @visibleForTesting final MobileScannerController? controller,
  @visibleForTesting
  final Duration webSlowStartDelay = const Duration(seconds: 6),
}) extends StatefulWidget {
  @override
  State<InviteQrScannerScreen> createState() => _InviteQrScannerScreenState();
}

class _InviteQrScannerScreenState()
    extends State<InviteQrScannerScreen>
    with WidgetsBindingObserver {
  late final MobileScannerController _controller;
  late final bool _ownsController;
  MobileScannerException? _startupError;
  Timer? _webHintTimer;
  bool _showWebHint = false;
  bool _hasResult = false;
  bool _wasInBackground = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ?? MobileScannerController(autoStart: false);
    if (_ownsController) {
      WidgetsBinding.instance.addObserver(this);
    }
    if (kIsWeb) {
      _webHintTimer = Timer(widget.webSlowStartDelay, () {
        if (mounted &&
            !_controller.value.isInitialized &&
            _startupError == null) {
          setState(() => _showWebHint = true);
        }
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_startScanner());
    });
  }

  Future<void> _startScanner() async {
    if (!mounted || !_ownsController) return;
    if (_controller.value.isRunning || _controller.value.isStarting) return;
    if (_startupError != null) setState(() => _startupError = null);
    try {
      await _controller.start();
    } on MobileScannerException catch (error) {
      if (mounted) setState(() => _startupError = error);
    } catch (error) {
      if (mounted) {
        setState(
          () => _startupError = MobileScannerException(
            errorCode: MobileScannerErrorCode.genericError,
            errorDetails: MobileScannerErrorDetails(message: error.toString()),
          ),
        );
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final hasPermission = _controller.value.hasCameraPermission;
    switch (state) {
      case AppLifecycleState.detached:
        return;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        _wasInBackground = true;
      case AppLifecycleState.resumed:
        // The permission dialog also resumes the app. Do not ask again after it.
        if (hasPermission || _wasInBackground) unawaited(_startScanner());
        _wasInBackground = false;
      case AppLifecycleState.inactive:
        if (hasPermission) unawaited(_controller.stop());
    }
  }

  @override
  void dispose() {
    _webHintTimer?.cancel();
    if (_ownsController) {
      WidgetsBinding.instance.removeObserver(this);
      unawaited(_controller.dispose());
    }
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_hasResult) return;

    for (final barcode in capture.barcodes) {
      final rawValue = barcode.rawValue;
      if (rawValue == null) continue;
      final code = inviteCodeFromScan(rawValue);
      if (code == null) continue;

      _hasResult = true;
      Navigator.of(context).pop(code);
      return;
    }
  }

  Widget _cancelButton(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white70),
        minimumSize: const Size(0, 48),
      ),
      onPressed: () => Navigator.of(context).pop(),
      child: Text(l10n.cancel),
    );
  }

  Widget _placeholderView(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: Colors.white),
              const SizedBox(height: 16),
              Text(
                l10n.camera_starting,
                style: const TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
              if (_showWebHint) ...[
                const SizedBox(height: 12),
                Text(
                  l10n.camera_starting_web_hint,
                  style: const TextStyle(color: Colors.white70),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 24),
              _cancelButton(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _errorView(BuildContext context, MobileScannerException error) {
    final l10n = AppLocalizations.of(context)!;
    final message = switch (error.errorCode) {
      MobileScannerErrorCode.permissionDenied => l10n.camera_access_denied,
      MobileScannerErrorCode.unsupported => l10n.no_camera_available,
      _ => l10n.camera_error,
    };

    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.camera_alt_outlined,
                color: Colors.white,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                message,
                style: const TextStyle(color: Colors.white),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              _cancelButton(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overlayView(BuildContext context, BoxConstraints constraints) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: Center(
            child: Container(
              key: const ValueKey('qr_scanner_viewfinder'),
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.primary, width: 3),
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            minimum: const EdgeInsets.all(24),
            child: Material(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                child: Text(
                  l10n.scan_invite_code_description,
                  style: const TextStyle(color: Colors.white),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          key: const ValueKey('qr_scanner_close'),
          tooltip: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close),
        ),
        title: Text(l10n.scan_invite_code),
        foregroundColor: Colors.white,
        backgroundColor: Colors.black,
      ),
      body: _startupError != null
          ? _errorView(context, _startupError!)
          : MobileScanner(
              controller: _controller,
              onDetect: _onDetect,
              useAppLifecycleState: false,
              placeholderBuilder: _placeholderView,
              errorBuilder: _errorView,
              overlayBuilder: _overlayView,
            ),
    );
  }
}
