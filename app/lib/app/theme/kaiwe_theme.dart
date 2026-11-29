import 'package:flutter/material.dart';

import 'kaiwe_colors.dart';

ThemeData buildKaiweTheme() {
  final textTheme = _kaiweTextTheme();
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'DM Sans',
    scaffoldBackgroundColor: KaiweColors.paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: KaiweColors.yellow,
      surface: KaiweColors.paper,
    ),
  );

  return base.copyWith(
    textTheme: textTheme,
    primaryTextTheme: textTheme,
    iconTheme: const IconThemeData(color: KaiweColors.ink),
    inputDecorationTheme: const InputDecorationTheme(border: InputBorder.none),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.fixed,
      backgroundColor: KaiweColors.mutedError,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: Colors.white),
      elevation: 0,
    ),
  );
}

TextTheme _kaiweTextTheme() {
  return TextTheme(
    displayLarge: _kaiweTextStyle(57, height: 1.08),
    displayMedium: _kaiweTextStyle(45, height: 1.1),
    displaySmall: _kaiweTextStyle(36, height: 1.12),
    headlineLarge: _kaiweTextStyle(32, height: 1.18),
    headlineMedium: _kaiweTextStyle(28, height: 1.2),
    headlineSmall: _kaiweTextStyle(24, height: 1.22),
    titleLarge: _kaiweTextStyle(22, height: 1.25),
    titleMedium: _kaiweTextStyle(16, height: 1.35, weight: FontWeight.w500),
    titleSmall: _kaiweTextStyle(14, height: 1.4, weight: FontWeight.w500),
    bodyLarge: _kaiweTextStyle(16, height: 1.5),
    bodyMedium: _kaiweTextStyle(14, height: 1.45),
    bodySmall: _kaiweTextStyle(12, height: 1.4),
    labelLarge: _kaiweTextStyle(14, height: 1.25, weight: FontWeight.w500),
    labelMedium: _kaiweTextStyle(12, height: 1.25, weight: FontWeight.w500),
    labelSmall: _kaiweTextStyle(11, height: 1.2, weight: FontWeight.w500),
  );
}

TextStyle _kaiweTextStyle(
  double size, {
  double height = 1.4,
  FontWeight weight = FontWeight.w400,
}) {
  return TextStyle(
    inherit: false,
    color: KaiweColors.ink,
    fontFamily: 'DM Sans',
    fontSize: size,
    fontWeight: weight,
    height: height,
    letterSpacing: size * -0.02,
    textBaseline: TextBaseline.alphabetic,
  );
}
