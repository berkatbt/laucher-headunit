import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';

class SpeedometerGauge extends StatelessWidget {
  const SpeedometerGauge({super.key, this.valueKmh});

  final double? valueKmh;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final gaugeSize = math.min(constraints.maxWidth, constraints.maxHeight);

        return SizedBox(
          width: constraints.maxWidth,
          height: constraints.maxHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    begin: 0,
                    end: (valueKmh ?? 0).clamp(0, 240).toDouble(),
                  ),
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  builder: (context, animatedValue, child) => CustomPaint(
                    painter: _SpeedometerPainter(
                      valueKmh: valueKmh == null ? null : animatedValue,
                    ),
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(height: gaugeSize * 0.16),
                  Text(
                    valueKmh == null ? '--' : valueKmh!.round().toString(),
                    style: TextStyle(
                      color: AppColors.primaryText,
                      height: 1,
                      fontSize: gaugeSize.clamp(74, 150) * 0.38,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -2,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'KM/H',
                    style: TextStyle(
                      color: AppColors.accentCyan,
                      fontSize: gaugeSize.clamp(74, 150) * 0.09,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                    ),
                  ),
                ],
              ),
              Positioned(
                bottom: 8,
                child: Text(
                  'GPS SPEED',
                  style: TextStyle(
                    color: AppColors.secondaryText,
                    fontSize: gaugeSize.clamp(74, 150) * 0.065,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SpeedometerPainter extends CustomPainter {
  const _SpeedometerPainter({required this.valueKmh});

  final double? valueKmh;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.53);
    final radius = math.min(size.width * 0.43, size.height * 0.42);
    const startAngle = math.pi * 0.82;
    const sweepAngle = math.pi * 1.36;
    const segmentCount = 34;

    final segmentPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(4, size.width * 0.012)
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < segmentCount; i++) {
      final progress = i / (segmentCount - 1);
      final angle = startAngle + sweepAngle * progress;
      final innerRadius = radius - size.width * 0.055;
      final outerRadius = radius;
      final start = Offset(
        center.dx + math.cos(angle) * innerRadius,
        center.dy + math.sin(angle) * innerRadius,
      );
      final end = Offset(
        center.dx + math.cos(angle) * outerRadius,
        center.dy + math.sin(angle) * outerRadius,
      );

      segmentPaint.color = valueKmh == null
          ? AppColors.secondaryText.withValues(alpha: 0.14)
          : progress <= (valueKmh!.clamp(0, 240) / 240)
          ? Color.lerp(AppColors.accentCyan, AppColors.warning, progress)!
          : AppColors.secondaryText.withValues(alpha: 0.14);
      canvas.drawLine(start, end, segmentPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SpeedometerPainter oldDelegate) {
    return oldDelegate.valueKmh != valueKmh;
  }
}
