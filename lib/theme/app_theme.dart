import 'package:flutter/material.dart';

/// 移动端视觉常量与主题（浅色、高对比、触控友好）
class AppColors {
  static const primary = Color(0xFF4F46E5);
  static const primarySoft = Color(0xFFEEF2FF);
  static const income = Color(0xFF059669);
  static const incomeSoft = Color(0xFFE6F8EE);
  static const expense = Color(0xFFDC2626);
  static const expenseSoft = Color(0xFFFEF2F2);
  static const background = Color(0xFFF4F6FA);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE6EAF1);
  static const text = Color(0xFF1F2937);
  static const muted = Color(0xFF6B7280);
  static const subtle = Color(0xFF9CA3AF);
}

class AppTheme {
  /// 最小触控热区 48dp（高于 Material 默认 44dp），适配手指点击
  static const double minTapTarget = 48.0;

  static ThemeData get light => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          surface: AppColors.surface,
        ),
        scaffoldBackgroundColor: AppColors.background,
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.background,
          foregroundColor: AppColors.text,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: AppColors.text,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        cardTheme: CardTheme(
          color: AppColors.surface,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.border),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.primary, width: 2),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(minTapTarget),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            textStyle: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      );
}

/// 金额格式化为 ¥0.00
String formatMoney(int cents) =>
    '¥${(cents / 100).toStringAsFixed(2)}';

/// 整数分解析：仅接受正实数、最多两位小数；非法返回 null
int? parseAmount(String raw) {
  final s = raw.trim();
  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(s)) {
    return null;
  }
  final parts = s.split('.');
  final cents = int.parse(parts[0]) * 100 +
      (parts.length > 1 ? int.parse(parts[1].padRight(2, '0')) : 0);
  if (cents <= 0 || cents > 999999999) return null;
  return cents;
}
