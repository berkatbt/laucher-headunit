import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:retrohu_no_map/features/bluetooth/controllers/obd_bluetooth_controller.dart';
import 'package:retrohu_no_map/features/bluetooth/screens/bluetooth_connection_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const methodChannel = MethodChannel('retrohu/obd_bluetooth');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final originalPlatform = debugDefaultTargetPlatformOverride;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = originalPlatform;
    messenger.setMockMethodCallHandler(methodChannel, null);
  });

  test(
    'requests Android to enable Bluetooth when starting with it off',
    () async {
      final calls = <String>[];
      messenger.setMockMethodCallHandler(methodChannel, (call) async {
        calls.add(call.method);
        if (call.method == 'getPairedDevices') {
          return <String, Object?>{
            'available': true,
            'enabled': false,
            'devices': const [],
          };
        }
        return null;
      });

      final controller = ObdBluetoothController();
      addTearDown(controller.dispose);

      await controller.initialize();

      expect(calls, ['getPairedDevices', 'requestBluetoothEnable']);
    },
  );

  testWidgets('shows the selected adapter as connecting until it is ready', (
    tester,
  ) async {
    final controller = ObdBluetoothController()
      ..devices = const [
        ObdBluetoothDevice(name: 'OBD-II', address: '00:11:22:33:44:55'),
      ]
      ..connectedAddress = '00:11:22:33:44:55'
      ..state = ObdBluetoothState.connecting;
    addTearDown(controller.dispose);
    debugDefaultTargetPlatformOverride = originalPlatform;

    await tester.pumpWidget(
      MaterialApp(home: BluetoothConnectionScreen(controller: controller)),
    );

    expect(find.text('CONNECTING'), findsNWidgets(2));
    expect(find.text('CONNECTED'), findsNothing);
  });
}
