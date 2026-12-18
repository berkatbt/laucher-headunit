import 'dart:async';

import 'package:flutter/material.dart';

import '../../bluetooth/controllers/obd_bluetooth_controller.dart';
import '../../bluetooth/screens/bluetooth_connection_screen.dart';
import '../../media/widgets/media_player_panel.dart';
import '../../rpm/widgets/rpm_gauge.dart';
import '../../speedometer/widgets/speedometer_gauge.dart';
import '../widgets/connection_status.dart';
import '../widgets/digital_clock.dart';
import '../widgets/quick_controls.dart';
import '../widgets/vehicle_telemetry_panel.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  final _bluetooth = ObdBluetoothController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_bluetooth.initialize());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_bluetooth.refreshDevices());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _bluetooth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _bluetooth,
      builder: (context, _) => Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              'lib/asset/banner.png',
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xA6030817), Color(0xE6030817)],
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 1366;
                  final horizontal = compact ? 12.0 : 20.0;
                  final vertical = compact ? 8.0 : 12.0;
                  final mediaWidth = compact ? 224.0 : 264.0;
                  final telemetryHeight = constraints.maxHeight < 740
                      ? 94.0
                      : 104.0;

                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      vertical,
                      horizontal,
                      vertical,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: compact ? 58 : 66,
                          child: Row(
                            children: [
                              const SizedBox(width: 250, child: DigitalClock()),
                              const Spacer(),
                              ConnectionStatus(
                                bluetooth: switch (_bluetooth.state) {
                                  ObdBluetoothState.connected =>
                                    BluetoothStatus.connected,
                                  ObdBluetoothState.connecting =>
                                    BluetoothStatus.connecting,
                                  ObdBluetoothState.bluetoothOff =>
                                    BluetoothStatus.bluetoothOff,
                                  ObdBluetoothState.error ||
                                  ObdBluetoothState.unavailable =>
                                    BluetoothStatus.error,
                                  _ => BluetoothStatus.disconnected,
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Row(
                            children: [
                              SizedBox(
                                width: mediaWidth,
                                child: const MediaPlayerPanel(),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    compact ? 6 : 12,
                                    6,
                                    compact ? 6 : 12,
                                    4,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: SpeedometerGauge(
                                          valueKmh: _bluetooth.speedKmh,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: RpmGauge(
                                          valueRpm: _bluetooth.rpm,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 58,
                                child: QuickControls(
                                  onBluetoothTap: () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            BluetoothConnectionScreen(
                                              controller: _bluetooth,
                                            ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: telemetryHeight,
                          child: VehicleTelemetryPanel(
                            obdOnline:
                                _bluetooth.state ==
                                ObdBluetoothState.connected,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
