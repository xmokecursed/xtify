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
    if (context.studio) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
            AppSpacing.screen, end == null ? 20 : 10, AppSpacing.screen, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: StudioText.largeTitle),
                  ),
                ),
                ?end,
                if (showLogo) const XtifyLogo(size: 32),
              ],
            ),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(subtitle!, style: StudioText.sub),
              ),
          ],
        ),
      );
    }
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
    final glass = context.glass;
    return Padding(
      padding: glass
          ? EdgeInsets.fromLTRB(
              AppSpacing.screen, end == null ? 30 : 22, AppSpacing.screen, 24)
          : EdgeInsets.fromLTRB(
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
                    style: TextStyle(
                      fontSize: glass ? 40 : 34,
                      fontWeight: glass ? FontWeight.w700 : FontWeight.w800,
                      letterSpacing: glass ? -1.8 : -1.1,
                      height: glass ? 1.05 : 1.1,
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
    if (context.studio) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title, style: StudioText.title),
                  ),
                  if (subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle!, style: StudioText.sub),
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      );
    }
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
                    style: TextStyle(
                      fontSize: context.glass ? 23 : 22,
                      fontWeight:
                          context.glass ? FontWeight.w700 : FontWeight.w800,
                      letterSpacing: context.glass ? -0.7 : -0.5,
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
      height: (wide ? height + 24 : height) + more + (context.studio ? 14 : 0),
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
    final studio = context.studio;
    final glass = context.glass;
    final corner = BorderRadius.circular(size * 0.24);
    final image = Image.asset(
      'assets/icon/logo.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
      cacheWidth: (size * 3).round(),
      errorBuilder: (_, _, _) =>
          Icon(Icons.graphic_eq, size: size * 0.6, color: Colors.white),
    );
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: studio ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: studio ? corner : null,
        border: Border.all(
          color: glass ? const Color(0x38FFFFFF) : AppColors.hairline,
        ),
        boxShadow: glass
            ? const [BoxShadow(color: Color(0x14FFFFFF), blurRadius: 18)]
            : null,
      ),
      child: studio
          ? ClipRRect(borderRadius: corner, child: image)
          : ClipOval(child: image),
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
    final glass = context.glass;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: glass ? Curves.easeOutQuart : Curves.easeOutCubic,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, (1 - t) * (glass ? 18 : 14)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
