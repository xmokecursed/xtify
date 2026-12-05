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
    final title = Text(
      track.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: current && !rack ? context.accent.text : Colors.white,
      ),
    );
    final tile = InkWell(
      hoverColor: wide ? AppColors.highlight : null,
      onTap: playableNow(track)
          ? (onTap ?? () => playTrackWithFeedback(context, track, searchedFor: searchedFor))
          : () => playTrackWithFeedback(context, track, searchedFor: searchedFor),
      onLongPress: () => showTrackOptions(context, track),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          wide ? 12 : AppSpacing.screen,
          8,
          wide ? 12 : (hasEnd ? 6 : AppSpacing.screen),
          8,
        ),
        child: Row(
          children: [
            _RowArt(url: track.imageUrl, current: current),
            const SizedBox(width: AppSpacing.gap),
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
                  const SizedBox(height: 3),
                  Text(
                    track.artist.isEmpty
                        ? track.duration
                        : '${track.artist} · ${track.duration}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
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
    return Stack(
      children: [
        ArtImage(url: url, size: 54, radius: 8),
        if (current)
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0x8C000000),
                borderRadius: BorderRadius.circular(context.rounded(8)),
              ),
              child: Center(
                child: Icon(
                  Icons.equalizer_rounded,
                  size: 26,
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
