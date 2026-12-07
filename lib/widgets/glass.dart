import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../desktop/desktop_scope.dart';
import '../services/app_settings.dart';
import '../theme/app_theme.dart';
import 'pressable.dart';

class Glass {
  Glass._();

  static const double blur = 26;
  static const double blurThick = 34;

  static Color white(double alpha) => Colors.white.withValues(alpha: alpha);
}

class GlassSurface extends StatelessWidget {
  final Widget? child;
  final double radius;
  final double blur;
  final double tint;
  final bool shadow;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;

  const GlassSurface({
    super.key,
    this.child,
    this.radius = 28,
    this.blur = Glass.blur,
    this.tint = 0.07,
    this.shadow = true,
    this.padding,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    final body = Container(
      width: width,
      height: height,
      padding: padding,
      child: child,
    );
    return ValueListenableBuilder<double>(
      valueListenable: AppSettings.instance.glass,
      child: body,
      builder: (context, level, body) {
        final sigma = blur * (0.55 + 0.6 * level);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: corners,
            boxShadow: shadow
                ? const [
                    BoxShadow(
                      color: Color(0x4D000000),
                      blurRadius: 28,
                      spreadRadius: -6,
                      offset: Offset(0, 12),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: corners,
            child: BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: sigma,
                sigmaY: sigma,
                tileMode: TileMode.mirror,
              ),
              child: CustomPaint(
                painter: _GlassPainter(radius: radius, tint: tint, level: level),
                child: body,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GlassPainter extends CustomPainter {
  final double radius;
  final double tint;
  final double level;

  const _GlassPainter({
    required this.radius,
    required this.tint,
    required this.level,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));

    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFF1B1B1E).withValues(alpha: 0.14 + 0.62 * level),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Glass.white(tint + 0.07), Glass.white(tint * 0.35)],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Glass.white(0.1), Glass.white(0)],
          stops: const [0, 0.45],
        ).createShader(rect),
    );
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black.withValues(alpha: 0.35 + 0.3 * level),
    );
    canvas.drawRRect(
      rrect.deflate(1.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Glass.white(0.85),
            Glass.white(0.16),
            Glass.white(0.06),
            Glass.white(0.45),
          ],
          stops: const [0, 0.3, 0.7, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GlassPainter old) =>
      old.radius != radius || old.tint != tint || old.level != level;
}

class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final bool active;

  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 44,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Pressable(
        label: tooltip,
        haptic: true,
        scale: 0.9,
        focusRadius: size / 2,
        debounce: const Duration(milliseconds: 150),
        onTap: onPressed,
        child: GlassSurface(
          width: size,
          height: size,
          radius: size / 2,
          blur: 20,
          shadow: false,
          tint: active ? 0.22 : 0.07,
          child: Center(
            child: Icon(
              icon,
              size: size * 0.48,
              color: enabled ? Colors.white : Glass.white(0.32),
            ),
          ),
        ),
      ),
    );
  }
}

class DockDestination {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const DockDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

class GlassDock extends StatefulWidget {
  final List<DockDestination> destinations;
  final int index;
  final ValueChanged<int> onSelected;

  const GlassDock({
    super.key,
    required this.destinations,
    required this.index,
    required this.onSelected,
  });

  @override
  State<GlassDock> createState() => _GlassDockState();
}

class _GlassDockState extends State<GlassDock>
    with SingleTickerProviderStateMixin {
  static const SpringDescription _spring =
      SpringDescription(mass: 1, stiffness: 420, damping: 27);
  static const double _pad = 8;
  static const double _height = 68;

  late final AnimationController _pos =
      AnimationController.unbounded(vsync: this, value: widget.index.toDouble());
  bool _pressing = false;

  @override
  void didUpdateWidget(GlassDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) _glide();
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  void _glide() {
    final target = widget.index.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pos.value = target;
      return;
    }
    _pos.animateWith(SpringSimulation(_spring, _pos.value, target, _pos.velocity));
  }

  void _setPressing(bool v) {
    if (_pressing != v && mounted) setState(() => _pressing = v);
  }

  void _pick(double dx, double cell) {
    final last = widget.destinations.length - 1;
    final i = ((dx - _pad) / cell).floor().clamp(0, last).toInt();
    if (i == widget.index) return;
    HapticFeedback.selectionClick();
    widget.onSelected(i);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.destinations.length;
    return LayoutBuilder(
      builder: (context, c) {
        final width = math.min(c.maxWidth, 96.0 * n + _pad * 2);
        final cell = (width - _pad * 2) / n;
        return Center(
          child: SizedBox(
            width: width,
            height: _height,
            child: GlassSurface(
              radius: _height / 2,
              blur: Glass.blurThick,
              tint: 0.08,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => _setPressing(true),
                onTapUp: (d) {
                  _setPressing(false);
                  _pick(d.localPosition.dx, cell);
                },
                onTapCancel: () => _setPressing(false),
                onHorizontalDragStart: (_) => _setPressing(true),
                onHorizontalDragUpdate: (d) => _pick(d.localPosition.dx, cell),
                onHorizontalDragEnd: (_) => _setPressing(false),
                onHorizontalDragCancel: () => _setPressing(false),
                child: Stack(
                  children: [
                    AnimatedBuilder(
                      animation: _pos,
                      builder: (context, _) {
                        final stretch =
                            math.min(_pos.velocity.abs() * 0.05, 0.55) * cell;
                        return Positioned(
                          left: _pad + 4 + _pos.value * cell - stretch / 2,
                          top: 7,
                          width: cell - 8 + stretch,
                          height: _height - 14,
                          child: AnimatedScale(
                            scale: _pressing ? 1.08 : 1,
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutBack,
                            child: const GlassLens(),
                          ),
                        );
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: _pad),
                      child: Row(
                        children: [
                          for (var i = 0; i < n; i++)
                            Expanded(
                              child: _DockCell(
                                destination: widget.destinations[i],
                                selected: i == widget.index,
                                onTap: () => widget.onSelected(i),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class GlassLens extends StatelessWidget {
  final double radius;

  const GlassLens({super.key, this.radius = 30});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Glass.white(0.24), Glass.white(0.08)],
        ),
        border: Border.all(color: Glass.white(0.3)),
        boxShadow: [BoxShadow(color: Glass.white(0.07), blurRadius: 18)],
      ),
    );
  }
}

class _DockCell extends StatelessWidget {
  final DockDestination destination;
  final bool selected;
  final VoidCallback onTap;

  const _DockCell({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final calm = MediaQuery.disableAnimationsOf(context);
    final fast = calm ? Duration.zero : const Duration(milliseconds: 240);
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedScale(
            scale: selected ? 1.08 : 1,
            duration: fast,
            curve: Curves.easeOutBack,
            child: Icon(
              selected ? destination.selectedIcon : destination.icon,
              size: 25,
              color: selected ? Colors.white : Glass.white(0.58),
            ),
          ),
          const SizedBox(height: 3),
          AnimatedDefaultTextStyle(
            duration: fast,
            style: TextStyle(
              fontSize: 10.5,
              letterSpacing: 0.1,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? Colors.white : Glass.white(0.58),
            ),
            child: Text(destination.label),
          ),
        ],
      ),
    );
  }
}

Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  if (!context.glass) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      builder: builder,
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: const Color(0x99000000),
    constraints: isDesktopPlatform ? const BoxConstraints(maxWidth: 560) : null,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: GlassSurface(
        radius: AppRadius.sheet + 8,
        blur: Glass.blurThick,
        tint: 0.06,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 5,
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              decoration: BoxDecoration(
                color: Glass.white(0.3),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Flexible(
              child: Material(
                type: MaterialType.transparency,
                child: builder(sheetContext),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
