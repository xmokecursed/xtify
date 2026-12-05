import 'package:flutter/material.dart';
import '../desktop/desktop_scope.dart';
import '../theme/app_theme.dart';
import 'rack.dart';

class ScreenHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  final bool showLogo;

  final Widget? trailing;

  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.showLogo = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final end = trailing;
    if (context.rack) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
            AppSpacing.screen, end == null ? 24 : 18, AppSpacing.screen, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (showLogo) ...[
                  const XtifyLogo(size: 36),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Semantics(
                    header: true,
                    label: title,
                    excludeSemantics: true,
                    child: Text(
                      title.toUpperCase(),
                      style: rackLabel(
                        color: RackColors.ink,
                        size: 24,
                        weight: FontWeight.w800,
                        tracking: 0.1,
                      ),
                    ),
                  ),
                ),
                ?end,
              ],
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  subtitle!,
                  style: const TextStyle(fontSize: 15, color: AppColors.textSecondary),
                ),
              ),
            const SizedBox(height: 14),
            const RackRule(),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
          AppSpacing.screen, end == null ? 24 : 18, AppSpacing.screen, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (showLogo) ...[
                const XtifyLogo(size: 36),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.1,
                      height: 1.1,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              ?end,
            ],
          ),
          if (subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                subtitle!,
                style: const TextStyle(fontSize: 15, color: AppColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SectionHeader({super.key, required this.title, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    if (context.rack) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    label: title,
                    excludeSemantics: true,
                    child: Text(
                      title.toUpperCase(),
                      style: rackLabel(color: RackColors.ink, size: 13),
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  subtitle!,
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
              ),
            const SizedBox(height: 10),
            const RackRule(),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      subtitle!,
                      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class SectionSliver extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  const SectionSliver({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: FadeSlideIn(
        child: Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(title: title, subtitle: subtitle, trailing: trailing),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class HList extends StatelessWidget {
  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  const HList({
    super.key,
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final wide = DesktopScope.isWide(context);
    final more = (MediaQuery.textScalerOf(context).scale(34) - 34)
        .clamp(0.0, 90.0)
        .toDouble();
    return SizedBox(
      height: (wide ? height + 24 : height) + more,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(
          horizontal: wide ? AppSpacing.screen - 12 : AppSpacing.screen,
        ),
        itemCount: itemCount,
        separatorBuilder: (_, _) => SizedBox(width: wide ? 0 : AppSpacing.gap),
        itemBuilder: itemBuilder,
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  final String text;
  final bool loading;

  const EmptyHint({super.key, required this.text, this.loading = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 96, minWidth: double.infinity),
        child: Center(
          child: loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
                )
              : Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                ),
        ),
      ),
    );
  }
}

class XtifyLogo extends StatelessWidget {
  final double size;
  const XtifyLogo({super.key, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.hairline),
      ),
      child: ClipOval(
        child: Image.asset(
          'assets/icon/logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
          cacheWidth: (size * 3).round(),
          errorBuilder: (_, _, _) =>
              Icon(Icons.graphic_eq, size: size * 0.6, color: Colors.white),
        ),
      ),
    );
  }
}

class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final Duration duration;
  const FadeSlideIn({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 420),
  });

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 14), child: child),
      ),
      child: child,
    );
  }
}
