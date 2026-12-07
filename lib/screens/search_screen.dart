import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:xtify_app/bloc/search_bloc.dart';
import 'package:xtify_app/desktop/app_nav.dart';
import 'package:xtify_app/desktop/desktop_scope.dart';
import 'package:xtify_app/models/album_model.dart';
import 'package:xtify_app/models/playlist_model.dart';
import 'package:xtify_app/screens/album_screen.dart';
import 'package:xtify_app/screens/playlist_screen.dart';
import 'package:xtify_app/services/playlist_service.dart';
import 'package:xtify_app/services/search_history_service.dart';
import 'package:xtify_app/theme/app_theme.dart';
import 'package:xtify_app/widgets/layout.dart';
import 'package:xtify_app/widgets/media_tile.dart';
import 'package:xtify_app/widgets/offline_banner.dart';
import 'package:xtify_app/widgets/studio.dart';
import 'package:xtify_app/widgets/track_row.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _controller = AppNav.instance.searchController;
  final FocusNode _focus = AppNav.instance.searchFocus;

  @override
  Widget build(BuildContext context) {
    final wide = DesktopScope.isWide(context);
    return BlocProvider.value(
      value: context.read<SearchBloc>(),
      child: BlocBuilder<SearchBloc, SearchState>(
        builder: (context, state) {
          return CustomScrollView(
            slivers: [
              if (!wide)
                const SliverToBoxAdapter(child: ScreenHeader(title: 'Search')),
              const SliverToBoxAdapter(child: OfflineBanner()),
              if (wide)
                const SliverToBoxAdapter(child: SizedBox(height: 12))
              else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screen, 0, AppSpacing.screen, 16),
                    child: SearchBarWidget(
                      controller: _controller,
                      focusNode: _focus,
                      onSubmitted: (query) {
                        SearchHistoryService.instance.add(query);
                        context.read<SearchBloc>().add(SearchTracks(query));
                      },
                      onSearchCleared: () {
                        context.read<SearchBloc>().add(const ClearSearch());
                      },
                    ),
                  ),
                ),
              if (state is SearchLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(48),
                      child: CircularProgressIndicator(semanticsLabel: 'Searching'),
                    ),
                  ),
                )
              else if (state is SearchFailure)
                SliverToBoxAdapter(
                  child: _SearchFailed(onRetry: () {
                    final query = _controller.text.trim();
                    if (query.isEmpty) return;
                    context.read<SearchBloc>().add(SearchTracks(query));
                  }),
                )
              else if (state is SearchSuccess) ...[
                if (PlaylistService.instance.search(state.query).isNotEmpty ||
                    state.albums.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _ResultShelves(
                      query: state.query,
                      albums: state.albums,
                      songsHeader: state.tracks.isNotEmpty || state.albums.isEmpty,
                    ),
                  ),
                if (state.tracks.isEmpty && state.albums.isEmpty)
                  const SliverToBoxAdapter(child: EmptyHint(text: 'No songs found'))
                else if (state.tracks.isNotEmpty)
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) =>
                          TrackRow(track: state.tracks[index], searchedFor: state.query),
                      childCount: state.tracks.length,
                    ),
                  ),
                SliverToBoxAdapter(child: _LoadMoreFooter(state: state)),
              ]
              else
                SliverToBoxAdapter(
                  child: _RecentSearches(onPick: (q) {
                    _controller.text = q;
                    _focus.unfocus();
                    SearchHistoryService.instance.add(q);
                    context.read<SearchBloc>().add(SearchTracks(q));
                  }),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SearchFailed extends StatelessWidget {
  final VoidCallback onRetry;
  const _SearchFailed({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen, vertical: 40),
      child: Column(
        children: [
          Semantics(
            liveRegion: true,
            child: const Column(
              children: [
                Icon(Icons.error_outline, color: AppColors.textSecondary, size: 44),
                SizedBox(height: 14),
                Text(
                  'Search failed',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 6),
                Text(
                  'Check your connection and try again.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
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

class _LoadMoreFooter extends StatelessWidget {
  final SearchSuccess state;
  const _LoadMoreFooter({required this.state});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screen,
        16,
        AppSpacing.screen,
        context.glass ? AppSpacing.floating : 140,
      ),
      child: Center(
        child: state.loadingMore
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white54,
                  semanticsLabel: 'Loading more songs',
                ),
              )
            : state.hasMore && state.tracks.isNotEmpty
                ? OutlinedButton(
                    onPressed: () =>
                        context.read<SearchBloc>().add(const LoadMoreResults()),
                    child: const Text('Load more'),
                  )
                : const SizedBox.shrink(),
      ),
    );
  }
}

class _ResultShelves extends StatelessWidget {
  final String query;
  final List<AlbumInfo> albums;
  final bool songsHeader;

  const _ResultShelves({
    required this.query,
    required this.albums,
    required this.songsHeader,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Playlist>>(
      valueListenable: PlaylistService.instance.playlists,
      builder: (context, _, _) {
        final matches = PlaylistService.instance.search(query);
        if (matches.isEmpty && albums.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.section),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (matches.isNotEmpty) ...[
                const SectionHeader(title: 'Playlists'),
                HList(
                  height: 200,
                  itemCount: matches.length,
                  itemBuilder: (context, i) {
                    final p = matches[i];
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
                ),
                const SizedBox(height: AppSpacing.section),
              ],
              if (albums.isNotEmpty) ...[
                const SectionHeader(title: 'Albums'),
                HList(
                  height: 200,
                  itemCount: albums.length,
                  itemBuilder: (context, i) {
                    final a = albums[i];
                    return MediaTile(
                      title: a.title,
                      subtitle: a.subtitle,
                      imageUrl: a.imageUrl,
                      fallbackIcon: Icons.album_outlined,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => AlbumScreen(album: a),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.section),
              ],
              if (songsHeader) const SectionHeader(title: 'Songs'),
            ],
          ),
        );
      },
    );
  }
}

class SearchBarWidget extends StatefulWidget {
  final void Function(String) onSubmitted;
  final void Function()? onSearchCleared;

  final TextEditingController controller;
  final FocusNode focusNode;

  const SearchBarWidget({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onSubmitted,
    this.onSearchCleared,
  });

  @override
  State<SearchBarWidget> createState() => _SearchBarWidgetState();
}

class _SearchBarWidgetState extends State<SearchBarWidget> {
  TextEditingController get _controller => widget.controller;
  FocusNode get _focus => widget.focusNode;

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
    _focus.addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onChanged);
    _focus.removeListener(_onChanged);
    super.dispose();
  }

  void _submit(String value) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty) widget.onSubmitted(trimmed);
    _focus.unfocus();
  }

  void _clear() {
    _controller.clear();
    widget.onSearchCleared?.call();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    final glass = context.glass;
    return AnimatedContainer(
      duration: AppMotion.fast,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(context.rounded(glass ? 28 : 16)),
        color: glass
            ? Colors.white.withValues(alpha: _focus.hasFocus ? 0.12 : 0.07)
            : (studio ? StudioColors.raised : AppColors.card),
        border: Border.all(
          color: _focus.hasFocus
              ? context.accent.text.withValues(alpha: 0.5)
              : (studio ? Colors.transparent : AppColors.hairline),
        ),
      ),
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        onSubmitted: _submit,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search for songs, albums or artists',
          hintStyle: const TextStyle(color: AppColors.textSecondary),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          prefixIcon: Icon(
            Icons.search_rounded,
            size: studio ? 20 : 24,
            color: AppColors.textSecondary,
          ),
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: Icon(
                    Icons.close_rounded,
                    size: studio ? 20 : 24,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: _clear,
                ),
          contentPadding: EdgeInsets.symmetric(
            horizontal: studio ? 12 : 16,
            vertical: studio ? 14 : 16,
          ),
        ),
        style: TextStyle(color: Colors.white, fontSize: studio ? 15 : 16),
      ),
    );
  }
}

class _RecentSearches extends StatelessWidget {
  final void Function(String) onPick;
  const _RecentSearches({required this.onPick});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: SearchHistoryService.instance.queries,
      builder: (context, list, _) {
        if (list.isEmpty) return const EmptyHint(text: 'Search for songs, albums and artists.');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: 'Recent searches',
              trailing: TextButton(
                onPressed: SearchHistoryService.instance.clear,
                child: const Text('Clear all'),
              ),
            ),
            for (final q in list)
              if (context.studio)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
                      leading: const Icon(Icons.history, color: AppColors.textSecondary),
                      title: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                        tooltip: 'Remove $q from recent searches',
                        icon: const Icon(Icons.close,
                            size: 20, color: AppColors.textSecondary),
                        onPressed: () => SearchHistoryService.instance.remove(q),
                      ),
                      onTap: () => onPick(q),
                    ),
                    const StudioSeparator(indent: AppSpacing.screen + 56),
                  ],
                )
              else
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen),
                  leading: const Icon(Icons.history, color: AppColors.textSecondary),
                  title: Text(q, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: IconButton(
                    tooltip: 'Remove $q from recent searches',
                    icon: const Icon(Icons.close, size: 20, color: AppColors.textSecondary),
                    onPressed: () => SearchHistoryService.instance.remove(q),
                  ),
                  onTap: () => onPick(q),
                ),
            SizedBox(height: context.glass ? AppSpacing.floating : 140),
          ],
        );
      },
    );
  }
}
