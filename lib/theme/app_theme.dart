import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import '../desktop/desktop_scope.dart' show isDesktopPlatform;
import 'accent.dart';
import 'look.dart';

export 'accent.dart';
export 'look.dart';

class AppFont {
  static const String family = 'InstrumentSans';
}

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
  static const Duration slow = Duration(milliseconds: 520);
  static const Curve curve = Curves.easeOutCubic;
  static const Curve spring = Cubic(0.34, 1.56, 0.64, 1);

  static Duration scaled(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

class AppSpacing {
  static const double screen = 20;

  static const double section = 28;

  static const double gap = 14;

  static const double gutter = 14;

  static const double floating = 204;
}

class DesktopFadeTransitionsBuilder extends PageTransitionsBuilder {
  final bool lift;

  const DesktopFadeTransitionsBuilder({this.lift = false});

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: eased,
      child: lift
          ? SlideTransition(
              position: eased.drive(
                Tween<Offset>(begin: const Offset(0, 0.018), end: Offset.zero),
              ),
              child: child,
            )
          : child,
    );
  }
}

ThemeData buildAppTheme({
  AppAccent accent = AppAccent.standard,
  AppLook look = AppLook.classic,
}) {
  final rack = look == AppLook.rack;
  final studio = look == AppLook.studio;
  final glass = look == AppLook.glass;
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(rack ? 4 : (studio ? 10 : 24)),
  );
  final buttonText = rack
      ? const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.6)
      : (studio
          ? const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            )
          : null);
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
    fontFamily: glass ? AppFont.family : null,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.black,
    canvasColor: studio ? StudioColors.card : AppColors.surface,
    splashFactory: NoSplash.splashFactory,
    splashColor: Colors.transparent,
    highlightColor: AppColors.highlight,
    pageTransitionsTheme: PageTransitionsTheme(builders: {
      TargetPlatform.android: const CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: DesktopFadeTransitionsBuilder(lift: glass),
      TargetPlatform.linux: DesktopFadeTransitionsBuilder(lift: glass),
      TargetPlatform.macOS: DesktopFadeTransitionsBuilder(lift: glass),
    }),
    iconTheme: const IconThemeData(color: Colors.white),
    dividerColor: rack
        ? RackColors.line
        : (studio ? StudioColors.separator : AppColors.border),
    actionIconTheme: studio
        ? ActionIconThemeData(
            backButtonIconBuilder: (_) =>
                const Icon(Icons.chevron_left_rounded, size: 32),
          )
        : (glass
            ? ActionIconThemeData(
                backButtonIconBuilder: (_) => const _BackBubble(),
              )
            : null),
    extensions: <ThemeExtension<dynamic>>[
      XtifyAccentTheme(accent),
      XtifyLookTheme(look),
    ],
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.black,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: studio,
      foregroundColor: Colors.white,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: studio ? 16 : (rack ? 18 : 20),
        fontWeight: studio ? FontWeight.w600 : FontWeight.w700,
        letterSpacing: studio ? -0.2 : (rack ? 0.8 : -0.3),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: rack ? RackColors.panel : AppColors.black,
      surfaceTintColor: Colors.transparent,
      indicatorColor:
          rack ? RackColors.bg : (studio ? Colors.transparent : accent.soft),
      indicatorShape: rack
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RackColors.radius),
              side: const BorderSide(color: RackColors.edge),
            )
          : const StadiumBorder(),
      elevation: 0,
      height: studio ? 62 : 68,
      labelTextStyle: WidgetStateProperty.resolveWith((states) => TextStyle(
            fontSize: rack ? 10.5 : (studio ? 10 : 11),
            letterSpacing: rack ? 1.0 : (studio ? 0.1 : 0.2),
            fontWeight: states.contains(WidgetState.selected)
                ? (studio ? FontWeight.w600 : FontWeight.w700)
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? accent.text
                : (studio ? StudioColors.secondary : AppColors.textTertiary),
          )),
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? accent.text
                : (studio ? StudioColors.secondary : AppColors.textTertiary),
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
    textTheme: TextTheme(
      bodyLarge: const TextStyle(color: Colors.white),
      bodyMedium: const TextStyle(color: AppColors.textSecondary),
      titleLarge: glass
          ? const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            )
          : const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
      titleMedium: TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: glass ? -0.2 : null,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent.fill,
        foregroundColor: accent.onFill,
        minimumSize: Size(64, studio ? 44 : 48),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: BorderSide(color: rack ? RackColors.edge : AppColors.border),
        minimumSize: Size(64, studio ? 44 : 48),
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
      backgroundColor: rack
          ? RackColors.panel
          : (studio ? StudioColors.card : AppColors.surface),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(rack ? 8 : (studio ? 14 : AppRadius.sheet)),
        ),
        side: rack ? const BorderSide(color: RackColors.line) : BorderSide.none,
      ),
      showDragHandle: true,
      dragHandleColor: Color(studio ? 0x4DFFFFFF : 0x33FFFFFF),
      dragHandleSize: studio ? const Size(36, 5) : const Size(40, 4),
    ),
    sliderTheme: glass
        ? const SliderThemeData(
            trackHeight: 4,
            activeTrackColor: Colors.white,
            inactiveTrackColor: Color(0x33FFFFFF),
            thumbColor: Colors.white,
            overlayColor: Color(0x1FFFFFFF),
            thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: RoundSliderOverlayShape(overlayRadius: 16),
          )
        : const SliderThemeData(
            trackHeight: 3,
            activeTrackColor: Colors.white,
            inactiveTrackColor: Color(0x33FFFFFF),
            thumbColor: Colors.white,
            overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
          ),
    inputDecorationTheme: glass
        ? InputDecorationThemeData(
            filled: false,
            hintStyle: const TextStyle(color: AppColors.textSecondary),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(color: AppColors.hairline),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(color: AppColors.hairline),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(22),
              borderSide: const BorderSide(color: Color(0x99FFFFFF), width: 1.4),
            ),
          )
        : null,
    snackBarTheme: SnackBarThemeData(
      backgroundColor: rack
          ? RackColors.panel
          : (studio
              ? StudioColors.raised
              : (glass ? const Color(0xF2202022) : AppColors.card)),
      contentTextStyle:
          TextStyle(color: Colors.white, fontSize: studio ? 13.5 : 14),
      actionTextColor: accent.text,
      behavior: SnackBarBehavior.floating,
      elevation: glass ? 0 : null,
      width: isDesktopPlatform ? 480 : null,
      insetPadding: glass && !isDesktopPlatform
          ? const EdgeInsets.fromLTRB(16, 0, 16, AppSpacing.floating)
          : null,
      shape: RoundedRectangleBorder(
        borderRadius:
            BorderRadius.circular(rack ? 4 : (studio ? 12 : (glass ? 22 : 14))),
        side: studio
            ? BorderSide.none
            : BorderSide(color: rack ? RackColors.edge : AppColors.hairline),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: rack
          ? RackColors.panel
          : (studio
              ? StudioColors.raised
              : (glass ? const Color(0xF21C1C1E) : AppColors.card)),
      surfaceTintColor: Colors.transparent,
      elevation: glass ? 0 : null,
      shape: rack
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(RackColors.radius),
              side: const BorderSide(color: RackColors.line),
            )
          : (studio
              ? RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(StudioColors.radius),
                )
              : (glass
                  ? RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                      side: const BorderSide(color: AppColors.hairline),
                    )
                  : null)),
      textStyle: studio ? StudioText.body : null,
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
        : (studio
            ? DialogThemeData(
                backgroundColor: StudioColors.card,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                titleTextStyle: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                  color: Colors.white,
                ),
              )
            : (glass
                ? DialogThemeData(
                    backgroundColor: const Color(0xF2151516),
                    surfaceTintColor: Colors.transparent,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(32),
                      side: const BorderSide(color: AppColors.hairline),
                    ),
                  )
                : null)),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: accent.text,
      linearTrackColor: const Color(0x33FFFFFF),
    ),
    listTileTheme: studio
        ? const ListTileThemeData(
            iconColor: Colors.white,
            textColor: Colors.white,
            titleTextStyle: StudioText.body,
            subtitleTextStyle: StudioText.sub,
            minTileHeight: 48,
          )
        : const ListTileThemeData(
            iconColor: Colors.white,
            textColor: Colors.white,
          ),
    switchTheme: studio
        ? SwitchThemeData(
            thumbColor: const WidgetStatePropertyAll<Color>(Colors.white),
            trackColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return accent.id == AppAccent.standard.id
                    ? StudioColors.green
                    : accent.fill;
              }
              return const Color(0xFF48484A);
            }),
            trackOutlineColor:
                const WidgetStatePropertyAll<Color>(Colors.transparent),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          )
        : null,
  );
}

class _BackBubble extends StatelessWidget {
  const _BackBubble();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0x1FFFFFFF),
        border: Border.all(color: const Color(0x33FFFFFF)),
      ),
      child: const Icon(Icons.chevron_left_rounded, size: 26, color: Colors.white),
    );
  }
}
