import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'pressable.dart';
import 'rack.dart';
import 'studio.dart';

class SettingsGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const SettingsGroup({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    if (context.studio) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 7),
              child: Semantics(
                header: true,
                label: title,
                excludeSemantics: true,
                child: Text(
                  title.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.4,
                    color: StudioColors.secondary,
                  ),
                ),
              ),
            ),
            Material(
              color: StudioColors.card,
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadius.circular(StudioColors.radius),
              child: Column(
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0) const StudioSeparator(indent: 16),
                    children[i],
                  ],
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (context.rack) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, 22),
        child: Material(
          color: RackColors.panel,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(RackColors.radius),
            side: const BorderSide(color: RackColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Semantics(
                  header: true,
                  label: title,
                  excludeSemantics: true,
                  child: Text(title.toUpperCase(), style: rackLabel()),
                ),
              ),
              const RackRule(),
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const RackRule(),
                children[i],
              ],
            ],
          ),
        ),
      );
    }
    final glass = context.glass;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              glass ? title : title.toUpperCase(),
              style: TextStyle(
                fontSize: glass ? 14 : 12,
                fontWeight: glass ? FontWeight.w600 : FontWeight.w700,
                letterSpacing: glass ? -0.1 : 0.8,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Material(
            color: glass ? const Color(0x0EFFFFFF) : AppColors.card,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(glass ? 26 : 14),
              side: const BorderSide(color: AppColors.hairline),
            ),
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, thickness: 1, color: AppColors.hairline),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InfoTip extends StatelessWidget {
  final String message;

  const InfoTip(this.message, {super.key});

  @override
  Widget build(BuildContext context) {
    final rack = context.rack;
    return Tooltip(
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 14),
      waitDuration: const Duration(milliseconds: 250),
      preferBelow: true,
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(horizontal: 20),
      textStyle: const TextStyle(fontSize: 13, height: 1.35, color: Colors.white),
      decoration: BoxDecoration(
        color: rack
            ? RackColors.panel
            : (context.studio ? StudioColors.raised : AppColors.border),
        borderRadius: BorderRadius.circular(context.rounded(12)),
        border: Border.all(color: rack ? RackColors.edge : AppColors.hairline),
      ),
      child: const Padding(
        padding: EdgeInsets.all(8),
        child: Icon(
          Icons.info_outline_rounded,
          size: 17,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

class SettingRow extends StatelessWidget {
  final String title;
  final String info;
  final String? subtitle;
  final Widget? trailing;
  final Widget? below;
  final VoidCallback? onTap;

  const SettingRow({
    super.key,
    required this.title,
    required this.info,
    this.subtitle,
    this.trailing,
    this.below,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    final end = trailing;
    final extra = below;
    final studio = context.studio;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, studio ? 6 : 8, 8, studio ? 6 : 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: studio
                                  ? StudioText.body
                                  : const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                            ),
                          ),
                          InfoTip(info),
                        ],
                      ),
                      if (sub != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            sub,
                            style: studio
                                ? StudioText.sub
                                : const TextStyle(
                                    fontSize: 13,
                                    height: 1.3,
                                    color: AppColors.textSecondary,
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (end != null) end,
              ],
            ),
            if (extra != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 4, 8, 6),
                child: extra,
              ),
          ],
        ),
      ),
    );
  }
}

class SettingSwitchRow extends StatelessWidget {
  final String title;
  final String info;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const SettingSwitchRow({
    super.key,
    required this.title,
    required this.info,
    required this.value,
    required this.onChanged,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return SettingRow(
      title: title,
      info: info,
      subtitle: subtitle,
      onTap: () => onChanged(!value),
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}

class OptionPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  final Widget? leading;

  const OptionPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final lead = leading;
    if (context.studio) {
      return Semantics(
        selected: selected,
        child: Pressable(
          onTap: onTap,
          focusRadius: 18,
          scale: 0.97,
          child: AnimatedContainer(
            duration: AppMotion.scaled(context, AppMotion.fast),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: selected ? Colors.white : StudioColors.raised,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (lead != null) ...[lead, const SizedBox(width: 8)],
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                      color: selected ? Colors.black : Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (context.rack) {
      return Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppMotion.scaled(context, AppMotion.fast),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              color: selected ? RackColors.bg : Colors.transparent,
              border: Border.all(
                color: selected ? RackColors.edge : RackColors.line,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                lead ?? Led(lit: selected, size: 7),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: selected ? RackColors.ink : RackColors.mute,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.scaled(context, AppMotion.fast),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            color: selected ? Colors.white : Colors.transparent,
            border: Border.all(color: selected ? Colors.white : AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (lead != null) ...[lead, const SizedBox(width: 8)],
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.black : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class OptionPills<T> extends StatelessWidget {
  final List<T> options;
  final T selected;
  final String Function(T value) label;
  final ValueChanged<T> onPick;

  const OptionPills({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          OptionPill(
            label: label(option),
            selected: option == selected,
            onTap: () => onPick(option),
          ),
      ],
    );
  }
}

class AccentPicker extends StatelessWidget {
  final AppAccent selected;
  final ValueChanged<AppAccent> onPick;

  const AccentPicker({super.key, required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final accent in AppAccent.all)
          OptionPill(
            label: accent.name,
            selected: accent.id == selected.id,
            onTap: () => onPick(accent),
            leading: _ColourDot(
              colour: accent.fill,
              onLight: accent.id == selected.id,
            ),
          ),
      ],
    );
  }
}

class _ColourDot extends StatelessWidget {
  final Color colour;

  final bool onLight;

  const _ColourDot({required this.colour, required this.onLight});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colour,
        border: Border.all(color: onLight ? Colors.black38 : Colors.white38),
      ),
    );
  }
}
