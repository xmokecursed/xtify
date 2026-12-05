import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import '../desktop/desktop_scope.dart' show isDesktopPlatform;
import 'accent.dart';
import 'look.dart';

export 'accent.dart';
export 'look.dart';

class AppColors {
  static const Color black = Color(0xFF000000);
  static const Color surface = Color(0xFF121212);
  static const Color card = Color(0xFF1C1C1E);
  static const Color border = Color(0xFF2C2C2E);
  static const Color textSecondary = Color(0xFF9A9AA0);
  static const Color textTertiary = Color(0xFF86868C);

  static const Color hairline = Color(0x1FFFFFFF);
  static const Color highlight = Color(0x14FFFFFF);
}

const VisualDensity kSongButtonDensity = VisualDensity(horizontal: -1.0, vertical: 0.0);

class AppRadius {
  static const double art = 14;
  static const double card = 18;
  static const double sheet = 28;
}

class AppMotion {
  static const Duration fast = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 320);
  static const Curve curve = Curves.easeOutCubic;

  static Duration scaled(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

class AppSpacing {
  static const double screen = 20;

  static const double section = 28;

  static const double gap = 14;
}

class DesktopFadeTransitionsBuilder extends PageTransitionsBuilder {
  const DesktopFadeTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOutCubic)),
      child: child,
    );
  }
}

ThemeData buildAppTheme({
  AppAccent accent = AppAccent.standard,
  AppLook look = AppLook.classic,
}) {
  final rack = look == AppLook.rack;
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(rack ? 4 : 24),
  );
  final buttonText = rack
      ? const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.6)
      : null;
  final scheme = ColorScheme.dark(
    primary: accent.fill,
    onPrimary: accent.onFill,
    secondary: AppColors.textSecondary,
    onSecondary: Colors.black,
    surface: AppColors.surface,
    onSurface: Colors.white,
    error: const Color(0xFFD0D0D6),
    onError: Colors.black,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.black,
    canvasColor: AppColors.surface,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: AppColors.highlight,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: DesktopFadeTransitionsBuilder(),
      TargetPlatform.linux: DesktopFadeTransitionsBuilder(),
      TargetPlatform.macOS: DesktopFadeTransitionsBuilder(),
    }),
    iconTheme: const IconThemeData(color: Colors.white),
    dividerColor: rack ? RackColors.line : AppColors.border,
    extensions: <ThemeExtension<dynamic>>[
      XtifyAccentTheme(accent),
      XtifyLookTheme(look),
    ],
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.black,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      foregroundColor: Colors.white,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: rack ? 18 : 20,
        fontWeight: FontWeight.w700,
        letterSpacing: rack ? 0.8 : -0.3,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: rack ? RackColors.panel : AppColors.black,
      surfaceTintColor: Colors.transparent,
      indicatorColor: rack ? RackColors.bg : accent.soft,
      indicatorShape: rack
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RackColors.radius),
              side: const BorderSide(color: RackColors.edge),
            )
          : const StadiumBorder(),
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontSize: rack ? 10.5 : 11,
            letterSpacing: rack ? 1.0 : 0.2,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? accent.text
                : AppColors.textTertiary,
          )),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? accent.text
                : AppColors.textTertiary,
          )),
    ),
    bottomNavigationBarTheme: BottomNavigationBarThemeData(
      backgroundColor: AppColors.black,
      selectedItemColor: accent.text,
      unselectedItemColor: AppColors.textSecondary,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
      selectedLabelStyle: const TextStyle(fontSize: 12),
      unselectedLabelStyle: const TextStyle(fontSize: 12),
    ),
    textTheme: const TextTheme(
      bodyLarge: TextStyle(color: Colors.white),
      bodyMedium: TextStyle(color: AppColors.textSecondary),
      titleLarge: TextStyle(
        color: Colors.white,
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
      titleMedium: TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent.fill,
        foregroundColor: accent.onFill,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: BorderSide(color: rack ? RackColors.edge : AppColors.border),
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: accent.text),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent.text,
      selectionColor: accent.fill.withValues(alpha: 0.4),
      selectionHandleColor: accent.text,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: rack ? RackColors.panel : AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(rack ? 8 : AppRadius.sheet),
        ),
        side: rack ? const BorderSide(color: RackColors.line) : BorderSide.none,
      ),
      showDragHandle: true,
      dragHandleColor: const Color(0x33FFFFFF),
      dragHandleSize: const Size(40, 4),
    ),
    sliderTheme: const SliderThemeData(
      trackHeight: 3,
      activeTrackColor: Colors.white,
      inactiveTrackColor: Color(0x33FFFFFF),
      thumbColor: Colors.white,
      overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: rack ? RackColors.panel : AppColors.card,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      actionTextColor: accent.text,
      behavior: SnackBarBehavior.floating,
      width: isDesktopPlatform ? 480 : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(rack ? 4 : 14),
        side: BorderSide(color: rack ? RackColors.edge : AppColors.hairline),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: rack ? RackColors.panel : AppColors.card,
      surfaceTintColor: Colors.transparent,
      shape: rack
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RackColors.radius),
              side: const BorderSide(color: RackColors.line),
            )
          : null,
    ),
    dialogTheme: rack
        ? DialogThemeData(
            backgroundColor: RackColors.panel,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RackColors.radius),
              side: const BorderSide(color: RackColors.line),
            ),
          )
        : null,
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent.text,
      linearTrackColor: const Color(0x33FFFFFF),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: Colors.white,
      textColor: Colors.white,
    ),
  );
}
