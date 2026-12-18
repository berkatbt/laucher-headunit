import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract final class AppTypography {
  static const display = TextStyle(
    color: AppColors.primaryText,
    fontSize: 64,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: -2,
  );

  static const title = TextStyle(
    color: AppColors.primaryText,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  static const body = TextStyle(
    color: AppColors.secondaryText,
    fontSize: 13,
    fontWeight: FontWeight.w500,
  );

  static const label = TextStyle(
    color: AppColors.secondaryText,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
  );
}
