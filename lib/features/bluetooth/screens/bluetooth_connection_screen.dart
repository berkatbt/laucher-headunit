import 'package:flutter/material.dart';

import '../../../core/widgets/glass_panel.dart';
import '../../../theme/app_colors.dart';
import '../controllers/obd_bluetooth_controller.dart';

class BluetoothConnectionScreen extends StatelessWidget {
  const BluetoothConnectionScreen({super.key, required this.controller});

  final ObdBluetoothController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Back to dashboard',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Bluetooth OBD-II',
                        style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 24,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh paired devices',
                      onPressed: controller.supported
                          ? controller.refreshDevices
                          : null,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                GlassPanel(
                  borderRadius: 18,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _statusIcon(controller.state),
                            color: _statusColor(controller.state),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _statusLabel(controller.state),
                              style: TextStyle(
                                color: _statusColor(controller.state),
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          if (controller.state == ObdBluetoothState.connected)
                            TextButton.icon(
                              onPressed: controller.disconnect,
                              icon: const Icon(Icons.link_off_rounded),
                              label: const Text('DISCONNECT'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        controller.message ??
                            'Connect a paired OBD-II adapter to read vehicle data.',
                        style: const TextStyle(
                          color: AppColors.secondaryText,
                          height: 1.4,
                        ),
                      ),
                      if (controller.state == ObdBluetoothState.connected) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _Reading(
                                label: 'RPM',
                                value:
                                    controller.rpm?.round().toString() ?? '--',
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _Reading(
                                label: 'SPEED',
                                value:
                                    controller.speedKmh?.round().toString() ??
                                    '--',
                                suffix: 'km/h',
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (controller.supported &&
                          controller.state != ObdBluetoothState.connected) ...[
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FilledButton.icon(
                            onPressed: controller.openBluetoothSettings,
                            icon: const Icon(Icons.bluetooth_searching_rounded),
                            label: const Text('PAIR NEW DEVICE'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'PAIRED DEVICES',
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: controller.devices.isEmpty
                      ? Center(
                          child: Text(
                            controller.supported
                                ? 'No paired devices found.'
                                : 'Bluetooth is not supported on this device.',
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: controller.devices.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final device = controller.devices[index];
                            final active =
                                device.address == controller.connectedAddress;
                            final isConnecting =
                                active &&
                                controller.state ==
                                    ObdBluetoothState.connecting;
                            final isConnected =
                                active &&
                                controller.state == ObdBluetoothState.connected;
                            return GlassPanel(
                              borderRadius: 14,
                              padding: EdgeInsets.zero,
                              child: ListTile(
                                leading: const Icon(
                                  Icons.bluetooth_rounded,
                                  color: AppColors.accentCyan,
                                ),
                                title: Text(
                                  device.name,
                                  style: const TextStyle(
                                    color: AppColors.primaryText,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  device.address,
                                  style: const TextStyle(
                                    color: AppColors.secondaryText,
                                  ),
                                ),
                                trailing: FilledButton(
                                  onPressed:
                                      controller.state ==
                                              ObdBluetoothState.connecting ||
                                          isConnected
                                      ? null
                                      : () => controller.connect(device),
                                  child: Text(
                                    isConnecting
                                        ? 'CONNECTING'
                                        : isConnected
                                        ? 'CONNECTED'
                                        : 'CONNECT',
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _statusLabel(ObdBluetoothState state) => switch (state) {
    ObdBluetoothState.unavailable => 'NOT AVAILABLE',
    ObdBluetoothState.bluetoothOff => 'BLUETOOTH OFF',
    ObdBluetoothState.disconnected => 'DISCONNECTED',
    ObdBluetoothState.connecting => 'CONNECTING',
    ObdBluetoothState.connected => 'CONNECTED',
    ObdBluetoothState.error => 'CONNECTION ERROR',
  };

  static IconData _statusIcon(ObdBluetoothState state) => switch (state) {
    ObdBluetoothState.connected => Icons.bluetooth_connected_rounded,
    ObdBluetoothState.connecting => Icons.bluetooth_searching_rounded,
    ObdBluetoothState.error ||
    ObdBluetoothState.unavailable => Icons.bluetooth_disabled_rounded,
    _ => Icons.bluetooth_rounded,
  };

  static Color _statusColor(ObdBluetoothState state) => switch (state) {
    ObdBluetoothState.connected => AppColors.success,
    ObdBluetoothState.connecting ||
    ObdBluetoothState.bluetoothOff => AppColors.warning,
    ObdBluetoothState.error ||
    ObdBluetoothState.unavailable => AppColors.danger,
    ObdBluetoothState.disconnected => AppColors.secondaryText,
  };
}

class _Reading extends StatelessWidget {
  const _Reading({required this.label, required this.value, this.suffix});

  final String label;
  final String value;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.secondaryText,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          suffix == null ? value : '$value $suffix',
          style: const TextStyle(
            color: AppColors.primaryText,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
