import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'media_tile.dart';
import 'pressable.dart';

class StudioSeparator extends StatelessWidget {
  final double indent;

  const StudioSeparator({super.key, this.indent = 0});

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 0.5,
      thickness: 0.5,
      indent: indent,
      color: StudioColors.separator,
    );
  }
}

class StudioCircleButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;

  const StudioCircleButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size = 30,
  });

  @override
  Widget build(BuildContext context) {
    return Pressable(
      label: label,
      onTap: onTap,
      focusRadius: 22,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(
          child: Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(
              color: StudioColors.raised,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: size * 0.6, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class StudioSoftButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  const StudioSoftButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final tint = onPressed == null ? StudioColors.tertiary : context.accent.text;
    return Pressable(
      onTap: onPressed,
      focusRadius: 10,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: StudioColors.raised,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: tint),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: tint,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StudioListRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String imageUrl;
  final IconData fallbackIcon;
  final VoidCallback? onTap;
  final bool last;
  final double artSize;

  const StudioListRow({
    super.key,
    required this.title,
    required this.imageUrl,
    this.subtitle,
    this.fallbackIcon = Icons.music_note,
    this.onTap,
    this.last = false,
    this.artSize = 52,
  });

  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Pressable(
          onTap: onTap,
          scale: 1,
          focusRadius: 8,
          hoverTint: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screen,
              vertical: 6,
            ),
            child: Row(
              children: [
                ArtImage(url: imageUrl, size: artSize, fallbackIcon: fallbackIcon),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: StudioText.row,
                      ),
                      if (sub != null && sub.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: StudioText.sub,
                        ),
                      ],
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: StudioColors.tertiary,
                ),
              ],
            ),
          ),
        ),
        if (!last) StudioSeparator(indent: AppSpacing.screen + artSize + 12),
      ],
    );
  }
}
