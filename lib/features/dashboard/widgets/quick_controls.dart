import 'package:flutter/material.dart';

import '../../../core/widgets/glass_panel.dart';
import '../../../theme/app_colors.dart';

class QuickControls extends StatelessWidget {
  const QuickControls({super.key, required this.onBluetoothTap});

  final VoidCallback onBluetoothTap;

  @override
  Widget build(BuildContext context) {
    return _ControlButton(
      icon: Icons.bluetooth_rounded,
      label: 'Bluetooth',
      tooltip: 'Bluetooth connection',
      onTap: onBluetoothTap,
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GlassPanel(
        borderRadius: 12,
        padding: EdgeInsets.zero,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 56,
              height: 50,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 17, color: AppColors.primaryText),
                  const SizedBox(height: 3),
                  Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
