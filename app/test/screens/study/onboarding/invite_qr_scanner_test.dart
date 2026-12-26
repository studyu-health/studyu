import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/screens/study/onboarding/invite_qr_scanner.dart';

class _FakeMobileScannerPlatform({
  final Object? startError,
  final bool hangOnStart = false,
}) extends MobileScannerPlatform {
  final _barcodes = StreamController<BarcodeCapture?>.broadcast();
  final _torch = StreamController<TorchState>.broadcast();
  final _zoom = StreamController<double>.broadcast();

  @override
  Stream<BarcodeCapture?> get barcodesStream => _barcodes.stream;

  @override
  Stream<TorchState> get torchStateStream => _torch.stream;

  @override
  Stream<double> get zoomScaleStateStream => _zoom.stream;

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) {
    if (hangOnStart) {
      return Completer<MobileScannerViewAttributes>().future;
    }
    if (startError != null) return Future.error(startError!);
    return Future.value(
      const MobileScannerViewAttributes(
        cameraDirection: CameraFacing.back,
        currentTorchMode: TorchState.off,
        size: Size(1280, 720),
      ),
    );
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> pause() async {}

  @override
  Widget buildCameraView() => const SizedBox.shrink();

  @override
  Future<void> dispose() async {
    await _barcodes.close();
    await _torch.close();
    await _zoom.close();
  }
}

Widget _wrapScanner() {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<String>(
              builder: (_) => const InviteQrScannerScreen(),
            ),
          ),
          child: const Text('Scan'),
        ),
      ),
    ),
  );
}

void main() {
  late MobileScannerPlatform originalPlatform;

  setUp(() {
    originalPlatform = MobileScannerPlatform.instance;
  });

  tearDown(() {
    MobileScannerPlatform.instance = originalPlatform;
  });

  testWidgets('placeholder shows single close button and no viewfinder', (
    tester,
  ) async {
    MobileScannerPlatform.instance = _FakeMobileScannerPlatform(
      hangOnStart: true,
    );
    await tester.pumpWidget(_wrapScanner());
    await tester.tap(find.text('Scan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('qr_scanner_close')), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.text('Starting camera…'), findsOneWidget);
    expect(find.byKey(const ValueKey('qr_scanner_viewfinder')), findsNothing);
    expect(
      find.text('Point your camera at the invitation QR code.'),
      findsNothing,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(InviteQrScannerScreen), findsNothing);
  });

  for (final testCase in [
    (
      name: 'permission denied',
      error: const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      ),
      message: 'Camera access was denied',
    ),
    (
      name: 'unsupported camera',
      error: const MobileScannerException(
        errorCode: MobileScannerErrorCode.unsupported,
      ),
      message: 'No camera',
    ),
    (
      name: 'generic startup error',
      error: StateError('camera crashed'),
      message: 'Could not start the camera',
    ),
  ]) {
    testWidgets('${testCase.name} hides viewfinder and shows cancel action', (
      tester,
    ) async {
      MobileScannerPlatform.instance = _FakeMobileScannerPlatform(
        startError: testCase.error,
      );
      await tester.pumpWidget(_wrapScanner());
      await tester.tap(find.text('Scan'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('qr_scanner_close')), findsOneWidget);
      expect(find.byType(BackButton), findsNothing);
      expect(find.byKey(const ValueKey('qr_scanner_viewfinder')), findsNothing);
      expect(
        find.text('Point your camera at the invitation QR code.'),
        findsNothing,
      );
      expect(find.text('Cancel'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(InviteQrScannerScreen), findsNothing);
    });
  }
}
