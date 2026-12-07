import 'dart:async';
import 'dart:math';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:rxdart/rxdart.dart';
import '../models/album_model.dart';
import '../models/track_model.dart';
import '../services/audio_url_resolver.dart';
import '../services/youtube_catalog.dart';

part 'search_event.dart';
part 'search_state.dart';

class SearchBloc extends Bloc<SearchEvent, SearchState> {
  static const int _firstLimit = 20;
  static const int _step = 20;
  static const int _maxLimit = 50;
  static const Duration _albumGrace = Duration(milliseconds: 900);

  SearchBloc() : super(SearchInitial()) {
    on<SearchTracks>(
      _onSearchTracks,
      transformer: (events, mapper) => events.switchMap(mapper),
    );
    on<LoadMoreResults>(_onLoadMore);
    on<AlbumsLoaded>(_onAlbumsLoaded);
    on<ClearSearch>(_onClearSearch);
  }

  Future<void> _onSearchTracks(
      SearchTracks event, Emitter<SearchState> emit) async {
    final query = event.query.trim();
    if (query.isEmpty) {
      emit(SearchInitial());
      return;
    }

    emit(SearchLoading());
    try {
      final albumsFuture = YouTubeCatalog.albums(query);
      final tracks = await YouTubeCatalog.search(query, limit: _firstLimit);
      final albums = await albumsFuture
          .then<List<AlbumInfo>?>((found) => found)
          .timeout(_albumGrace, onTimeout: () => null);
      emit(SearchSuccess(
        tracks: tracks,
        albums: albums ?? const <AlbumInfo>[],
        query: query,
        limit: _firstLimit,
        hasMore: tracks.isNotEmpty,
      ));
      if (albums == null) {
        unawaited(albumsFuture.then((found) {
          if (!isClosed && found.isNotEmpty) add(AlbumsLoaded(query, found));
        }));
      }
      var first = true;
      for (final t in tracks.where((t) => t.isPlayable).take(3)) {
        AudioUrlResolver.prefetch(t.id, ytDlpFallback: first);
        first = false;
      }
    } catch (e) {
      emit(SearchFailure(message: e.toString()));
    }
  }

  Future<void> _onLoadMore(
      LoadMoreResults event, Emitter<SearchState> emit) async {
    final current = state;
    if (current is! SearchSuccess || current.loadingMore || !current.hasMore) {
      return;
    }
    emit(current.copyWith(loadingMore: true));

    final newLimit = min(current.limit + _step, _maxLimit);
    try {
      final tracks = await YouTubeCatalog.search(current.query, limit: newLimit);
      final latest = state;
      if (latest is! SearchSuccess || latest.query != current.query) return;

      final merged = <Track>[...current.tracks];
      final seen = merged.map((t) => t.id).toSet();
      for (final t in tracks) {
        if (seen.add(t.id)) merged.add(t);
      }
      final gotNew = merged.length > current.tracks.length;
      emit(SearchSuccess(
        tracks: merged,
        albums: latest.albums,
        query: current.query,
        limit: newLimit,
        hasMore: gotNew && newLimit < _maxLimit,
      ));
    } catch (_) {
      final latest = state;
      if (latest is SearchSuccess && latest.query == current.query) {
        emit(latest.copyWith(loadingMore: false));
      }
    }
  }

  void _onAlbumsLoaded(AlbumsLoaded event, Emitter<SearchState> emit) {
    final current = state;
    if (current is! SearchSuccess || current.query != event.query) return;
    emit(current.copyWith(albums: event.albums));
  }

  void _onClearSearch(ClearSearch event, Emitter<SearchState> emit) {
    emit(SearchInitial());
  }
}
