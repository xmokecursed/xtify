import 'dart:math' as math;

import 'package:flutter/material.dart';

enum AppLook {
  classic('classic', 'Classic'),
  rack('rack', 'Rack (experimental)'),
  studio('studio', 'Studio (experimental)'),
  glass('glass', 'Glass (experimental)');

  final String id;
  final String name;

  const AppLook(this.id, this.name);

  static AppLook byId(String? id) {
    for (final look in values) {
      if (look.id == id) return look;
    }
    return AppLook.classic;
  }
}

class RackColors {
  static const Color bg = Color(0xFF000000);
  static const Color panel = Color(0xFF17181B);
  static const Color line = Color(0xFF2B2D32);
  static const Color edge = Color(0xFF6E7075);
  static const Color off = Color(0xFF363739);
  static const Color ink = Color(0xFFF2F2F3);
  static const Color mute = Color(0xFFA4A7AD);
  static const Color ok = Color(0xFF35E08A);

  static const double radius = 6;
}

class StudioColors {
  static const Color card = Color(0xFF1C1C1E);
  static const Color raised = Color(0xFF2C2C2E);
  static const Color separator = Color(0xFF38383A);
  static const Color secondary = Color(0xFF98989D);
  static const Color tertiary = Color(0xFF636366);
  static const Color green = Color(0xFF30D158);

  static const double radius = 12;
}

class StudioText {
  static const TextStyle largeTitle = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.35,
    height: 1.2,
    color: Colors.white,
  );

  static const TextStyle title = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    height: 1.2,
    color: Colors.white,
  );

  static const TextStyle body = TextStyle(
    fontSize: 15,
    letterSpacing: -0.24,
    height: 1.3,
    color: Colors.white,
  );

  static const TextStyle row = TextStyle(
    fontSize: 14.5,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.2,
    height: 1.25,
    color: Colors.white,
  );

  static const TextStyle tile = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.1,
    height: 1.25,
    color: Colors.white,
  );

  static const TextStyle sub = TextStyle(
    fontSize: 12.5,
    letterSpacing: -0.08,
    height: 1.25,
    color: StudioColors.secondary,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 11.5,
    height: 1.25,
    color: StudioColors.secondary,
  );
}

double studioArtRadius(double size) => size <= 64 ? 3 : (size <= 160 ? 5 : 8);

class XtifyLookTheme extends ThemeExtension<XtifyLookTheme> {
  final AppLook look;

  const XtifyLookTheme(this.look);

  @override
  XtifyLookTheme copyWith({AppLook? look}) => XtifyLookTheme(look ?? this.look);

  @override
  XtifyLookTheme lerp(ThemeExtension<XtifyLookTheme>? other, double t) {
    if (other is! XtifyLookTheme) return this;
    return t < 0.5 ? this : other;
  }
}

extension LookOfContext on BuildContext {
  AppLook get look =>
      Theme.of(this).extension<XtifyLookTheme>()?.look ?? AppLook.classic;

  bool get rack => look == AppLook.rack;

  bool get studio => look == AppLook.studio;

  bool get glass => look == AppLook.glass;

  double rounded(double classic) {
    if (rack) return math.min(classic, RackColors.radius);
    if (studio) return math.min(classic, StudioColors.radius);
    return classic;
  }
}
