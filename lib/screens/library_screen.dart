import 'package:flutter/material.dart';
import '../desktop/desktop_scope.dart';
import '../models/playlist_model.dart';
import '../services/history_service.dart';
import '../services/playlist_service.dart';
import '../theme/app_theme.dart';
import '../widgets/layout.dart';
import '../widgets/media_tile.dart';
import '../widgets/offline_banner.dart';
import '../widgets/playlist_import_section.dart';
import '../widgets/playlist_sheets.dart';
import '../widgets/settings_button.dart';
import '../widgets/studio.dart';
import 'artist_screen.dart';
import 'playlist_screen.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  Future<void> _create(BuildContext context) async {
    final name = await promptPlaylistName(context);
    if (name == null) return;
    final p = await PlaylistService.instance.create(name);
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlaylistScreen(playlistId: p.id)),
    );
  }

  IconData _playlistIcon(Playlist p) => p.id == PlaylistService.favouritesId
      ? Icons.favorite
      : p.id == PlaylistService.downloadsId
          ? Icons.download_done
          : Icons.queue_music;

  Widget _studioLists(BuildContext context) {
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(
          child: ScreenHeader(title: 'Library', trailing: SettingsButton()),
        ),
        const SliverToBoxAdapter(child: OfflineBanner()),
        SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Playlists',
            trailing: TextButton.icon(
              onPressed: () => _create(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('New'),
            ),
          ),
        ),
        ValueListenableBuilder<List<Playlist>>(
          valueListenable: PlaylistService.instance.playlists,
          builder: (context, lists, _) {
            if (lists.isEmpty) {
              return const SliverToBoxAdapter(
                child: EmptyHint(text: 'No playlists yet. Tap New to create one.'),
              );
            }
            return SliverList.builder(
              itemCount: lists.length,
              itemBuilder: (context, i) {
                final p = lists[i];
                return StudioListRow(
                  title: p.title,
                  subtitle: '${p.tracks.length} songs',
                  imageUrl: p.imageUrl,
                  fallbackIcon: _playlistIcon(p),
                  last: i == lists.length - 1,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PlaylistScreen(playlistId: p.id),
                    ),
                  ),
                );
              },
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.section)),
        const SliverToBoxAdapter(
          child: SectionHeader(
            title: 'Artists',
            subtitle: 'The artists you listen to',
          ),
        ),
        ValueListenableBuilder<List<ArtistEntry>>(
          valueListenable: HistoryService.instance.artists,
          builder: (context, artists, _) {
            if (artists.isEmpty) {
              return const SliverToBoxAdapter(
                child: EmptyHint(text: 'Artists you listen to will show up here.'),
              );
            }
            return SliverList.builder(
              itemCount: artists.length,
              itemBuilder: (context, i) {
                final a = artists[i];
                return StudioListRow(
                  title: a.name,
                  subtitle: a.plays == 1 ? '1 play' : '${a.plays} plays',
                  imageUrl: a.imageUrl,
                  fallbackIcon: Icons.person,
                  last: i == artists.length - 1,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ArtistScreen(name: a.name)),
                  ),
                );
              },
            );
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.section)),
        const SectionSliver(
          title: 'Import a playlist',
          subtitle: 'From Spotify or YouTube',
          child: PlaylistImportSection(),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: context.glass ? AppSpacing.floating : 120),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.studio && !DesktopScope.isWide(context)) {
      return _studioLists(context);
    }
    return CustomScrollView(
      slivers: [
        const SliverToBoxAdapter(
          child: ScreenHeader(title: 'Library', trailing: SettingsButton()),
        ),
        const SliverToBoxAdapter(child: OfflineBanner()),
        SectionSliver(
          title: 'Playlists',
          trailing: TextButton.icon(
            onPressed: () => _create(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('New'),
          ),
          child: ValueListenableBuilder<List<Playlist>>(
            valueListenable: PlaylistService.instance.playlists,
            builder: (context, lists, _) {
              if (lists.isEmpty) {
                return const EmptyHint(text: 'No playlists yet. Tap New to create one.');
              }
              return HList(
                height: 200,
                itemCount: lists.length,
                itemBuilder: (context, i) {
                  final p = lists[i];
                  return MediaTile(
                    title: p.title,
                    subtitle: '${p.tracks.length} songs',
                    imageUrl: p.imageUrl,
                    fallbackIcon: p.id == PlaylistService.favouritesId
                        ? Icons.favorite
                        : p.id == PlaylistService.downloadsId
                            ? Icons.download_done
                            : Icons.queue_music,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlaylistScreen(playlistId: p.id),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        SectionSliver(
          title: 'Artists',
          subtitle: 'The artists you listen to',
          child: ValueListenableBuilder<List<ArtistEntry>>(
            valueListenable: HistoryService.instance.artists,
            builder: (context, artists, _) {
              if (artists.isEmpty) {
                return const EmptyHint(text: 'Artists you listen to will show up here.');
              }
              return HList(
                height: 170,
                itemCount: artists.length,
                itemBuilder: (context, i) {
                  final a = artists[i];
                  return MediaTile(
                    title: a.name,
                    subtitle: a.plays == 1 ? '1 play' : '${a.plays} plays',
                    imageUrl: a.imageUrl,
                    circular: true,
                    size: 120,
                    fallbackIcon: Icons.person,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => ArtistScreen(name: a.name)),
                    ),
                  );
                },
              );
            },
          ),
        ),
        const SectionSliver(
          title: 'Import a playlist',
          subtitle: 'From Spotify or YouTube',
          child: PlaylistImportSection(),
        ),
        SliverToBoxAdapter(
          child: SizedBox(height: context.glass ? AppSpacing.floating : 120),
        ),
      ],
    );
  }
}
