import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:studyu_app/l10n/app_localizations.dart';
import 'package:studyu_app/screens/study/onboarding/invite_qr_scanner.dart';

class _FakeMobileScannerPlatform({
  var Object? startError,
  final bool hangOnStart = false,
}) extends MobileScannerPlatform {
  int starts = 0;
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
    starts++;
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

  Future<void> changeLifecycle(
    WidgetTester tester,
    List<AppLifecycleState> states,
  ) async {
    for (final state in states) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  const permissionDialog = [
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];
  const visitToSettings = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  testWidgets('starts the camera after access was granted in Settings', (
    tester,
  ) async {
    final platform = _FakeMobileScannerPlatform(
      startError: const MobileScannerException(
        errorCode: MobileScannerErrorCode.permissionDenied,
      ),
    );
    MobileScannerPlatform.instance = platform;
    final deniedMessage = lookupAppLocalizations(const Locale('en'))
        .camera_access_denied;
    await tester.pumpWidget(_wrapScanner());
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    expect(platform.starts, 1);

    await changeLifecycle(tester, permissionDialog);
    expect(platform.starts, 1);
    expect(find.text(deniedMessage), findsOneWidget);

    platform.startError = null;
    await changeLifecycle(tester, visitToSettings);
    expect(platform.starts, 2);
    expect(find.text(deniedMessage), findsNothing);
    expect(find.byKey(const ValueKey('qr_scanner_viewfinder')), findsOneWidget);
  });

  testWidgets('does not run the camera behind a startup error', (tester) async {
    final platform = _FakeMobileScannerPlatform(
      startError: StateError('camera crashed'),
    );
    MobileScannerPlatform.instance = platform;
    await tester.pumpWidget(_wrapScanner());
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
    final message = lookupAppLocalizations(const Locale('en')).camera_error;
    expect(find.text(message), findsOneWidget);

    platform.startError = null;
    await changeLifecycle(tester, visitToSettings);
    expect(find.text(message), findsOneWidget);
    expect(platform.starts, 1);
  });

  testWidgets('does not start the camera twice while it starts', (
    tester,
  ) async {
    final platform = _FakeMobileScannerPlatform(hangOnStart: true);
    MobileScannerPlatform.instance = platform;
    await tester.pumpWidget(_wrapScanner());
    await tester.tap(find.text('Scan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    for (final state in visitToSettings) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(milliseconds: 300));

    expect(platform.starts, 1);
    expect(find.text('Starting camera…'), findsOneWidget);
  });
}
