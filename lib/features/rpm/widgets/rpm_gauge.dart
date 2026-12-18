import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';

class RpmGauge extends StatelessWidget {
  const RpmGauge({super.key, this.valueRpm});

  final double? valueRpm;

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
                    end: (valueRpm ?? 0).clamp(0, 8000).toDouble(),
                  ),
                  duration: const Duration(milliseconds: 450),
                  curve: Curves.easeOutCubic,
                  builder: (context, animatedValue, child) => CustomPaint(
                    painter: _RpmPainter(
                      valueRpm: valueRpm == null ? null : animatedValue,
                    ),
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    valueRpm == null
                        ? '--'
                        : (valueRpm! / 1000).toStringAsFixed(1),
                    style: TextStyle(
                      color: AppColors.primaryText,
                      height: 1,
                      fontSize: gaugeSize.clamp(74, 150) * 0.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'RPM ×1000',
                    style: TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: gaugeSize.clamp(74, 150) * 0.06,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                  Text(
                    'OBD-II',
                    style: TextStyle(
                      color: AppColors.accentCyan,
                      fontSize: gaugeSize.clamp(74, 150) * 0.055,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.3,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RpmPainter extends CustomPainter {
  const _RpmPainter({required this.valueRpm});

  final double? valueRpm;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.52);
    final radius = math.min(size.width * 0.38, size.height * 0.39);
    const startAngle = math.pi * 0.75;
    const sweepAngle = math.pi * 1.5;

    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(3, size.width * 0.009)
      ..color = AppColors.secondaryText.withValues(alpha: 0.18);
    canvas.drawCircle(center, radius, ringPaint);

    final tickPaint = Paint()
      ..strokeWidth = math.max(1.5, size.width * 0.004)
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i <= 32; i++) {
      final progress = i / 32;
      final angle = startAngle + sweepAngle * progress;
      final major = i % 4 == 0;
      final outer = radius;
      final inner = radius - (major ? size.width * 0.055 : size.width * 0.035);
      tickPaint.color = progress >= 0.75
          ? AppColors.danger.withValues(alpha: 0.95)
          : progress >= 0.58
          ? AppColors.warning.withValues(alpha: 0.9)
          : AppColors.primaryText.withValues(alpha: major ? 0.75 : 0.38);
      final start = Offset(
        center.dx + math.cos(angle) * inner,
        center.dy + math.sin(angle) * inner,
      );
      final end = Offset(
        center.dx + math.cos(angle) * outer,
        center.dy + math.sin(angle) * outer,
      );
      canvas.drawLine(start, end, tickPaint);

      if (major) {
        final labelRadius = radius - size.width * 0.092;
        final label = Offset(
          center.dx + math.cos(angle) * labelRadius,
          center.dy + math.sin(angle) * labelRadius,
        );
        final textPainter = TextPainter(
          text: TextSpan(
            text: '${(i ~/ 4)}',
            style: TextStyle(
              color: AppColors.secondaryText,
              fontSize: math.max(8, size.width * 0.018),
              fontWeight: FontWeight.w700,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        textPainter.paint(
          canvas,
          label - Offset(textPainter.width / 2, textPainter.height / 2),
        );
      }
    }

    if (valueRpm != null) {
      final progress = (valueRpm! / 8000).clamp(0.0, 1.0);
      final angle = startAngle + sweepAngle * progress;
      final needleLength = radius * 0.72;
      final needleEnd = Offset(
        center.dx + math.cos(angle) * needleLength,
        center.dy + math.sin(angle) * needleLength,
      );
      final needlePaint = Paint()
        ..color = AppColors.accentCyan
        ..strokeWidth = math.max(2, size.width * 0.008)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(center, needleEnd, needlePaint);
      canvas.drawCircle(
        center,
        size.width * 0.018,
        Paint()..color = AppColors.primaryText,
      );
      canvas.drawCircle(
        center,
        size.width * 0.008,
        Paint()..color = AppColors.accentCyan,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RpmPainter oldDelegate) {
    return oldDelegate.valueRpm != valueRpm;
  }
}
