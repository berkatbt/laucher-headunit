import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 22,
    this.backgroundColor = AppColors.panelSurface,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    final cutSize = (borderRadius * 0.72).clamp(12.0, 24.0).toDouble();

    return CustomPaint(
      foregroundPainter: _SketchBorderPainter(cutSize: cutSize),
      child: ClipPath(
        clipper: _FuturisticPanelClipper(cutSize: cutSize),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: backgroundColor,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(backgroundColor, AppColors.panelHighlight, 0.42)!,
                backgroundColor,
                Color.lerp(backgroundColor, AppColors.panelShadow, 0.45)!,
              ],
              stops: const [0, 0.48, 1],
            ),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _FuturisticPanelClipper extends CustomClipper<Path> {
  const _FuturisticPanelClipper({required this.cutSize});

  final double cutSize;

  @override
  Path getClip(Size size) => _panelPath(size, cutSize);

  @override
  bool shouldReclip(covariant _FuturisticPanelClipper oldClipper) =>
      oldClipper.cutSize != cutSize;
}

class _SketchBorderPainter extends CustomPainter {
  const _SketchBorderPainter({required this.cutSize});

  final double cutSize;

  @override
  void paint(Canvas canvas, Size size) {
    final corner = math.min(cutSize, math.min(size.width, size.height) / 2);
    _drawCurvedStroke(
      canvas,
      Path()
        ..moveTo(2, corner + 12)
        ..cubicTo(3, corner * 0.35, corner * 0.36, 3, corner + 12, 2),
      color: AppColors.accentLightBlue.withValues(alpha: 0.88),
      width: 1.7,
    );
    _drawCurvedStroke(
      canvas,
      Path()
        ..moveTo(5, corner + 16)
        ..cubicTo(
          corner * 0.3,
          corner * 0.52,
          corner * 0.52,
          corner * 0.3,
          corner + 16,
          5,
        ),
      color: AppColors.accentCyan.withValues(alpha: 0.4),
      width: 0.9,
    );
    _drawCurvedStroke(
      canvas,
      Path()
        ..moveTo(size.width - corner - 12, 2)
        ..cubicTo(
          size.width - corner * 0.25,
          4,
          size.width - 3,
          corner * 0.28,
          size.width - 2,
          corner + 10,
        ),
      color: AppColors.accentCyan.withValues(alpha: 0.72),
      width: 1.4,
    );
    _drawCurvedStroke(
      canvas,
      Path()
        ..moveTo(size.width - corner - 17, 5)
        ..cubicTo(
          size.width - corner * 0.36,
          corner * 0.45,
          size.width - 5,
          corner * 0.4,
          size.width - 5,
          corner + 16,
        ),
      color: AppColors.accentLightBlue.withValues(alpha: 0.38),
      width: 0.9,
    );
    _drawCurvedStroke(
      canvas,
      Path()
        ..moveTo(size.width - 2, size.height - corner - 13)
        ..cubicTo(
          size.width - 4,
          size.height - corner * 0.28,
          size.width - corner * 0.28,
          size.height - 3,
          size.width - corner - 12,
          size.height - 2,
        ),
      color: AppColors.accentLightBlue.withValues(alpha: 0.84),
      width: 1.6,
    );
    _drawCurvedStroke(
      canvas,
      Path()
        ..moveTo(size.width - 5, size.height - corner - 18)
        ..cubicTo(
          size.width - corner * 0.4,
          size.height - corner * 0.4,
          size.width - corner * 0.4,
          size.height - 5,
          size.width - corner - 17,
          size.height - 5,
        ),
      color: AppColors.accentCyan.withValues(alpha: 0.4),
      width: 0.9,
    );
    _drawCurvedStroke(
      canvas,
      Path()
        ..moveTo(corner + 12, size.height - 2)
        ..cubicTo(
          corner * 0.34,
          size.height - 4,
          3,
          size.height - corner * 0.3,
          2,
          size.height - corner - 10,
        ),
      color: AppColors.accentCyan.withValues(alpha: 0.66),
      width: 1.3,
    );
    _drawCurvedStroke(
      canvas,
      Path()
        ..moveTo(corner + 18, size.height - 5)
        ..cubicTo(
          corner * 0.42,
          size.height - corner * 0.4,
          5,
          size.height - corner * 0.4,
          5,
          size.height - corner - 17,
        ),
      color: AppColors.accentLightBlue.withValues(alpha: 0.36),
      width: 0.9,
    );
  }

  @override
  bool shouldRepaint(covariant _SketchBorderPainter oldDelegate) =>
      oldDelegate.cutSize != cutSize;
}

void _drawCurvedStroke(
  Canvas canvas,
  Path path, {
  required Color color,
  required double width,
}) {
  canvas.drawPath(
    path,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

Path _panelPath(Size size, double cornerSize, {double inset = 0}) {
  final corner = math.min(cornerSize, math.min(size.width, size.height) / 2);
  final topLeft = corner;
  final topRight = corner * 0.78;
  final bottomRight = corner * 1.08;
  final bottomLeft = corner * 0.9;
  final left = inset;
  final top = inset;
  final right = size.width - inset;
  final bottom = size.height - inset;
  return Path()
    ..moveTo(left + topLeft, top)
    ..lineTo(right - topRight, top)
    ..cubicTo(
      right - topRight * 0.28,
      top,
      right,
      top + topRight * 0.24,
      right,
      top + topRight,
    )
    ..lineTo(right, bottom - bottomRight)
    ..cubicTo(
      right,
      bottom - bottomRight * 0.24,
      right - bottomRight * 0.18,
      bottom,
      right - bottomRight,
      bottom,
    )
    ..lineTo(left + bottomLeft, bottom)
    ..cubicTo(
      left + bottomLeft * 0.22,
      bottom,
      left,
      bottom - bottomLeft * 0.28,
      left,
      bottom - bottomLeft,
    )
    ..lineTo(left, top + topLeft)
    ..cubicTo(
      left,
      top + topLeft * 0.25,
      left + topLeft * 0.2,
      top,
      left + topLeft,
      top,
    )
    ..close();
}
