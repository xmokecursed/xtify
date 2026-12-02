import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../desktop/app_nav.dart';
import '../screens/discover_artist_screen.dart';
import '../services/app_settings.dart';
import '../services/audio_service.dart';
import '../services/recommendation_service.dart';
import '../theme/app_theme.dart';
import 'layout.dart';
import 'media_tile.dart';
import 'track_carousel.dart';

// "Not interested" for a recommended song. It leaves the list at once and is
// not suggested again, and the auto queue does not pick it either. The person
// can take it back for a few seconds, or later in Settings > Your taste.
void dismissRecommendedSong(ScaffoldMessengerState messenger, RecSong song) {
  final undo = RecommendationService.instance.dismissSong(song);
  _announce(messenger, 'Got it. Xtify will not suggest this song again.', undo);
}

void dismissRecommendedArtist(ScaffoldMessengerState messenger, RecArtist artist) {
  final undo = RecommendationService.instance.dismissArtist(artist);
  _announce(messenger, 'Got it. Xtify will not suggest ${artist.name} again.', undo);
}

void _announce(ScaffoldMessengerState messenger, String text, VoidCallback? undo) {
  messenger.hideCurrentSnackBar();
  if (undo == null) {
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not save this right now. Nothing was changed.')),
    );
    return;
  }
  messenger.showSnackBar(SnackBar(
    content: Text(text),
    duration: const Duration(seconds: 6),
    action: SnackBarAction(label: 'Undo', onPressed: undo),
  ));
}

// The two lists on Home: artists the person has not played that fit their
// taste, and songs that fit it. The lists are made by RecommendationService;
// this only shows them and tells the service when Home is on screen.
class RecommendationShelves extends StatefulWidget {
  const RecommendationShelves({super.key});

  @override
  State<RecommendationShelves> createState() => _RecommendationShelvesState();
}

class _RecommendationShelvesState extends State<RecommendationShelves> {
  final RecommendationService _recs = RecommendationService.instance;

  @override
  void initState() {
    super.initState();
    _recs.loading.addListener(_onLoading);
    AppNav.instance.tab.addListener(_onTab);
    AppSettings.instance.recommendations.addListener(_onSetting);
    // Not while the page is being built: starting a refresh changes state that
    // other widgets listen to.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _visit();
    });
  }

  @override
  void dispose() {
    _recs.loading.removeListener(_onLoading);
    AppNav.instance.tab.removeListener(_onTab);
    AppSettings.instance.recommendations.removeListener(_onSetting);
    super.dispose();
  }

  bool get _onHome => AppNav.instance.tab.value == AppNav.homeTab;

  // Home is on screen: bring the lists up to date when they are old, and note
  // that these lists had their chance to be seen.
  void _visit() {
    if (!AppSettings.instance.recommendations.value) return;
    _recs.maybeRefresh();
    _recs.markSeen();
  }

  void _onTab() {
    if (_onHome) _visit();
  }

  // New lists have just been made while Home is open.
  void _onLoading() {
    if (!_recs.loading.value && _onHome && AppSettings.instance.recommendations.value) {
      _recs.markSeen();
    }
  }

  void _onSetting() {
    if (AppSettings.instance.recommendations.value) _recs.maybeRefresh();
  }

  void _open(BuildContext context, RecArtist artist) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => DiscoverArtistScreen(artist: artist)),
    );
  }

  void _play(BuildContext context, RecArtist artist) {
    if (artist.songs.isEmpty) return;
    XtifyAudioHandler.instance.playPlaylist(artist.songs).catchError((Object e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start playback')),
        );
      }
    });
  }

  void _notInterestedSong(BuildContext context, String id) {
    for (final s in _recs.songs.value) {
      if (s.track.id != id) continue;
      dismissRecommendedSong(ScaffoldMessenger.of(context), s);
      return;
    }
  }

  Future<void> _artistMenu(BuildContext context, RecArtist artist) {
    final messenger = ScaffoldMessenger.of(context);
    return showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screen, 20, AppSpacing.screen, 12),
              child: Row(
                children: [
                  ArtImage(
                    url: artist.imageUrl,
                    size: 52,
                    circular: true,
                    fallbackIcon: Icons.person,
                  ),
                  const SizedBox(width: AppSpacing.gap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          artist.reason,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Play a mix'),
              onTap: () {
                Navigator.pop(sheetContext);
                if (context.mounted) _play(context, artist);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
              leading: const Icon(Icons.person_outline_rounded),
              title: const Text('Open artist'),
              onTap: () {
                Navigator.pop(sheetContext);
                if (context.mounted) _open(context, artist);
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
              leading: const Icon(Icons.thumb_down_outlined),
              title: const Text('Not interested'),
              onTap: () {
                Navigator.pop(sheetContext);
                dismissRecommendedArtist(messenger, artist);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _artists(BuildContext context, List<RecArtist> artists) {
    return _Section(
      title: 'Artists you may like',
      subtitle: 'New to you, close to what you play',
      trailing: _Busy(_recs.loading),
      child: HList(
        height: 200,
        itemCount: artists.length,
        itemBuilder: (context, i) {
          final a = artists[i];
          return MediaTile(
            key: ValueKey<String>('rec-artist-${a.key}'),
            title: a.name,
            subtitle: a.shortReason,
            imageUrl: a.imageUrl,
            circular: true,
            fallbackIcon: Icons.person,
            onPlay: () => _play(context, a),
            onTap: () => _open(context, a),
            onLongPress: () => _artistMenu(context, a),
          );
        },
      ),
    );
  }

  Widget _songs(BuildContext context, List<RecSong> songs, {required bool busy}) {
    return _Section(
      title: 'Songs you may like',
      subtitle: 'New songs that fit your taste',
      trailing: busy ? _Busy(_recs.loading) : null,
      child: TrackCarousel(
        tracks: [for (final s in songs) s.track],
        emptyText: '',
        onNotInterested: (t) => _notInterestedSong(context, t.id),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final artists = _recs.artists.value;
    final songs = _recs.songs.value;
    if (artists.isEmpty && songs.isEmpty) {
      final learning = AppSettings.instance.learnTaste.value;
      return _Section(
        title: 'You may like',
        subtitle: 'Picked from what you play',
        trailing: _Busy(_recs.loading),
        child: EmptyHint(
          text: learning
              ? 'Play, like or download a few songs and Xtify will suggest artists and songs you may like.'
              : 'Learning is off. Turn on "Learn from what I play" in Settings to get suggestions.',
          loading: _recs.loading.value,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (artists.isNotEmpty) _artists(context, artists),
        if (songs.isNotEmpty) _songs(context, songs, busy: artists.isEmpty),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: ValueListenableBuilder<bool>(
        valueListenable: AppSettings.instance.recommendations,
        builder: (context, on, _) {
          if (!on) return const SizedBox.shrink();
          return ListenableBuilder(
            listenable: Listenable.merge([
              _recs.artists,
              _recs.songs,
              _recs.loading,
              AppSettings.instance.learnTaste,
            ]),
            builder: (context, _) => _content(context),
          );
        },
      ),
    );
  }
}

// The same layout as SectionSliver, for use inside one box.
class _Section extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget? trailing;
  final Widget child;

  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return FadeSlideIn(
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
    );
  }
}

class _Busy extends StatelessWidget {
  final ValueListenable<bool> listenable;

  const _Busy(this.listenable);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: listenable,
      builder: (_, busy, _) => SizedBox(
        width: 16,
        height: 16,
        child: busy
            ? const CircularProgressIndicator(strokeWidth: 2, color: Colors.white70)
            : null,
      ),
    );
  }
}
