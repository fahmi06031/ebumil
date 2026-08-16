import 'package:flutter/material.dart';
import 'app_colors.dart';

abstract final class AppTypography {
  static const display = TextStyle(
    fontSize: 36,
    height: 1.08,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );
  static const pageTitle = TextStyle(
    fontSize: 28,
    height: 1.15,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const sectionTitle = TextStyle(
    fontSize: 21,
    height: 1.25,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const cardTitle = TextStyle(
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );
  static const body = TextStyle(
    fontSize: 15,
    height: 1.5,
    color: AppColors.textPrimary,
  );
  static const caption = TextStyle(
    fontSize: 12.5,
    height: 1.4,
    color: AppColors.textSecondary,
  );
  static const button = TextStyle(
    fontSize: 15,
    height: 1.2,
    fontWeight: FontWeight.w700,
  );
}
