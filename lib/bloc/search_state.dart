part of 'search_bloc.dart';

abstract class SearchState extends Equatable {
  const SearchState();

  @override
  List<Object> get props => [];
}

class SearchInitial extends SearchState {}

class SearchLoading extends SearchState {}

class SearchSuccess extends SearchState {
  final List<Track> tracks;
  final List<AlbumInfo> albums;
  final String query;
  final int limit;
  final bool hasMore;
  final bool loadingMore;

  const SearchSuccess({
    required this.tracks,
    required this.query,
    required this.limit,
    required this.hasMore,
    this.albums = const <AlbumInfo>[],
    this.loadingMore = false,
  });

  SearchSuccess copyWith({bool? loadingMore, List<AlbumInfo>? albums}) =>
      SearchSuccess(
        tracks: tracks,
        albums: albums ?? this.albums,
        query: query,
        limit: limit,
        hasMore: hasMore,
        loadingMore: loadingMore ?? this.loadingMore,
      );

  @override
  List<Object> get props => [tracks, albums, query, limit, hasMore, loadingMore];
}

class SearchFailure extends SearchState {
  final String message;

  const SearchFailure({required this.message});

  @override
  List<Object> get props => [message];
}
