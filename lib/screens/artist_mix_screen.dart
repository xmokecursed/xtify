import 'package:flutter/material.dart';
import '../services/artist_mix_service.dart';
import '../services/audio_service.dart';
import '../theme/app_theme.dart';
import '../widgets/download_widgets.dart';
import '../widgets/player_sheet.dart';
import '../widgets/track_row.dart';

class ArtistMixScreen extends StatelessWidget {
  final String artist;
  const ArtistMixScreen({super.key, required this.artist});

  void _play(BuildContext context, ArtistMix m, {int start = 0, bool shuffle = false}) {
    XtifyAudioHandler.instance
        .playPlaylist(m.tracks, startIndex: start, shuffle: shuffle)
        .catchError((Object e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start playback')),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<ArtistMix>>(
      valueListenable: ArtistMixService.instance.mixes,
      builder: (context, all, _) {
        final m = all
            .where((x) => x.artist.toLowerCase() == artist.toLowerCase())
            .firstOrNull;
        return Scaffold(
          appBar: AppBar(title: Text(m?.title ?? '$artist Mix')),
          body: Stack(
            children: [
              m == null || m.tracks.isEmpty
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text(
                          'This mix is not ready yet.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, color: AppColors.textSecondary),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 140),
                      itemCount: m.tracks.length + 1,
                      itemBuilder: (context, i) {
                        if (i > 0) {
                          return TrackRow(
                            track: m.tracks[i - 1],
                            onTap: () => _play(context, m, start: i - 1),
                            showMore: false,
                          );
                        }
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(
                              AppSpacing.screen, 8, AppSpacing.screen, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  '${m.tracks.length} songs',
                                  style: const TextStyle(
                                      fontSize: 13, color: AppColors.textSecondary),
                                ),
                              ),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => _play(context, m),
                                      icon: const Icon(Icons.play_arrow_rounded),
                                      label: const Text('Play'),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.gap),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _play(context, m, shuffle: true),
                                      icon: const Icon(Icons.shuffle_rounded),
                                      label: const Text('Shuffle'),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              PlaylistDownloadBar(tracks: m.tracks),
                            ],
                          ),
                        );
                      },
                    ),
              const PlayerSheet(),
            ],
          ),
        );
      },
    );
  }
}
