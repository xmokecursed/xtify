import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../desktop/desktop_scope.dart';
import '../models/track_model.dart';
import '../theme/app_theme.dart';
import 'download_widgets.dart';
import '../services/connectivity_service.dart';
import '../services/download_service.dart';
import '../services/now_playing.dart';
import 'favourite_button.dart';
import 'media_tile.dart';
import 'play_helper.dart';
import 'playlist_sheets.dart';
import 'rack.dart';
import 'studio.dart';

class TrackRow extends StatelessWidget {
  final Track track;
  final VoidCallback? onTap;
  final bool showFavourite;
  final bool showDownload;
  final bool showMore;
  final Widget? trailing;

  final String? searchedFor;

  const TrackRow({
    super.key,
    required this.track,
    this.onTap,
    this.showFavourite = true,
    this.showDownload = true,
    this.showMore = true,
    this.trailing,
    this.searchedFor,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        ConnectivityService.instance.online,
        DownloadService.instance.items,
        NowPlaying.instance.id,
      ]),
      builder: (context, _) => Opacity(
        opacity: playableNow(track) ? 1 : 0.4,
        child: _row(context, NowPlaying.instance.id.value == track.id),
      ),
    );
  }

  Widget _row(BuildContext context, bool current) {
    final wide = DesktopScope.isWide(context);
    final hasEnd = showFavourite || showDownload || showMore || trailing != null;
    final rack = context.rack;
    final studio = context.studio;
    final glass = context.glass;
    final title = Text(
      track.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: studio
          ? StudioText.row
              .copyWith(color: current ? context.accent.text : Colors.white)
          : TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: current && !rack ? context.accent.text : Colors.white,
            ),
    );
    final tile = InkWell(
      borderRadius: glass ? BorderRadius.circular(20) : null,
      hoverColor: wide ? AppColors.highlight : null,
      onTap: playableNow(track)
          ? (onTap ?? () => playTrackWithFeedback(context, track, searchedFor: searchedFor))
          : () => playTrackWithFeedback(context, track, searchedFor: searchedFor),
      onLongPress: () => showTrackOptions(context, track),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          wide ? 12 : (glass ? AppSpacing.screen - 10 : AppSpacing.screen),
          studio ? 6 : 8,
          wide
              ? 12
              : (hasEnd
                  ? (glass ? 4 : 6)
                  : (glass ? AppSpacing.screen - 10 : AppSpacing.screen)),
          studio ? 6 : 8,
        ),
        child: Row(
          children: [
            _RowArt(url: track.imageUrl, current: current),
            SizedBox(width: studio ? 12 : AppSpacing.gap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (rack && current)
                    Row(
                      children: [
                        const Led(lit: true, size: 7),
                        const SizedBox(width: 8),
                        Expanded(child: title),
                      ],
                    )
                  else
                    title,
                  SizedBox(height: studio ? 2 : 3),
                  Text(
                    track.artist.isEmpty
                        ? track.duration
                        : '${track.artist} · ${track.duration}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: studio
                        ? StudioText.sub
                        : const TextStyle(
                            fontSize: 13, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            if (showFavourite) FavouriteButton(track: track),
            if (showDownload) DownloadButton(track: track),
            if (showMore)
              IconButton(
                visualDensity: kSongButtonDensity,
                tooltip: 'More options for ${track.title}',
                icon: const Icon(Icons.more_horiz, size: 22),
                onPressed: () => showTrackOptions(context, track),
              ),
            ?trailing,
          ],
        ),
      ),
    );
    final row = Semantics(selected: current ? true : null, child: tile);
    if (!wide) {
      if (studio) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row,
            const StudioSeparator(indent: AppSpacing.screen + 46 + 12),
          ],
        );
      }
      if (glass) {
        return AnimatedContainer(
          duration: AppMotion.fast,
          margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: current
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: row,
        );
      }
      if (!rack) return row;
      return DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: RackColors.line)),
        ),
        child: row,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen, vertical: 3),
      child: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.contextMenu): () =>
              showTrackOptions(context, track),
          const SingleActivator(LogicalKeyboardKey.f10, shift: true): () =>
              showTrackOptions(context, track),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onSecondaryTap: () => showTrackOptions(context, track),
          child: rack
              ? Material(
                  color: RackColors.panel,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(RackColors.radius),
                    side: const BorderSide(color: RackColors.line),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: row,
                )
              : studio
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: row,
                    ),
                    const StudioSeparator(indent: 12 + 46 + 12),
                  ],
                )
              : glass
              ? Material(
                  color: current
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.white.withValues(alpha: 0.045),
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: row,
                )
              : Material(
                  color: AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  clipBehavior: Clip.antiAlias,
                  child: row,
                ),
        ),
      ),
    );
  }
}

class _RowArt extends StatelessWidget {
  final String url;
  final bool current;

  const _RowArt({required this.url, required this.current});

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final art = context.glass ? 14.0 : 8.0;
    final size = studio ? 46.0 : 54.0;
    return Stack(
      children: [
        ArtImage(url: url, size: size, radius: art),
        if (current)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0x8C000000),
                borderRadius: BorderRadius.circular(
                  studio ? studioArtRadius(size) : context.rounded(art),
                ),
              ),
              child: Center(
                child: Icon(
                  Icons.equalizer_rounded,
                  size: studio ? 22 : 26,
                  color: context.accent.text,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class ReorderHandle extends StatelessWidget {
  final int index;

  const ReorderHandle({super.key, required this.index});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ReorderableDragStartListener(
        index: index,
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 12),
              child: Icon(Icons.drag_handle, size: 22, color: AppColors.textSecondary),
            ),
          ),
        ),
      ),
    );
  }
}
