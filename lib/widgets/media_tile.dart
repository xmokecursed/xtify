import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../desktop/desktop_scope.dart';
import '../desktop/hover_builder.dart';
import '../services/download_service.dart';
import '../theme/app_theme.dart';
import '../utils/image_cache.dart';
import 'pressable.dart';

ImageProvider artProviderFor(String url) {
  if (url.startsWith('file://')) return FileImage(File.fromUri(Uri.parse(url)));
  return CachedNetworkImageProvider(url);
}

class ArtImage extends StatelessWidget {
  final String url;
  final double size;
  final double radius;
  final bool circular;
  final IconData fallbackIcon;

  const ArtImage({
    super.key,
    required this.url,
    required this.size,
    this.radius = AppRadius.art,
    this.circular = false,
    this.fallbackIcon = Icons.music_note,
  });

  Widget _fallback() =>
      Center(child: Icon(fallbackIcon, color: Colors.white38, size: size * 0.35));

  ImageProvider? _localCover(String url) {
    final path = DownloadService.instance.coverFor(url);
    if (path == null) return null;
    return ResizeImage(FileImage(File(path)), width: (size * 3).round());
  }

  @override
  Widget build(BuildContext context) {
    final corner = context.studio
        ? (radius == 0 ? 0.0 : studioArtRadius(size))
        : circular && !context.rack
            ? size / 2
            : context.rounded(radius);
    return ClipRRect(
      borderRadius: BorderRadius.circular(corner),
      child: Container(
        width: size,
        height: size,
        color: AppColors.card,
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(corner),
          border: Border.all(color: AppColors.hairline),
        ),
        child: url.isEmpty
            ? _fallback()
            : Image(
                image: url.startsWith('file://')
                    ? ResizeImage(
                        FileImage(File.fromUri(Uri.parse(url))),
                        width: (size * 3).round(),
                      )
                    : _localCover(url) ??
                        CachedNetworkImageProvider(
                          url,
                          maxWidth: (size * 3).round(),
                          cacheManager: XtifyImageCache.instance,
                        ),
                width: size,
                height: size,
                fit: BoxFit.cover,
                frameBuilder: (_, child, frame, sync) => sync
                    ? child
                    : AnimatedOpacity(
                        opacity: frame == null ? 0 : 1,
                        duration: AppMotion.medium,
                        curve: AppMotion.curve,
                        child: child,
                      ),
                errorBuilder: (_, _, _) => _fallback(),
              ),
      ),
    );
  }
}

class MediaTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String imageUrl;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool circular;
  final IconData fallbackIcon;
  final Widget? badge;
  final double size;
  final VoidCallback? onPlay;

  const MediaTile({
    super.key,
    required this.title,
    required this.imageUrl,
    this.subtitle,
    this.onTap,
    this.onLongPress,
    this.circular = false,
    this.fallbackIcon = Icons.music_note,
    this.badge,
    this.size = 140,
    this.onPlay,
  });

  TextStyle _titleStyle(BuildContext context) => context.studio
      ? StudioText.tile
      : const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
          color: Colors.white,
        );

  TextStyle _subtitleStyle(BuildContext context) => context.studio
      ? StudioText.sub
      : const TextStyle(fontSize: 12, color: AppColors.textSecondary);

  Widget _wide(BuildContext outer) {
    final centred = circular && !outer.rack && !outer.studio;
    final align = centred ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = centred ? TextAlign.center : TextAlign.start;
    final side = outer.studio ? size * 1.1 : size;
    return SizedBox(
      width: side + 24,
      child: HoverBuilder(
        builder: (context, hovered) => Pressable(
          onTap: onTap,
          onLongPress: onLongPress,
          focusRadius: context.rounded(14),
          hoverTint: true,
          scale: 0.98,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: align,
              children: [
                Stack(
                  children: [
                    ArtImage(
                      url: imageUrl,
                      size: side,
                      circular: circular,
                      fallbackIcon: fallbackIcon,
                    ),
                    if (badge != null) Positioned(right: 0, top: 0, child: badge!),
                    if (onPlay != null)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: IgnorePointer(
                          ignoring: !hovered,
                          child: AnimatedOpacity(
                            opacity: hovered ? 1 : 0,
                            duration: const Duration(milliseconds: 150),
                            child: Semantics(
                              button: true,
                              label: 'Play $title',
                              excludeSemantics: true,
                              onTap: onPlay,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: onPlay,
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: context.accent.fill,
                                    shape: context.rack
                                        ? BoxShape.rectangle
                                        : BoxShape.circle,
                                    borderRadius: context.rack
                                        ? BorderRadius.circular(RackColors.radius)
                                        : null,
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x66000000),
                                        blurRadius: 12,
                                        offset: Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    Icons.play_arrow_rounded,
                                    color: context.accent.onFill,
                                    size: 28,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                SizedBox(height: outer.studio ? 8 : 10),
                SizedBox(
                  width: side,
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: textAlign,
                    style: _titleStyle(outer),
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: outer.studio ? 2 : 3),
                    child: SizedBox(
                      width: side,
                      child: Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: textAlign,
                        style: _subtitleStyle(outer),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (DesktopScope.isWide(context)) return _wide(context);
    final centred = circular && !context.rack && !context.studio;
    final align = centred ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final textAlign = centred ? TextAlign.center : TextAlign.start;
    final side = context.studio ? size * 1.1 : size;
    return SizedBox(
      width: side,
      child: Pressable(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: align,
          children: [
            Stack(
              children: [
                ArtImage(
                  url: imageUrl,
                  size: side,
                  circular: circular,
                  fallbackIcon: fallbackIcon,
                ),
                if (badge != null) Positioned(right: 0, bottom: 0, child: badge!),
              ],
            ),
            SizedBox(height: context.studio ? 8 : 10),
            SizedBox(
              width: side,
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: textAlign,
                style: _titleStyle(context),
              ),
            ),
            if (subtitle != null && subtitle!.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: context.studio ? 2 : 3),
                child: SizedBox(
                  width: side,
                  child: Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: textAlign,
                    style: _subtitleStyle(context),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
