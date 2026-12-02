import 'dart:math' as math;

// The arithmetic of the taste engine. Nothing in this file reads the clock,
// the disk or the network, so every function can be tried with plain numbers.
// test/taste_math_test.dart checks it against a reference model that every
// number below was tuned with, step by step.
//
// The idea: every song and every artist has two piles of points, one for what
// you did that says "more of this" (listened, finished, played again, liked,
// downloaded, put in a playlist) and one for what says "less of this" (skipped
// it, sent it away, said not interested). Both piles fade with time, so what
// you listened to last week counts more than what you listened to last year.
// The two piles become one number between -1 and 1, the affinity.

// What the person did with a song.
enum TasteEvent { listen, finish, replay, skip, reject }

// Who started the song. A song you picked yourself says more about your taste
// than one the auto queue picked, and skipping a song you picked yourself says
// less than skipping one the auto queue picked.
enum TasteSource { chosen, auto, queue, context }

// One artist of a song. Main artists have a share of 1, featured ones less.
class Credit {
  final String key;
  final double share;
  final String name;

  const Credit(this.key, this.share, [this.name = '']);
}

class TasteMath {
  TasteMath._();

  static const int dayMs = 86400000;

  // Half lives in days: what was played a month or two ago counts half as much
  // as what was played today, so the engine follows a taste that changes. A
  // song that is liked, downloaded or in a playlist does not fade at all, that
  // is read live (see TasteState). Tuned on simulated listeners whose taste
  // drifts, binges and stays the same: 45 and 30 days were the best for all
  // three, 90 and 60 days were far worse when the taste drifts.
  static const double halfSongPos = 30.0;
  static const double halfSongNeg = 30.0;
  static const double halfArtistPos = 45.0;
  static const double halfArtistNeg = 45.0;

  // How much evidence it takes before the points mean much. With no points at
  // all the affinity is just the prior.
  static const double kappaSong = 2.0;
  static const double kappaArtist = 3.0;

  // How much one point of "less" weighs against one point of "more".
  static const double gamma = 1.0;

  // How much of its artist's affinity a song with no history of its own gets.
  static const double artistPrior = 0.6;

  // What a hide (not interested) is worth.
  static const double hideSong = 3.0;
  static const double hideArtist = 2.0;

  // Things that are read live from favourites, downloads and playlists.
  static const double likeSong = 4.0;
  static const double likeArtist = 2.0;
  static const double downloadSong = 3.0;
  static const double downloadArtist = 1.5;
  static const double playlistSong = 1.5;
  static const double playlistArtist = 0.8;
  static const int playlistCap = 2;

  // Listening.
  static const int listenMs = 30000;
  static const double finishShare = 0.85;
  static const double skipFloor = 0.4;

  // The auto queue.
  static const double boostPositive = 1.8;
  static const double boostNegative = 4.0;
  static const double excludeBelow = -0.55;
  static const double skipBlock = 0.5;

  // Recommendations.
  static const int seedCount = 24;
  static const int fetchPerRefresh = 6;
  static const double freshDays = 14.0;
  static const double staleDays = 60.0;
  static const double seedMin = 0.25;
  static const int seedPerArtist = 2;
  static const double rankScale = 8.0;
  static const double consensus = 0.35;
  static const double hubPower = 0.25;
  static const int minArtistSupport = 2;
  static const double ignoreDecayArtist = 0.9;
  static const double ignoreDecaySong = 0.8;
  static const int artistsShown = 12;
  static const int songsShown = 20;
  static const int songsPerArtist = 2;
  static const double reasonDecay = 0.8;
  static const double artistInSong = 0.5;

  static double songPointsOf(TasteEvent e) => switch (e) {
        TasteEvent.listen => 1.0,
        TasteEvent.finish => 0.8,
        TasteEvent.replay => 0.8,
        TasteEvent.skip => 1.0,
        TasteEvent.reject => 1.0,
      };

  static double artistPointsOf(TasteEvent e) => switch (e) {
        TasteEvent.listen => 0.6,
        TasteEvent.finish => 0.4,
        TasteEvent.replay => 0.4,
        TasteEvent.skip => 0.5,
        TasteEvent.reject => 0.4,
      };

  static bool isPositive(TasteEvent e) =>
      e == TasteEvent.listen || e == TasteEvent.finish || e == TasteEvent.replay;

  static double positiveMult(TasteSource s) => switch (s) {
        TasteSource.chosen => 1.2,
        TasteSource.auto => 0.9,
        TasteSource.queue => 1.0,
        TasteSource.context => 0.8,
      };

  static double negativeMult(TasteSource s) => switch (s) {
        TasteSource.auto => 1.0,
        TasteSource.queue => 0.7,
        TasteSource.chosen => 0.6,
        TasteSource.context => 0.4,
      };

  // [mass] points that were last brought up to date at [lastMs] are worth this
  // much at [nowMs].
  static double decayed(double mass, int lastMs, int nowMs, double halfLifeDays) {
    if (mass <= 0) return 0.0;
    final dt = nowMs - lastMs;
    if (dt <= 0) return mass;
    return mass * math.pow(0.5, dt / (halfLifeDays * dayMs)).toDouble();
  }

  // Many songs by one artist say less than the first few do: the totals of an
  // artist grow with the logarithm of the number of songs, so a playlist of
  // two hundred songs cannot outweigh everything else.
  static double sat(int n) => n <= 0 ? 0.0 : 1.0 + math.log(n);

  // Between -1 and 1. [prior] is what is assumed before any points exist.
  static double affinity(double p, double n, double kappa, {double prior = 0.0}) {
    return (p - gamma * n + kappa * prior) / (p + n + kappa);
  }

  static double pickWeight(double aff) {
    if (aff >= 0) return math.exp(boostPositive * aff);
    return math.exp(-boostNegative * (-aff));
  }

  static bool excluded(double aff, double skipPoints) =>
      aff < excludeBelow || skipPoints >= skipBlock;

  // [u] is a number from 0 up to (not including) 1. Chooses an index with a
  // chance that follows its weight. -1 when nothing has any weight.
  static int pickIndex(List<double> weights, double u) {
    var total = 0.0;
    for (final w in weights) {
      if (w > 0) total += w;
    }
    if (total <= 0) return -1;
    final x = u * total;
    var acc = 0.0;
    var last = -1;
    for (var i = 0; i < weights.length; i++) {
      final w = weights[i];
      if (w <= 0) continue;
      acc += w;
      last = i;
      if (x < acc) return i;
    }
    return last;
  }

  // How long a song has to be listened to before it counts as listened to.
  static int listenThresholdMs(int durationMs) {
    if (durationMs <= 0) return listenMs;
    return math.min(listenMs, durationMs ~/ 2);
  }

  // A skip a second after the start says "no" clearly. A skip just before the
  // song would have counted as listened to says it much less.
  static double skipWeight(int listenedMs, int durationMs) {
    final th = listenThresholdMs(durationMs);
    final f = th > 0 ? math.min(math.max(listenedMs / th, 0.0), 1.0) : 1.0;
    return 1.0 - (1.0 - skipFloor) * f;
  }
}

double _num(Object? v) => v is num && v.isFinite ? math.max(0.0, v.toDouble()) : 0.0;

int _int(Object? v) => v is num && v.isFinite ? v.toInt() : 0;

String _text(Object? v) => v is String ? v : '';

double _round4(double v) => (v * 10000).round() / 10000;

// The points of one song or one artist. [p] and [n] are what they were worth
// at [t]; reading them later applies the fading.
class TasteEntry {
  double p;
  double n;
  int t;
  int plays;
  int skips;
  int last;
  String name;
  String artist;

  TasteEntry({
    this.p = 0.0,
    this.n = 0.0,
    this.t = 0,
    this.plays = 0,
    this.skips = 0,
    this.last = 0,
    this.name = '',
    this.artist = '',
  });

  double readP(int now, double halfLifeDays) =>
      TasteMath.decayed(p, t, now, halfLifeDays);

  double readN(int now, double halfLifeDays) =>
      TasteMath.decayed(n, t, now, halfLifeDays);

  void add(int now, double dp, double dn, double halfPos, double halfNeg) {
    final cp = readP(now, halfPos);
    final cn = readN(now, halfNeg);
    p = cp + dp;
    n = cn + dn;
    t = now;
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'p': _round4(p),
        'n': _round4(n),
        't': t,
        'c': plays,
        'k': skips,
        'l': last,
        if (name.isNotEmpty) 'nm': name,
        if (artist.isNotEmpty) 'ar': artist,
      };

  static TasteEntry? fromJson(Map<dynamic, dynamic> m) {
    final t = _int(m['t']);
    if (t < 0) return null;
    return TasteEntry(
      p: _num(m['p']),
      n: _num(m['n']),
      t: t,
      plays: _int(m['c']),
      skips: _int(m['k']),
      last: _int(m['l']),
      name: _text(m['nm']),
      artist: _text(m['ar']),
    );
  }
}

// A song or an artist the person said they are not interested in.
class HiddenItem {
  final bool artist;
  final int at;
  final String label;

  const HiddenItem(this.artist, this.at, this.label);

  List<Object> toJson() => <Object>[artist ? 'a' : 's', at, label];

  static HiddenItem? fromJson(Object? v) {
    if (v is! List || v.length < 2) return null;
    final kind = v[0];
    if (kind != 'a' && kind != 's') return null;
    return HiddenItem(kind == 'a', _int(v[1]), v.length > 2 ? _text(v[2]) : '');
  }
}

// What the engine remembers: the points of the songs and artists that were
// listened to, skipped or hidden. Favourites, downloads and playlists are not
// in here, they are read live (see TasteState).
class TasteProfile {
  static const int version = 1;

  final Map<String, TasteEntry> songs = <String, TasteEntry>{};
  final Map<String, TasteEntry> artists = <String, TasteEntry>{};
  final Map<String, HiddenItem> hidden = <String, HiddenItem>{};
  int firstMs = 0;
  bool seeded = false;

  // Fields of the saved profile that this version does not know. They are
  // written back as they were, so a newer version finds them again.
  Map<String, Object?> extra = <String, Object?>{};

  bool get isEmpty => songs.isEmpty && artists.isEmpty && hidden.isEmpty;

  TasteEntry _song(String key, String title, String artist) {
    final e = songs.putIfAbsent(key, () => TasteEntry(name: title, artist: artist));
    if (e.name.isEmpty && title.isNotEmpty) e.name = title;
    if (e.artist.isEmpty && artist.isNotEmpty) e.artist = artist;
    return e;
  }

  TasteEntry _artist(String key, String name) {
    final e = artists.putIfAbsent(key, () => TasteEntry(name: name));
    if (e.name.isEmpty && name.isNotEmpty) e.name = name;
    return e;
  }

  // [weight] is the skip weight for a skip and 1 for everything else.
  void record(
    TasteEvent kind,
    String song,
    List<Credit> credits,
    int now, {
    TasteSource source = TasteSource.chosen,
    double weight = 1.0,
    String title = '',
    String artistText = '',
  }) {
    if (firstMs == 0) firstMs = now;
    final positive = TasteMath.isPositive(kind);
    final mult =
        positive ? TasteMath.positiveMult(source) : TasteMath.negativeMult(source);
    final dSong = TasteMath.songPointsOf(kind) * mult * weight;
    final dArtist = TasteMath.artistPointsOf(kind) * mult * weight;
    final s = _song(song, title, artistText);
    if (positive) {
      s.add(now, dSong, 0.0, TasteMath.halfSongPos, TasteMath.halfSongNeg);
      if (kind == TasteEvent.listen) s.plays++;
    } else {
      s.add(now, 0.0, dSong, TasteMath.halfSongPos, TasteMath.halfSongNeg);
      s.skips++;
    }
    s.last = now;
    for (final c in credits) {
      if (c.key.isEmpty) continue;
      final a = _artist(c.key, c.name);
      if (positive) {
        a.add(now, dArtist * c.share, 0.0, TasteMath.halfArtistPos,
            TasteMath.halfArtistNeg);
        if (kind == TasteEvent.listen) a.plays++;
      } else {
        a.add(now, 0.0, dArtist * c.share, TasteMath.halfArtistPos,
            TasteMath.halfArtistNeg);
        a.skips++;
      }
      a.last = now;
    }
  }

  void hideSong(String key, int now, {String title = '', String artistText = ''}) {
    if (firstMs == 0) firstMs = now;
    hidden[key] = HiddenItem(false, now, title);
    final s = _song(key, title, artistText);
    s.add(now, 0.0, TasteMath.hideSong, TasteMath.halfSongPos, TasteMath.halfSongNeg);
    s.last = now;
  }

  void hideArtist(String key, int now, {String name = ''}) {
    if (firstMs == 0) firstMs = now;
    hidden[key] = HiddenItem(true, now, name);
    final a = _artist(key, name);
    a.add(now, 0.0, TasteMath.hideArtist, TasteMath.halfArtistPos,
        TasteMath.halfArtistNeg);
    a.last = now;
  }

  // Takes a hide back. The points the hide added are taken away again (what is
  // left of them after the fading), so the song or artist is where it was.
  void unhide(String key, int now) {
    final h = hidden.remove(key);
    if (h == null) return;
    final e = h.artist ? artists[key] : songs[key];
    if (e == null) return;
    final halfPos = h.artist ? TasteMath.halfArtistPos : TasteMath.halfSongPos;
    final halfNeg = h.artist ? TasteMath.halfArtistNeg : TasteMath.halfSongNeg;
    final amount = h.artist ? TasteMath.hideArtist : TasteMath.hideSong;
    final age = now - h.at > 0 ? now - h.at : 0;
    final left = amount * math.pow(0.5, age / (halfNeg * TasteMath.dayMs)).toDouble();
    final pos = e.readP(now, halfPos);
    final neg = math.max(0.0, e.readN(now, halfNeg) - left);
    e.p = pos;
    e.n = neg;
    e.t = now;
  }

  // The first time, what the history already knows is taken over so that the
  // engine does not start from nothing. [plays] is the number of plays of an
  // artist, [lastMs] when it was last played.
  void seedArtist(String key, String name, int plays, int lastMs, int now) {
    if (key.isEmpty || plays <= 0 || artists.containsKey(key)) return;
    final at = lastMs > 0 && lastMs <= now ? lastMs : now;
    final e = _artist(key, name);
    final points = TasteMath.artistPointsOf(TasteEvent.listen) *
        TasteMath.positiveMult(TasteSource.chosen) *
        TasteMath.sat(plays);
    e.add(at, points, 0.0, TasteMath.halfArtistPos, TasteMath.halfArtistNeg);
    e.plays = plays;
    e.last = at;
    if (firstMs == 0 || at < firstMs) firstMs = at;
  }

  void seedSong(String key, String title, String artistText, int at) {
    if (key.isEmpty || songs.containsKey(key)) return;
    final e = _song(key, title, artistText);
    e.add(
      at,
      TasteMath.songPointsOf(TasteEvent.listen) *
          TasteMath.positiveMult(TasteSource.chosen),
      0.0,
      TasteMath.halfSongPos,
      TasteMath.halfSongNeg,
    );
    e.plays = 1;
    e.last = at;
  }

  // -- reading ---------------------------------------------------------------

  (double, double) artistPoints(String key, int now, TasteState state) {
    final e = artists[key];
    var p = 0.0;
    var n = 0.0;
    if (e != null) {
      p = e.readP(now, TasteMath.halfArtistPos);
      n = e.readN(now, TasteMath.halfArtistNeg);
    }
    p += state.artistPoints(key);
    return (p, n);
  }

  bool isArtistHidden(String key) => hidden[key]?.artist ?? false;

  bool isSongHidden(String key) {
    final h = hidden[key];
    return h != null && !h.artist;
  }

  double artistAff(String key, int now, TasteState state) {
    if (isArtistHidden(key)) return -1.0;
    final (p, n) = artistPoints(key, now, state);
    return TasteMath.affinity(p, n, TasteMath.kappaArtist);
  }

  (double, double) songPoints(String key, int now, TasteState state) {
    final e = songs[key];
    var p = 0.0;
    var n = 0.0;
    if (e != null) {
      p = e.readP(now, TasteMath.halfSongPos);
      n = e.readN(now, TasteMath.halfSongNeg);
    }
    p += state.songPoints(key);
    return (p, n);
  }

  // A song with little history of its own is judged by its artists: main
  // artists count in full, featured ones by their share.
  double songAff(String key, List<Credit> credits, int now, TasteState state) {
    if (isSongHidden(key)) return -1.0;
    for (final c in credits) {
      // A hidden main artist hides all of their songs.
      if (c.share >= 1.0 && isArtistHidden(c.key)) return -1.0;
    }
    final (p, n) = songPoints(key, now, state);
    var prior = 0.0;
    var total = 0.0;
    for (final c in credits) {
      prior += c.share * artistAff(c.key, now, state);
      total += c.share;
    }
    prior = total > 0 ? prior / total : 0.0;
    return TasteMath.affinity(p, n, TasteMath.kappaSong,
        prior: prior * TasteMath.artistPrior);
  }

  bool knownSong(String key, TasteState state) =>
      songs.containsKey(key) || state.songPoints(key) > 0;

  bool knownArtist(String key, TasteState state) {
    final e = artists[key];
    return (e != null && (e.plays > 0 || e.skips > 0)) ||
        state.artistPoints(key) > 0 ||
        hidden.containsKey(key);
  }

  // Entries whose points faded to almost nothing say nothing any more. They go
  // first, and only when a list gets long. If it is still too long, the ones
  // with the fewest points go next. Songs and artists that were hidden stay.
  void compact(int now, {int maxSongs = 2500, int maxArtists = 1200}) {
    _trim(songs, maxSongs, now, TasteMath.halfSongPos, TasteMath.halfSongNeg);
    _trim(artists, maxArtists, now, TasteMath.halfArtistPos, TasteMath.halfArtistNeg);
  }

  void _trim(Map<String, TasteEntry> map, int max, int now, double halfPos, double halfNeg) {
    if (map.length <= max) return;
    double total(TasteEntry e) => e.readP(now, halfPos) + e.readN(now, halfNeg);
    map.removeWhere((k, e) => !hidden.containsKey(k) && total(e) < 0.02);
    if (map.length <= max) return;
    final order = map.entries.where((e) => !hidden.containsKey(e.key)).toList()
      ..sort((a, b) => total(a.value).compareTo(total(b.value)));
    var drop = map.length - max;
    for (final e in order) {
      if (drop <= 0) break;
      map.remove(e.key);
      drop--;
    }
  }

  // -- saving ------------------------------------------------------------------

  Map<String, Object?> toJson() => <String, Object?>{
        ...extra,
        'v': version,
        'first': firstMs,
        'seeded': seeded,
        'songs': <String, Object?>{
          for (final e in songs.entries) e.key: e.value.toJson(),
        },
        'artists': <String, Object?>{
          for (final e in artists.entries) e.key: e.value.toJson(),
        },
        'hidden': <String, Object?>{
          for (final e in hidden.entries) e.key: e.value.toJson(),
        },
      };

  static const Set<String> _known = <String>{
    'v', 'first', 'seeded', 'songs', 'artists', 'hidden',
  };

  // The version a saved profile says it has, or null when it says none.
  static int? versionOf(Object? decoded) {
    if (decoded is! Map) return null;
    final v = decoded['v'];
    return v is int ? v : null;
  }

  static TasteProfile? fromJson(Object? decoded) {
    if (decoded is! Map || versionOf(decoded) != version) return null;
    final out = TasteProfile();
    out.firstMs = _int(decoded['first']);
    out.seeded = decoded['seeded'] == true;
    out.songs.addAll(_readEntries(decoded['songs']));
    out.artists.addAll(_readEntries(decoded['artists']));
    final raw = decoded['hidden'];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (k is! String) return;
        final h = HiddenItem.fromJson(v);
        if (h != null) out.hidden[k] = h;
      });
    }
    decoded.forEach((k, v) {
      if (k is String && !_known.contains(k)) out.extra[k] = v;
    });
    return out;
  }

  static Map<String, TasteEntry> _readEntries(Object? raw) {
    final out = <String, TasteEntry>{};
    if (raw is! Map) return out;
    raw.forEach((k, v) {
      if (k is! String || v is! Map) return;
      final e = TasteEntry.fromJson(v);
      if (e != null) out[k] = e;
    });
    return out;
  }
}

// Favourites, downloads and playlists are read live instead of being counted
// once, so taking a song out of Favourites takes its points away again, and a
// library that existed before this version counts at once.
class TasteState {
  final Set<String> liked = <String>{};
  final Set<String> downloaded = <String>{};
  final Map<String, int> inPlaylists = <String, int>{};

  // The main artists of each song, for the totals of an artist.
  final Map<String, List<String>> songArtists = <String, List<String>>{};

  Map<String, double>? _songs;
  Map<String, double>? _artists;

  void invalidate() {
    _songs = null;
    _artists = null;
  }

  void clear() {
    liked.clear();
    downloaded.clear();
    inPlaylists.clear();
    invalidate();
  }

  double songPoints(String key) {
    if (_songs == null) _build();
    return _songs![key] ?? 0.0;
  }

  double artistPoints(String key) {
    if (_artists == null) _build();
    return _artists![key] ?? 0.0;
  }

  // Every artist key that has points from the library.
  Iterable<String> get artistKeys {
    if (_artists == null) _build();
    return _artists!.keys;
  }

  void _build() {
    final sp = <String, double>{};
    final nLike = <String, int>{};
    final nDownload = <String, int>{};
    final nPlaylist = <String, int>{};
    final keys = <String>{...liked, ...downloaded, ...inPlaylists.keys};
    for (final k in keys) {
      var v = 0.0;
      final arts = songArtists[k] ?? const <String>[];
      if (liked.contains(k)) {
        v += TasteMath.likeSong;
        for (final a in arts) {
          nLike[a] = (nLike[a] ?? 0) + 1;
        }
      }
      if (downloaded.contains(k)) {
        v += TasteMath.downloadSong;
        for (final a in arts) {
          nDownload[a] = (nDownload[a] ?? 0) + 1;
        }
      }
      final c = math.min(inPlaylists[k] ?? 0, TasteMath.playlistCap);
      if (c > 0) {
        v += TasteMath.playlistSong * c;
        for (final a in arts) {
          nPlaylist[a] = (nPlaylist[a] ?? 0) + 1;
        }
      }
      sp[k] = v;
    }
    final ap = <String, double>{};
    final all = <String>{...nLike.keys, ...nDownload.keys, ...nPlaylist.keys};
    for (final a in all) {
      ap[a] = TasteMath.likeArtist * TasteMath.sat(nLike[a] ?? 0) +
          TasteMath.downloadArtist * TasteMath.sat(nDownload[a] ?? 0) +
          TasteMath.playlistArtist * TasteMath.sat(nPlaylist[a] ?? 0);
    }
    _songs = sp;
    _artists = ap;
  }
}

// -- recommendations -----------------------------------------------------------

// A song that the engine uses to find others, and how much it is liked.
class Seed {
  final String key;
  final double aff;

  const Seed(this.key, this.aff);
}

// One song of a list of similar songs.
class RelatedItem {
  final String song;
  final List<Credit> artists;

  const RelatedItem(this.song, this.artists);
}

// The songs YouTube Music lists as similar to a seed song, best first.
class RelatedList {
  final String seed;
  final List<RelatedItem> items;

  const RelatedList(this.seed, this.items);
}

class ShelfEntry {
  final String key;
  final double score;

  // The artists of the seed songs that led here, best first.
  final List<String> reasons;

  const ShelfEntry(this.key, this.score, this.reasons);
}

class Shelves {
  final List<ShelfEntry> artists;
  final List<ShelfEntry> songs;

  // What follows on the shelf when one of the items is taken away.
  final List<ShelfEntry> reserveArtists;
  final List<ShelfEntry> reserveSongs;

  // How much each song of the lists scored, for ordering the songs of an artist.
  final Map<String, double> songScores;

  const Shelves(
    this.artists,
    this.songs,
    this.reserveArtists,
    this.reserveSongs,
    this.songScores,
  );
}

class _Cand {
  final String key;
  final String main;
  final double score;
  final List<String> reasons;

  const _Cand(this.key, this.main, this.score, this.reasons);

  String get top => reasons.isEmpty ? '' : reasons.first;
}

class TasteRanking {
  TasteRanking._();

  static int _byScore(_Cand a, _Cand b) {
    final c = b.score.compareTo(a.score);
    return c != 0 ? c : a.key.compareTo(b.key);
  }

  // The best two reasons: the artists of the seeds that gave the most.
  static List<String> _reasons(Map<String, double> table) {
    final items = <MapEntry<String, double>>[
      for (final e in table.entries)
        if (e.key.isNotEmpty) e,
    ]..sort((a, b) {
        final c = b.value.compareTo(a.value);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    return <String>[for (final e in items.take(2)) e.key];
  }

  // The songs the engine asks YouTube Music about: the ones that are liked the
  // most, never more than a few by one artist so one favourite artist does not
  // use them all.
  static List<Seed> chooseSeeds({
    required TasteProfile profile,
    required TasteState state,
    required int now,
    required Map<String, List<Credit>> songArtists,
    bool Function(String key)? playable,
  }) {
    final keys = <String>{
      ...profile.songs.keys,
      ...state.liked,
      ...state.downloaded,
      ...state.inPlaylists.keys,
    };
    final scored = <Seed>[];
    for (final k in keys) {
      if (playable != null && !playable(k)) continue;
      final s = profile.songAff(k, songArtists[k] ?? const <Credit>[], now, state);
      if (s >= TasteMath.seedMin) scored.add(Seed(k, s));
    }
    scored.sort((a, b) {
      final c = b.aff.compareTo(a.aff);
      return c != 0 ? c : a.key.compareTo(b.key);
    });
    final out = <Seed>[];
    final perArtist = <String, int>{};
    for (final s in scored) {
      final list = songArtists[s.key];
      final main = (list == null || list.isEmpty) ? '' : list.first.key;
      if ((perArtist[main] ?? 0) >= TasteMath.seedPerArtist) continue;
      perArtist[main] = (perArtist[main] ?? 0) + 1;
      out.add(s);
      if (out.length >= TasteMath.seedCount) break;
    }
    return out;
  }

  // Builds the "artists you may like" and "songs you may like" lists.
  //
  // Every seed song has a list of similar songs. A song or an artist that is
  // in the list of a seed scores the liking of the seed, times a weight that
  // falls with its place in the list. One that shows up for several seeds
  // scores for each of them and gets a bonus on top (agreement of several
  // favourites is the best sign there is). An artist that shows up in many
  // lists of all kinds is generic and is held back a little. What was shown
  // before and not touched is held back more each time. Last, the lists are
  // spread out so that they are not all "because of" the same artist.
  static Shelves buildShelves({
    required TasteProfile profile,
    required TasteState state,
    required int now,
    required List<Seed> seeds,
    required Map<String, RelatedList> related,
    required Map<String, List<Credit>> songArtists,
    Map<String, int> ignored = const <String, int>{},
  }) {
    final df = <String, int>{};
    for (final rel in related.values) {
      final seen = <String>{};
      for (final item in rel.items) {
        if (item.artists.isEmpty) continue;
        final ak = item.artists.first.key;
        if (seen.add(ak)) df[ak] = (df[ak] ?? 0) + 1;
      }
    }

    final aScore = <String, double>{};
    final aSeeds = <String, Set<String>>{};
    final aSongs = <String, Set<String>>{};
    final aReason = <String, Map<String, double>>{};
    final sScore = <String, double>{};
    final sReason = <String, Map<String, double>>{};

    for (final seed in seeds) {
      final rel = related[seed.key];
      if (rel == null || rel.items.isEmpty) continue;
      final seedCredits = songArtists[seed.key];
      final seedMain =
          (seedCredits == null || seedCredits.isEmpty) ? '' : seedCredits.first.key;
      var mass = 0.0;
      for (var r = 0; r < rel.items.length; r++) {
        mass += 1.0 / (1.0 + r / TasteMath.rankScale);
      }
      for (var r = 0; r < rel.items.length; r++) {
        final item = rel.items[r];
        final w = seed.aff * (1.0 / (1.0 + r / TasteMath.rankScale)) / mass;
        sScore[item.song] = (sScore[item.song] ?? 0.0) + w;
        final sr = sReason.putIfAbsent(item.song, () => <String, double>{});
        sr[seedMain] = (sr[seedMain] ?? 0.0) + w;
        for (final c in item.artists) {
          aScore[c.key] = (aScore[c.key] ?? 0.0) + w * c.share;
          aSeeds.putIfAbsent(c.key, () => <String>{}).add(seed.key);
          aSongs.putIfAbsent(c.key, () => <String>{}).add(item.song);
          final ar = aReason.putIfAbsent(c.key, () => <String, double>{});
          ar[seedMain] = (ar[seedMain] ?? 0.0) + w * c.share;
        }
      }
    }

    // -- artists you have not played before ------------------------------------
    final candA = <_Cand>[];
    for (final e in aScore.entries) {
      final ak = e.key;
      if (profile.knownArtist(ak, state)) continue;
      final nSongs = aSongs[ak]?.length ?? 0;
      final nSeeds = aSeeds[ak]?.length ?? 0;
      if (nSongs < TasteMath.minArtistSupport && nSeeds < 2) continue;
      final boost = 1.0 + TasteMath.consensus * (nSeeds - 1);
      final hub = math.pow(1.0 + (df[ak] ?? 0), -TasteMath.hubPower).toDouble();
      final ig = math.pow(TasteMath.ignoreDecayArtist, ignored['a:$ak'] ?? 0).toDouble();
      candA.add(_Cand(ak, '', e.value * boost * hub * ig, _reasons(aReason[ak]!)));
    }
    candA.sort(_byScore);

    final pickedA = <ShelfEntry>[];
    final usedA = <String, int>{};
    final poolA = List<_Cand>.of(candA);
    while (poolA.isNotEmpty && pickedA.length < TasteMath.artistsShown * 2) {
      var bestI = -1;
      var bestV = -1.0;
      for (var i = 0; i < poolA.length; i++) {
        final c = poolA[i];
        final pen =
            c.top.isNotEmpty ? math.pow(TasteMath.reasonDecay, usedA[c.top] ?? 0).toDouble() : 1.0;
        final v = c.score * pen;
        if (v > bestV) {
          bestI = i;
          bestV = v;
        }
      }
      if (bestI < 0) break;
      final c = poolA.removeAt(bestI);
      if (c.top.isNotEmpty) usedA[c.top] = (usedA[c.top] ?? 0) + 1;
      pickedA.add(ShelfEntry(c.key, bestV, c.reasons));
    }

    // -- songs you have not played before ----------------------------------------
    final candS = <_Cand>[];
    for (final e in sScore.entries) {
      final sk = e.key;
      if (profile.knownSong(sk, state) || profile.hidden.containsKey(sk)) continue;
      final credits = songArtists[sk] ?? const <Credit>[];
      final main = credits.isEmpty ? '' : credits.first.key;
      if (main.isNotEmpty && profile.artistAff(main, now, state) <= -0.2) continue;
      double lift;
      if (main.isNotEmpty && profile.knownArtist(main, state)) {
        // An artist you like makes the song more likely, one you do not, less.
        lift = 1.0 + TasteMath.artistInSong * profile.artistAff(main, now, state);
      } else if (main.isNotEmpty) {
        // An artist you do not know yet: several of your songs pointing to it
        // count for more.
        lift = 1.0 + TasteMath.consensus * ((aSeeds[main]?.length ?? 1) - 1);
      } else {
        lift = 1.0;
      }
      final hub = main.isNotEmpty
          ? math.pow(1.0 + (df[main] ?? 0), -TasteMath.hubPower).toDouble()
          : 1.0;
      final ig = math.pow(TasteMath.ignoreDecaySong, ignored['s:$sk'] ?? 0).toDouble();
      candS.add(_Cand(sk, main, e.value * lift * hub * ig, _reasons(sReason[sk]!)));
    }
    candS.sort(_byScore);

    final pickedS = <ShelfEntry>[];
    final perArtist = <String, int>{};
    final usedS = <String, int>{};
    final poolS = List<_Cand>.of(candS);
    while (poolS.isNotEmpty && pickedS.length < TasteMath.songsShown * 2) {
      var bestI = -1;
      var bestV = -1.0;
      for (var i = 0; i < poolS.length; i++) {
        final c = poolS[i];
        final count = perArtist[c.main] ?? 0;
        if (count >= TasteMath.songsPerArtist) continue;
        final pen =
            c.top.isNotEmpty ? math.pow(TasteMath.reasonDecay, usedS[c.top] ?? 0).toDouble() : 1.0;
        final apen = math.pow(0.7, count).toDouble();
        final v = c.score * pen * apen;
        if (v > bestV) {
          bestI = i;
          bestV = v;
        }
      }
      if (bestI < 0) break;
      final c = poolS.removeAt(bestI);
      if (c.top.isNotEmpty) usedS[c.top] = (usedS[c.top] ?? 0) + 1;
      perArtist[c.main] = (perArtist[c.main] ?? 0) + 1;
      pickedS.add(ShelfEntry(c.key, bestV, c.reasons));
    }

    return Shelves(
      pickedA.take(TasteMath.artistsShown).toList(),
      pickedS.take(TasteMath.songsShown).toList(),
      pickedA.skip(TasteMath.artistsShown).toList(),
      pickedS.skip(TasteMath.songsShown).toList(),
      sScore,
    );
  }
}
