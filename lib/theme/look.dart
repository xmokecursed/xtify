import 'dart:math' as math;

import 'package:flutter/material.dart';

enum AppLook {
  classic('classic', 'Classic'),
  rack('rack', 'Rack (experimental)');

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

  double rounded(double classic) =>
      rack ? math.min(classic, RackColors.radius) : classic;
}
