import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

Color ledOf(BuildContext context) {
  final accent = context.accent;
  return accent.id == AppAccent.standard.id ? RackColors.ok : accent.text;
}

TextStyle rackLabel({
  Color color = RackColors.mute,
  double size = 12,
  FontWeight weight = FontWeight.w700,
  double tracking = 0.14,
}) =>
    TextStyle(
      fontSize: size,
      fontWeight: weight,
      letterSpacing: size * tracking,
      height: 1.2,
      color: color,
    );

const TextStyle rackTime = TextStyle(
  fontSize: 12,
  letterSpacing: 0.8,
  color: RackColors.mute,
  fontFeatures: [FontFeature.tabularFigures()],
);

class Led extends StatelessWidget {
  final bool lit;
  final double size;

  const Led({super.key, required this.lit, this.size = 8});

  @override
  Widget build(BuildContext context) {
    final colour = ledOf(context);
    return AnimatedContainer(
      duration: AppMotion.scaled(context, AppMotion.fast),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: lit ? colour : RackColors.off,
        boxShadow: lit
            ? [BoxShadow(color: colour.withValues(alpha: 0.55), blurRadius: size)]
            : null,
      ),
    );
  }
}

class RackRule extends StatelessWidget {
  const RackRule({super.key});

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, thickness: 1, color: RackColors.line);
}

class SegmentMeter extends StatelessWidget {
  final double value;
  final int segments;
  final double height;

  const SegmentMeter({
    super.key,
    required this.value,
    this.segments = 32,
    this.height = 8,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.fromHeight(height),
      painter: _MeterPainter(
        value: value.clamp(0.0, 1.0).toDouble(),
        segments: segments,
        on: ledOf(context),
      ),
    );
  }
}

class _MeterPainter extends CustomPainter {
  final double value;
  final int segments;
  final Color on;

  const _MeterPainter({
    required this.value,
    required this.segments,
    required this.on,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 2.0;
    final width = (size.width - gap * (segments - 1)) / segments;
    if (width <= 0 || size.height <= 0) return;
    final lit = value <= 0 ? 0 : (value * segments).round().clamp(1, segments);
    final lightOn = Paint()..color = on;
    final lightOff = Paint()..color = RackColors.off;
    for (var i = 0; i < segments; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * (width + gap), 0, width, size.height),
          const Radius.circular(1),
        ),
        i < lit ? lightOn : lightOff,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MeterPainter old) =>
      old.value != value || old.segments != segments || old.on != on;
}
