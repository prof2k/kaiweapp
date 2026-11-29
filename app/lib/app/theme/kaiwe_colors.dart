import 'package:flutter/material.dart';

class KaiweColors {
  const KaiweColors._();

  static const paper = Color(0xFFE0E2DB);
  static const paperLight = Color(0xFFF7F7F4);
  static const cream = Color(0xFFF0F0EE);
  static const white = Color(0xFFFFFFFF);
  static const ink = Color(0xFF191716);
  static const mutedInk = Color(0xFF504A47);
  static const projectOchre = Color(0xFFDDA010);
  static const projectPurple = Color(0xFF3D348B);
  static const projectStone = Color(0xFFBEB7A4);
  static const warmBrown = Color(0xFF5E503A);
  static const deepGreen = Color(0xFF06572F);
  static const green = Color(0xFF0B8047);
  static const greenSoft = Color(0xFFE5F5EA);
  static const yellow = Color(0xFFF0BA3B);
  static const yellowBright = Color(0xFFF5BD2F);
  static const red = Color(0xFFD63B4A);
  static const mutedError = Color(0xFFE63946);
  static const blue = Color(0xFF1F5AA6);
  static const blueDark = Color(0xFF0E2547);
  static const blueSoft = Color(0xFFEAF4FF);
  static const line = Color(0xFFD8D9D3);
  static const field = Color(0xFFE8E8E6);

  static Color lighter(
    Color color,
    double amount, {
    double maxLightness = .92,
  }) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness + amount).clamp(0.0, maxLightness))
        .toColor();
  }

  static Color darker(Color color, double amount, {double minLightness = .12}) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(minLightness, 1.0))
        .toColor();
  }

  static Color mutedHero(Color color) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withSaturation(hsl.saturation.clamp(0.0, .75))
        .withLightness(hsl.lightness.clamp(0.0, .17))
        .toColor();
  }
}
