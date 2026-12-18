import 'package:flutter/material.dart';

import '../../../core/widgets/glass_panel.dart';
import '../../../theme/app_colors.dart';

enum BluetoothStatus {
  connected,
  disconnected,
  connecting,
  bluetoothOff,
  error,
}

class ConnectionStatus extends StatelessWidget {
  const ConnectionStatus({
    super.key,
    this.bluetooth = BluetoothStatus.disconnected,
  });

  final BluetoothStatus bluetooth;

  @override
  Widget build(BuildContext context) {
    final (bluetoothLabel, bluetoothColor) = switch (bluetooth) {
      BluetoothStatus.connected => ('CONNECTED', AppColors.success),
      BluetoothStatus.connecting => ('CONNECTING', AppColors.warning),
      BluetoothStatus.bluetoothOff => ('OFF', AppColors.warning),
      BluetoothStatus.error => ('ERROR', AppColors.danger),
      BluetoothStatus.disconnected => ('DISCONNECTED', AppColors.secondaryText),
    };

    return _StatusChip(
      icon: bluetooth == BluetoothStatus.connected
          ? Icons.bluetooth_connected_rounded
          : Icons.bluetooth_rounded,
      label: 'BLUETOOTH',
      status: bluetoothLabel,
      color: bluetoothColor,
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.icon,
    required this.label,
    required this.status,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String status;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      borderRadius: 12,
      padding: EdgeInsets.zero,
      child: Container(
        height: 42,
        constraints: const BoxConstraints(minWidth: 112),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: 8,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                Text(
                  status,
                  style: TextStyle(
                    color: color,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
