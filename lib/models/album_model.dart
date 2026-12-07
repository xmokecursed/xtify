class AlbumInfo {
  final String id;
  final String title;
  final String artist;
  final String year;
  final String kind;
  final String imageUrl;

  const AlbumInfo({
    required this.id,
    required this.title,
    this.artist = '',
    this.year = '',
    this.kind = 'Album',
    this.imageUrl = '',
  });

  String get subtitle {
    final parts = <String>[
      if (kind.isNotEmpty) kind,
      if (artist.isNotEmpty) artist,
    ];
    return parts.join(' • ');
  }

  String get credit {
    final parts = <String>[
      if (artist.isNotEmpty) artist,
      if (year.isNotEmpty) year,
    ];
    return parts.join(' • ');
  }
}
