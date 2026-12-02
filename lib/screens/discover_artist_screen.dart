import 'package:flutter/material.dart';

import '../models/track_model.dart';
import '../services/audio_service.dart';
import '../services/auto_queue_service.dart';
import '../services/recommendation_service.dart';
import '../services/taste_service.dart';
import '../services/youtube_catalog.dart';
import '../theme/app_theme.dart';
import '../widgets/layout.dart';
import '../widgets/media_tile.dart';
import '../widgets/player_sheet.dart';
import '../widgets/recommendation_shelves.dart' show dismissRecommendedArtist;
import '../widgets/track_row.dart';

// The page of an artist that Xtify suggests: why it was suggested, the songs
// that matched the person's taste, and the artist's popular songs. "Play mix"
// plays the matching songs first and the popular ones after them.
class DiscoverArtistScreen extends StatefulWidget {
  final RecArtist artist;

  const DiscoverArtistScreen({super.key, required this.artist});

  @override
  State<DiscoverArtistScreen> createState() => _DiscoverArtistScreenState();
}

class _DiscoverArtistScreenState extends State<DiscoverArtistScreen> {
  late final Future<List<Track>> _popular = _loadPopular();

  // The popular songs of the artist, without the ones already listed as
  // matching, and without songs the person said they are not interested in.
  Future<List<Track>> _loadPopular() async {
    try {
      final found = await YouTubeCatalog.artistSongs(widget.artist.name);
      final taste = TasteService.instance;
      final seen = <String>{for (final t in widget.artist.songs) t.id};
      final out = <Track>[];
      for (final t in found) {
        if (!t.isPlayable || !AutoQueueService.fits(t) || taste.isHidden(t)) continue;
        if (seen.add(t.id)) out.add(t);
      }
      return out;
    } catch (e) {
      debugPrint('discover: the songs of ${widget.artist.name} could not be loaded: $e');
      return const <Track>[];
    }
  }

  // The songs that matched first, the popular ones after them. The popular
  // list never repeats a matching song.
  List<Track> _mix(List<Track> popular) => <Track>[...widget.artist.songs, ...popular];

  void _play(List<Track> mix, {int start = 0, bool shuffle = false}) {
    if (mix.isEmpty) return;
    XtifyAudioHandler.instance
        .playPlaylist(mix, startIndex: start, shuffle: shuffle)
        .catchError((Object e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start playback')),
        );
      }
    });
  }

  void _notInterested() {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    dismissRecommendedArtist(messenger, widget.artist);
    navigator.pop();
  }

  Widget _head() {
    final a = widget.artist;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 8, AppSpacing.screen, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ArtImage(
            url: a.imageUrl,
            size: 88,
            circular: true,
            fallbackIcon: Icons.person,
          ),
          const SizedBox(width: AppSpacing.gap + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  a.reason,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buttons(List<Track> mix) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 12, AppSpacing.screen, 16),
      child: Row(
        children: [
          FilledButton.icon(
            onPressed: mix.isEmpty ? null : () => _play(mix),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Play mix'),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: mix.isEmpty ? null : () => _play(mix, shuffle: true),
            icon: const Icon(Icons.shuffle),
            label: const Text('Shuffle'),
          ),
        ],
      ),
    );
  }

  Widget _page(BuildContext context, AsyncSnapshot<List<Track>> snap) {
    final a = widget.artist;
    final waiting = snap.connectionState != ConnectionState.done;
    final popular = snap.data ?? const <Track>[];
    final mix = _mix(popular);
    return ListView(
      padding: const EdgeInsets.only(bottom: 140),
      children: [
        _head(),
        _buttons(mix),
        if (a.songs.isNotEmpty) ...[
          const SectionHeader(
            title: 'Picked for you',
            subtitle: 'Songs that fit what you play',
          ),
          for (var i = 0; i < a.songs.length; i++)
            TrackRow(
              key: ValueKey<String>('pick-${a.songs[i].id}'),
              track: a.songs[i],
              onTap: () => _play(mix, start: i),
            ),
          const SizedBox(height: AppSpacing.section - 6),
        ],
        const SectionHeader(title: 'Popular'),
        if (waiting)
          const EmptyHint(text: '', loading: true)
        else if (popular.isEmpty)
          const EmptyHint(text: 'No more songs found right now.')
        else
          for (var i = 0; i < popular.length; i++)
            TrackRow(
              key: ValueKey<String>('popular-${popular[i].id}'),
              track: popular[i],
              onTap: () => _play(mix, start: a.songs.length + i),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.artist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Not interested',
            icon: const Icon(Icons.thumb_down_outlined),
            onPressed: _notInterested,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          FutureBuilder<List<Track>>(
            future: _popular,
            builder: _page,
          ),
          const PlayerSheet(),
        ],
      ),
    );
  }
}
