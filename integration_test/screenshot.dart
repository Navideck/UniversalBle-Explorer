// ignore_for_file: avoid_print

import 'dart:typed_data';

import 'package:device_preview/device_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:universal_ble/universal_ble.dart';
import 'package:universal_ble_example/data/mock_universal_ble.dart';
import 'package:universal_ble_example/data/scan_controller.dart';
import 'package:universal_ble_example/universal_ble_app.dart';

// Desktop screenshots (dark theme, 1280x800 @2 => 2560x1600).
//
// Run from the repository root:
//   flutter drive -t integration_test/screenshot.dart -d macOS
//
// Keep the app window visible and frontmost for the whole run: macOS stops
// vsync for occluded windows and tester.pump will stall.
//
// Output goes to assets/screenshots/ (written by test_driver/screenshot_test.dart,
// because the sandboxed app cannot write into the repository).

const _outputFolder = 'assets/screenshots';

const _batteryService = '0000180f-0000-1000-8000-00805f9b34fb';
const _deviceInfoService = '0000180a-0000-1000-8000-00805f9b34fb';
const _manufacturerCharacteristic = '00002a29-0000-1000-8000-00805f9b34fb';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Desktop screenshots',
    (tester) async {
      // Keep screenshot runs deterministic and out of the real app prefs.
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      UniversalBle.setInstance(MockUniversalBle());

      final scanController = ScanController();
      await scanController.syncState();

      final desktop = _desktopDevice();
      print('Screenshot step: pumping app');
      await tester.pumpWidget(
        DevicePreview(
          enabled: true,
          isToolbarVisible: false,
          defaultDevice: desktop,
          devices: [desktop],
          storage: const NoDevicePreviewStorage(),
          builder: (context) => UniversalBleApp(
            hasPermission: true,
            scanController: scanController,
            locale: DevicePreview.locale(context),
            builder: DevicePreview.appBuilder,
            themeMode: ThemeMode.dark,
            // Shot 1 needs the idle, empty state.
            autoStartScan: false,
          ),
        ),
      );

      print('Screenshot step: empty scanner');
      await _pumpFor(tester, const Duration(seconds: 2));
      await _capture(tester, binding, 'scanner_empty');

      print('Screenshot step: populated scanner');
      await tester.tap(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Scan'),
        ),
      );
      await _pumpUntil(
        tester,
        () => find.text('BLE Sensor').evaluate().isNotEmpty,
        description: 'mock devices',
      );
      await _pumpFor(tester, const Duration(milliseconds: 500));
      await _capture(tester, binding, 'scanner_devices');

      print('Screenshot step: disconnected details');
      await tester.tap(find.text('BLE Sensor'));
      await _pumpUntil(
        tester,
        () => find.text('Connect').evaluate().isNotEmpty,
        description: 'device details',
      );
      await tester.pump(const Duration(milliseconds: 300));

      // The initial "Connection: Disconnected" entry is noise for this state.
      await tester.tap(find.byTooltip('Clear all logs'));
      await _pumpFor(tester, const Duration(milliseconds: 500));
      await _capture(tester, binding, 'device_disconnected');

      print('Screenshot step: connected details');
      await tester.tap(find.text('Connect'));
      await _pumpUntil(
        tester,
        () => find.text(_batteryService).evaluate().isNotEmpty,
        description: 'discovered services',
      );
      await _pumpFor(tester, const Duration(milliseconds: 500));
      await _capture(tester, binding, 'device_connected');

      // Extra desktop-only shot: selected characteristic, read value in the log.
      print('Screenshot step: characteristic');
      await tester.tap(find.text(_deviceInfoService));
      // Let the expansion animation settle before tapping a child: the
      // characteristic exists in the tree while still clipped by the animation.
      await tester.pump(const Duration(milliseconds: 800));
      final characteristic = find.text(_manufacturerCharacteristic);
      await tester.ensureVisible(characteristic);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(characteristic);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.ensureVisible(find.text('Read'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Read'));
      await _pumpUntil(
        tester,
        () => find.textContaining('Read 2A29').evaluate().isNotEmpty,
        description: 'read log entry',
      );
      await _pumpFor(tester, const Duration(milliseconds: 500));
      await _capture(tester, binding, 'device_characteristic');

      scanController.dispose();
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}

/// The BT Cam-style fake desktop: no frame, 1280x800 logical, 2x density.
DeviceInfo _desktopDevice() {
  const size = Size(1280, 800);
  return DeviceInfo(
    identifier: const DeviceIdentifier(
      TargetPlatform.macOS,
      DeviceType.laptop,
      'APP_DESKTOP',
    ),
    name: 'APP_DESKTOP',
    pixelRatio: 2,
    safeAreas: EdgeInsets.zero,
    rotatedSafeAreas: EdgeInsets.zero,
    screenPath: Path()..addRect(Offset.zero & size),
    frameSize: size,
    screenSize: size,
    framePainter: const _EmptyFramePainter(),
  );
}

class _EmptyFramePainter extends CustomPainter {
  const _EmptyFramePainter();

  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Future<void> _capture(
  WidgetTester tester,
  IntegrationTestWidgetsFlutterBinding binding,
  String name,
) async {
  final path = '$_outputFolder/desktop_$name.png';
  await tester.pump(const Duration(milliseconds: 100));

  final context = tester.element(find.byType(MaterialApp).first);
  Object? error;
  Uint8List? bytes;
  var done = false;

  DevicePreview.screenshot(context).then((screenshot) {
    bytes = screenshot.bytes;
    done = true;
  }).catchError((Object exception, StackTrace stackTrace) {
    error = exception;
    done = true;
  });

  // RepaintBoundary.toImage only completes while frames keep arriving.
  for (var i = 0; i < 600 && !done; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }

  if (!done) {
    throw StateError('Timed out capturing $path');
  }
  if (error != null) {
    throw StateError('Failed to capture $path: $error');
  }

  binding.reportData ??= <String, dynamic>{};
  final screenshots =
      (binding.reportData!['screenshots'] ??= <dynamic>[]) as List<dynamic>;
  screenshots.add(<String, dynamic>{
    'screenshotName': path,
    'bytes': bytes,
  });
  print('Captured $path (${bytes!.length} bytes)');
}

Future<void> _pumpFor(WidgetTester tester, Duration duration) async {
  await tester.pump(duration);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  required String description,
  Duration timeout = const Duration(seconds: 15),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (condition()) return;
  }
  throw TestFailure('Timed out waiting for $description');
}
