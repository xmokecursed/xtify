import 'package:flutter/material.dart';

class AppAccent {
  final String id;
  final String name;
  final Color fill;
  final Color onFill;
  final Color text;

  final double softAlpha;

  const AppAccent(
    this.id,
    this.name,
    this.fill,
    this.onFill,
    this.text, {
    this.softAlpha = 0.22,
  });

  static const AppAccent white = AppAccent(
    'white',
    'White',
    Colors.white,
    Colors.black,
    Colors.white,
    softAlpha: 0.14,
  );

  static const AppAccent red = AppAccent(
    'red',
    'Red',
    Color(0xFFE7132F),
    Colors.white,
    Color(0xFFF15368),
  );
  static const AppAccent orange = AppAccent(
    'orange',
    'Orange',
    Color(0xFFC94D05),
    Colors.white,
    Color(0xFFEF5C06),
  );
  static const AppAccent green = AppAccent(
    'green',
    'Green',
    Color(0xFF078658),
    Colors.white,
    Color(0xFF08A068),
  );
  static const AppAccent blue = AppAccent(
    'blue',
    'Blue',
    Color(0xFF0C72E6),
    Colors.white,
    Color(0xFF308CF4),
  );
  static const AppAccent purple = AppAccent(
    'purple',
    'Purple',
    Color(0xFF934CF1),
    Colors.white,
    Color(0xFFA86EF3),
  );

  static const AppAccent standard = white;

  static const List<AppAccent> all = [white, red, orange, green, blue, purple];

  static AppAccent byId(String? id) {
    for (final accent in all) {
      if (accent.id == id) return accent;
    }
    return standard;
  }

  Color get soft => fill.withValues(alpha: softAlpha);

  static AppAccent blend(AppAccent a, AppAccent b, double t) {
    final near = t < 0.5 ? a : b;
    return AppAccent(
      near.id,
      near.name,
      Color.lerp(a.fill, b.fill, t) ?? near.fill,
      Color.lerp(a.onFill, b.onFill, t) ?? near.onFill,
      Color.lerp(a.text, b.text, t) ?? near.text,
      softAlpha: a.softAlpha + (b.softAlpha - a.softAlpha) * t,
    );
  }
}

class XtifyAccentTheme extends ThemeExtension<XtifyAccentTheme> {
  final AppAccent accent;

  const XtifyAccentTheme(this.accent);

  @override
  XtifyAccentTheme copyWith({AppAccent? accent}) =>
      XtifyAccentTheme(accent ?? this.accent);

  @override
  XtifyAccentTheme lerp(ThemeExtension<XtifyAccentTheme>? other, double t) {
    if (other is! XtifyAccentTheme) return this;
    return XtifyAccentTheme(AppAccent.blend(accent, other.accent, t));
  }
}

extension AccentOfContext on BuildContext {
  AppAccent get accent =>
      Theme.of(this).extension<XtifyAccentTheme>()?.accent ?? AppAccent.standard;
}
