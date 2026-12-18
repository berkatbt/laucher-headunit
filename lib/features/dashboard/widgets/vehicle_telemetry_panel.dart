import 'package:flutter/material.dart';

import '../../../core/widgets/glass_panel.dart';
import '../../../theme/app_colors.dart';

class VehicleTelemetryPanel extends StatelessWidget {
  const VehicleTelemetryPanel({super.key, this.obdOnline = false});

  final bool obdOnline;

  @override
  Widget build(BuildContext context) {
    final obdColor = obdOnline ? AppColors.success : AppColors.danger;
    final items = <(IconData, String, String, Color)>[
      (Icons.location_on_outlined, 'LOCATION', '--', AppColors.secondaryText),
      (Icons.terrain_outlined, 'ALT', '--', AppColors.secondaryText),
      (
        Icons.device_thermostat_rounded,
        'COOLANT',
        '--',
        AppColors.secondaryText,
      ),
      (
        Icons.battery_4_bar_rounded,
        'VOLTAGE',
        '--',
        AppColors.secondaryText,
      ),
      (Icons.speed_rounded, 'THROTTLE', '--', AppColors.secondaryText),
      (Icons.cloud_outlined, 'WEATHER', '--', AppColors.secondaryText),
      (
        Icons.power_settings_new_rounded,
        'ACC',
        '--',
        AppColors.secondaryText,
      ),
      (Icons.satellite_alt_rounded, 'GPS', 'SEARCHING', AppColors.warning),
      (
        Icons.usb_rounded,
        'OBD-II',
        obdOnline ? 'ONLINE' : 'OFFLINE',
        obdColor,
      ),
    ];

    return GlassPanel(
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 900;
          return Row(
            children: [
              for (var index = 0; index < items.length; index++) ...[
                Expanded(
                  child: _TelemetryItem(
                    icon: items[index].$1,
                    label: items[index].$2,
                    value: items[index].$3,
                    valueColor: items[index].$4,
                    compact: compact,
                  ),
                ),
                if (index != items.length - 1)
                  Container(
                    width: 1,
                    height: compact ? 42 : 52,
                    color: AppColors.glassBorder.withValues(alpha: 0.42),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _TelemetryItem extends StatelessWidget {
  const _TelemetryItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
    required this.compact,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color valueColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: compact ? 17 : 20, color: AppColors.accentCyan),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.fade,
          style: TextStyle(
            color: AppColors.secondaryText,
            fontSize: compact ? 8 : 9,
            fontWeight: FontWeight.w800,
            letterSpacing: compact ? 0.4 : 0.8,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: valueColor,
            fontSize: compact ? 10 : 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
