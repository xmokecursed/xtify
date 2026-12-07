import 'package:flutter/material.dart';
import '../models/album_model.dart';
import '../models/track_model.dart';
import '../services/audio_service.dart';
import '../services/playlist_service.dart';
import '../services/youtube_catalog.dart';
import '../theme/app_theme.dart';
import '../widgets/download_widgets.dart';
import '../widgets/media_tile.dart';
import '../widgets/player_sheet.dart';
import '../widgets/studio.dart';
import '../widgets/track_row.dart';

class AlbumScreen extends StatefulWidget {
  final AlbumInfo album;
  const AlbumScreen({super.key, required this.album});

  @override
  State<AlbumScreen> createState() => _AlbumScreenState();
}

class _AlbumScreenState extends State<AlbumScreen> {
  late Future<List<Track>> _tracks;
  bool _saving = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _tracks = YouTubeCatalog.albumTracks(widget.album);
  }

  void _retry() {
    setState(() {
      _tracks = YouTubeCatalog.albumTracks(widget.album);
    });
  }

  void _play(List<Track> tracks, {int start = 0, bool shuffle = false}) {
    XtifyAudioHandler.instance
        .playPlaylist(tracks, startIndex: start, shuffle: shuffle)
        .catchError((Object e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start playback')),
        );
      }
    });
  }

  bool _alreadySaved(List<Track> tracks) {
    final title = widget.album.title.trim();
    for (final p in PlaylistService.instance.playlists.value) {
      if (p.title == title &&
          p.tracks.length == tracks.length &&
          p.tracks.isNotEmpty &&
          p.tracks.first.id == tracks.first.id) {
        return true;
      }
    }
    return false;
  }

  Future<void> _save(List<Track> tracks) async {
    if (_saving || _saved || tracks.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    if (_alreadySaved(tracks)) {
      setState(() => _saved = true);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        const SnackBar(content: Text('This album is already in your playlists')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await PlaylistService.instance.createFrom(
        widget.album.title,
        tracks,
        description: widget.album.credit,
      );
      if (mounted) setState(() => _saved = true);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(content: Text('Saved "${widget.album.title}" to your playlists')),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save the playlist')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _actions(BuildContext context, List<Track> tracks) {
    final studio = context.studio;
    final canSave = !_saved && !_saving;
    final saveLabel = _saved ? 'Saved to playlists' : 'Save as playlist';
    final VoidCallback? onSave = canSave ? () => _save(tracks) : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (studio)
            Row(
              children: [
                Expanded(
                  child: StudioSoftButton(
                    icon: Icons.play_arrow_rounded,
                    label: 'Play',
                    onPressed: () => _play(tracks),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: StudioSoftButton(
                    icon: Icons.shuffle_rounded,
                    label: 'Shuffle',
                    onPressed: () => _play(tracks, shuffle: true),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _play(tracks),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play'),
                  ),
                ),
                const SizedBox(width: AppSpacing.gap),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _play(tracks, shuffle: true),
                    icon: const Icon(Icons.shuffle_rounded),
                    label: const Text('Shuffle'),
                  ),
                ),
              ],
            ),
          const SizedBox(height: 12),
          if (studio)
            StudioSoftButton(
              icon: _saved ? Icons.check_rounded : Icons.playlist_add_rounded,
              label: saveLabel,
              onPressed: onSave,
            )
          else
            OutlinedButton.icon(
              onPressed: onSave,
              icon: Icon(_saved ? Icons.check_rounded : Icons.playlist_add_rounded),
              label: Text(saveLabel),
            ),
          const SizedBox(height: 12),
          PlaylistDownloadBar(tracks: tracks),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final album = widget.album;
    final studio = context.studio;
    return Scaffold(
      appBar: AppBar(title: studio ? null : Text(album.title)),
      body: Stack(
        children: [
          FutureBuilder<List<Track>>(
            future: _tracks,
            builder: (context, snap) {
              final done = snap.connectionState == ConnectionState.done;
              final tracks = snap.data ?? const <Track>[];
              final ready = done && !snap.hasError && tracks.isNotEmpty;
              return CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _AlbumHeader(
                      album: album,
                      count: ready ? tracks.length : null,
                    ),
                  ),
                  if (!done)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: Colors.white54,
                            semanticsLabel: 'Loading songs',
                          ),
                        ),
                      ),
                    )
                  else if (!ready)
                    SliverToBoxAdapter(
                      child: _AlbumUnavailable(failed: snap.hasError, onRetry: _retry),
                    )
                  else ...[
                    SliverToBoxAdapter(child: _actions(context, tracks)),
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => TrackRow(
                          track: tracks[i],
                          onTap: () => _play(tracks, start: i),
                        ),
                        childCount: tracks.length,
                      ),
                    ),
                  ],
                  SliverToBoxAdapter(
                    child: SizedBox(height: context.glass ? AppSpacing.floating : 140),
                  ),
                ],
              );
            },
          ),
          const PlayerSheet(),
        ],
      ),
    );
  }
}

class _AlbumHeader extends StatelessWidget {
  final AlbumInfo album;
  final int? count;

  const _AlbumHeader({required this.album, required this.count});

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final songs = count == null ? '' : (count == 1 ? '1 song' : '$count songs');
    final line = <String>[
      if (album.credit.isNotEmpty) album.credit,
      if (songs.isNotEmpty) songs,
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 4, AppSpacing.screen, 18),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            ArtImage(
              url: album.imageUrl,
              size: 200,
              fallbackIcon: Icons.album_outlined,
            ),
            const SizedBox(height: 16),
            if (studio) ...[
              Semantics(
                header: true,
                child: Text(
                  album.title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: StudioText.title.copyWith(fontSize: 22),
                ),
              ),
              const SizedBox(height: 4),
            ],
            if (line.isNotEmpty)
              Text(
                line,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: studio
                    ? StudioText.sub
                    : const TextStyle(fontSize: 13, color: AppColors.textSecondary),
              ),
          ],
        ),
      ),
    );
  }
}

class _AlbumUnavailable extends StatelessWidget {
  final bool failed;
  final VoidCallback onRetry;

  const _AlbumUnavailable({required this.failed, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen, vertical: 24),
      child: Column(
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              failed
                  ? 'Could not load this album.\nCheck your connection and try again.'
                  : 'No songs found for this album.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}
