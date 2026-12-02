import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/track_model.dart';
import 'app_settings.dart';
import 'auto_queue_service.dart';
import 'connectivity_service.dart';
import 'secure_prefs.dart';
import 'taste_math.dart';
import 'taste_service.dart';
import 'youtube_catalog.dart';

// An artist the person has not played before but is likely to like.
class RecArtist {
  final String key;
  final String name;
  final String imageUrl;

  // The artists the person listens to that led here, best first.
  final List<String> because;

  // Songs of this artist that were found, best first.
  final List<Track> songs;
  final double score;

  const RecArtist({
    required this.key,
    required this.name,
    required this.imageUrl,
    required this.because,
    required this.songs,
    required this.score,
  });

  String get reason => because.isEmpty
      ? 'Matches your taste'
      : (because.length == 1
          ? 'Because you listen to ${because[0]}'
          : 'Because you listen to ${because[0]} and ${because[1]}');

  // Short form for under a picture.
  String get shortReason => because.isEmpty ? 'For you' : 'Like ${because[0]}';
}

// A song the person has not played before but is likely to like.
class RecSong {
  final Track track;
  final List<String> because;
  final double score;

  const RecSong({required this.track, required this.because, required this.score});

  String get reason => because.isEmpty
      ? 'Matches your taste'
      : (because.length == 1
          ? 'Because you listen to ${because[0]}'
          : 'Because you listen to ${because[0]} and ${because[1]}');
}

class _Related {
  final int at;
  final List<Track> tracks;

  const _Related(this.at, this.tracks);
}

// Makes the "artists you may like" and "songs you may like" lists on Home.
//
// It takes the songs the person likes best (see TasteService), asks YouTube
// Music which songs are similar to each of them, and ranks what comes back
// (see TasteRanking). Only songs the person likes are sent to YouTube, a few
// requests at most twice a day, and what comes back is kept encrypted on this
// device so Home has something to show without a connection.
class RecommendationService {
  RecommendationService._();
  static final RecommendationService instance = RecommendationService._();

  static const String _relKey = 'taste_rel_v1';
  static const String _shelfKey = 'taste_shelf_v1';
  static final RegExp _idRe = RegExp(r'^[a-zA-Z0-9_-]{11}$');

  static const int _rebuildMs = 12 * 3600 * 1000;
  static const int _libraryMs = 3600 * 1000;
  static const int _retryMs = 15 * 60 * 1000;
  static const int _maxLists = 60;
  static const int _maxIgnored = 400;
  static const int _songsPerCard = 8;

  final ValueNotifier<List<RecArtist>> artists =
      ValueNotifier<List<RecArtist>>(const <RecArtist>[]);
  final ValueNotifier<List<RecSong>> songs = ValueNotifier<List<RecSong>>(const <RecSong>[]);
  final ValueNotifier<bool> loading = ValueNotifier<bool>(false);

  List<RecArtist> _reserveArtists = const <RecArtist>[];
  List<RecSong> _reserveSongs = const <RecSong>[];
  final Map<String, _Related> _related = <String, _Related>{};
  final Map<String, int> _ignored = <String, int>{};

  int _builtAt = 0;
  int _builtStamp = 0;
  bool _seen = false;
  bool _running = false;
  bool _loaded = false;
  bool _relLocked = false;
  bool _shelfLocked = false;
  Timer? _saveTimer;

  // Goes up when everything is reset, so a refresh that was under way at that
  // moment does not bring back lists made from what was just forgotten.
  int _generation = 0;

  // -- starting ------------------------------------------------------------------

  Future<void> init() async {
    try {
      final prefs = await SecurePrefs.getInstance();
      _loadRelated(prefs.getString(_relKey), prefs.isUnreadable(_relKey));
      _loadShelf(prefs.getString(_shelfKey), prefs.isUnreadable(_shelfKey));
    } catch (e) {
      debugPrint('recommendations: could not read the saved lists: $e');
    }
    _loaded = true;
    TasteService.instance.revision.addListener(_pruneKnown);
  }

  // Home calls this when it is shown. It only does something when the lists
  // are old, and never without a connection.
  void maybeRefresh() {
    unawaited(refresh());
  }

  // Home calls this when the lists are on screen. What was shown and not
  // touched counts a little less the next time.
  void markSeen() {
    if (artists.value.isNotEmpty || songs.value.isNotEmpty) _seen = true;
  }

  bool _due(int now) {
    if (_builtAt == 0) return true;
    final age = now - _builtAt;
    if (age >= _rebuildMs) return true;
    if (artists.value.isEmpty && songs.value.isEmpty && age >= _retryMs) return true;
    return age >= _libraryMs && TasteService.instance.libraryStamp != _builtStamp;
  }

  // -- making the lists -------------------------------------------------------------

  Future<void> refresh({bool force = false}) async {
    if (_running || !_loaded) return;
    if (!AppSettings.instance.recommendations.value) return;
    final taste = TasteService.instance;
    if (!taste.ready) return;
    if (!ConnectivityService.instance.online.value) return;
    if (!force && !_due(taste.now())) return;
    _running = true;
    loading.value = true;
    final generation = _generation;
    try {
      await _rebuild();
    } catch (e, stack) {
      debugPrint('recommendations: could not make the lists: $e\n$stack');
    } finally {
      _running = false;
      loading.value = false;
    }
    if (generation != _generation) maybeRefresh();
  }

  Future<void> _rebuild() async {
    final taste = TasteService.instance;
    final profile = taste.profile;
    final state = taste.state;
    final started = taste.now();
    final generation = _generation;

    final keys = <String>{
      ...profile.songs.keys,
      ...state.liked,
      ...state.downloaded,
      ...state.inPlaylists.keys,
    };
    final credits = <String, List<Credit>>{};
    for (final k in keys) {
      final c = taste.creditsOfKey(k);
      if (c.isNotEmpty) credits[k] = c;
    }
    final seeds = TasteRanking.chooseSeeds(
      profile: profile,
      state: state,
      now: started,
      songArtists: credits,
      playable: _idRe.hasMatch,
    );

    // Ask for the lists that are missing or old, the best liked songs first.
    var asked = 0;
    final freshMs = (TasteMath.freshDays * TasteMath.dayMs).round();
    for (final seed in seeds) {
      if (asked >= TasteMath.fetchPerRefresh) break;
      if (!AppSettings.instance.recommendations.value) return;
      if (!ConnectivityService.instance.online.value) break;
      final have = _related[seed.key];
      if (have != null && started - have.at < freshMs) continue;
      asked++;
      final found = await _fetch(seed.key);
      if (generation != _generation) return;
      if (found != null) _related[seed.key] = _Related(taste.now(), found);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (generation != _generation) return;
    }

    final now = taste.now();
    final staleMs = (TasteMath.staleDays * TasteMath.dayMs).round();
    _related.removeWhere((k, v) => now - v.at > staleMs);
    if (_related.length > _maxLists) {
      final keep = <String>{for (final s in seeds) s.key};
      final old = _related.entries.where((e) => !keep.contains(e.key)).toList()
        ..sort((a, b) => a.value.at.compareTo(b.value.at));
      var extra = _related.length - _maxLists;
      for (final e in old) {
        if (extra <= 0) break;
        _related.remove(e.key);
        extra--;
      }
    }

    final related = <String, RelatedList>{};
    final tracks = <String, Track>{};
    final names = <String, String>{};
    final songCredits = <String, List<Credit>>{...credits};
    for (final e in _related.entries) {
      final items = <RelatedItem>[];
      for (final t in e.value.tracks) {
        final c = taste.creditsOfTrack(t);
        if (c.isEmpty) continue;
        items.add(RelatedItem(t.id, c));
        tracks[t.id] = t;
        songCredits[t.id] = c;
        for (final x in c) {
          if (x.name.isNotEmpty) names.putIfAbsent(x.key, () => x.name);
        }
      }
      related[e.key] = RelatedList(e.key, items);
    }

    // What was shown last time and was not touched counts a little less now.
    if (_seen) {
      for (final a in artists.value) {
        if (!profile.knownArtist(a.key, state)) _bump('a:${a.key}');
      }
      for (final s in songs.value) {
        if (!profile.knownSong(s.track.id, state)) _bump('s:${s.track.id}');
      }
    }

    final shelves = TasteRanking.buildShelves(
      profile: profile,
      state: state,
      now: now,
      seeds: seeds,
      related: related,
      songArtists: songCredits,
      ignored: _ignored,
    );

    // The songs of each artist, best first.
    final byArtist = <String, List<Track>>{};
    for (final t in tracks.values) {
      for (final c in songCredits[t.id] ?? const <Credit>[]) {
        byArtist.putIfAbsent(c.key, () => <Track>[]).add(t);
      }
    }
    String nameOf(String key) {
      final fromProfile = taste.artistName(key);
      if (fromProfile.isNotEmpty) return fromProfile;
      return names[key] ?? '';
    }

    List<String> because(List<String> keys) =>
        <String>[for (final k in keys) if (nameOf(k).isNotEmpty) nameOf(k)];

    RecArtist? card(ShelfEntry e) {
      final name = nameOf(e.key);
      final list = List<Track>.of(byArtist[e.key] ?? const <Track>[])
        ..sort((a, b) {
          final c = (shelves.songScores[b.id] ?? 0.0).compareTo(shelves.songScores[a.id] ?? 0.0);
          return c != 0 ? c : a.id.compareTo(b.id);
        });
      if (name.isEmpty || list.isEmpty) return null;
      final top = list.length > _songsPerCard ? list.sublist(0, _songsPerCard) : list;
      return RecArtist(
        key: e.key,
        name: name,
        imageUrl: top.first.imageUrl,
        because: because(e.reasons),
        songs: top,
        score: e.score,
      );
    }

    RecSong? song(ShelfEntry e) {
      final t = tracks[e.key];
      if (t == null) return null;
      return RecSong(track: t, because: because(e.reasons), score: e.score);
    }

    List<RecArtist> cards(List<ShelfEntry> entries) {
      final out = <RecArtist>[];
      for (final e in entries) {
        final c = card(e);
        if (c != null) out.add(c);
      }
      return out;
    }

    List<RecSong> picks(List<ShelfEntry> entries) {
      final out = <RecSong>[];
      for (final e in entries) {
        final c = song(e);
        if (c != null) out.add(c);
      }
      return out;
    }

    final shownArtists = cards(shelves.artists);
    final shownSongs = picks(shelves.songs);
    _reserveArtists = cards(shelves.reserveArtists);
    _reserveSongs = picks(shelves.reserveSongs);
    artists.value = shownArtists;
    songs.value = shownSongs;
    _builtAt = now;
    _builtStamp = taste.libraryStamp;
    _seen = false;
    _trimIgnored();
    await _persist();
    debugPrint('recommendations: ${shownArtists.length} artists and '
        '${shownSongs.length} songs from ${related.length} lists ($asked asked)');
  }

  // The songs YouTube Music lists as similar to one song, without covers and
  // karaoke versions, songs that are too short or too long, and songs with no
  // artist. Null when the request failed.
  Future<List<Track>?> _fetch(String videoId) async {
    try {
      final rows = await YouTubeCatalog.radio(videoId);
      final out = <Track>[];
      final seen = <String>{videoId};
      for (final t in rows) {
        if (!t.isPlayable || t.artist.trim().isEmpty) continue;
        if (!AutoQueueService.fits(t) || !seen.add(t.id)) continue;
        out.add(t);
      }
      return out;
    } catch (e) {
      debugPrint('recommendations: a request for similar songs failed: $e');
      return null;
    }
  }

  void _bump(String key) {
    _ignored[key] = (_ignored[key] ?? 0) + 1;
  }

  void _trimIgnored() {
    if (_ignored.length <= _maxIgnored) return;
    final drop = _ignored.keys.take(_ignored.length - _maxIgnored).toList();
    for (final k in drop) {
      _ignored.remove(k);
    }
  }

  // -- what happens to the lists while they are on screen -------------------------

  // An artist or song that the person played is not new any more.
  void _pruneKnown() {
    final taste = TasteService.instance;
    final profile = taste.profile;
    final state = taste.state;
    final a = artists.value;
    final s = songs.value;
    final keepA = <RecArtist>[
      for (final x in a)
        if (!profile.knownArtist(x.key, state) && !profile.isArtistHidden(x.key)) x,
    ];
    final keepS = <RecSong>[
      for (final x in s)
        if (!profile.knownSong(x.track.id, state) && !taste.isHidden(x.track)) x,
    ];
    if (keepA.length == a.length && keepS.length == s.length) return;
    _setShown(keepA, keepS);
  }

  // Sets the lists, filling them up again from what was held back.
  void _setShown(List<RecArtist> a, List<RecSong> s) {
    final taste = TasteService.instance;
    final profile = taste.profile;
    final state = taste.state;
    final outA = List<RecArtist>.of(a);
    final outS = List<RecSong>.of(s);
    final reserveA = List<RecArtist>.of(_reserveArtists);
    final reserveS = List<RecSong>.of(_reserveSongs);
    final haveA = <String>{for (final x in outA) x.key};
    final haveS = <String>{for (final x in outS) x.track.id};
    while (outA.length < TasteMath.artistsShown && reserveA.isNotEmpty) {
      final x = reserveA.removeAt(0);
      if (haveA.contains(x.key) ||
          profile.knownArtist(x.key, state) ||
          profile.isArtistHidden(x.key)) {
        continue;
      }
      haveA.add(x.key);
      outA.add(x);
    }
    while (outS.length < TasteMath.songsShown && reserveS.isNotEmpty) {
      final x = reserveS.removeAt(0);
      if (haveS.contains(x.track.id) ||
          profile.knownSong(x.track.id, state) ||
          taste.isHidden(x.track)) {
        continue;
      }
      haveS.add(x.track.id);
      outS.add(x);
    }
    _reserveArtists = reserveA;
    _reserveSongs = reserveS;
    artists.value = outA;
    songs.value = outS;
    _saveSoon();
  }

  // "Not interested". The artist is not recommended again, and its songs are
  // not picked by the auto queue. Returns a function that takes it back, or
  // null when this could not be saved.
  VoidCallback? dismissArtist(RecArtist a) {
    final taste = TasteService.instance;
    if (!taste.hideArtist(a.name)) return null;
    final before = artists.value;
    final beforeSongs = songs.value;
    final reserveA = _reserveArtists;
    final reserveS = _reserveSongs;
    _setShown(
      <RecArtist>[for (final x in before) if (x.key != a.key) x],
      <RecSong>[for (final x in beforeSongs) if (!taste.isHidden(x.track)) x],
    );
    final after = artists.value;
    return () {
      taste.unhide(a.key);
      if (identical(artists.value, after)) {
        _reserveArtists = reserveA;
        _reserveSongs = reserveS;
        artists.value = before;
        songs.value = beforeSongs;
        _saveSoon();
      }
    };
  }

  VoidCallback? dismissSong(RecSong s) {
    final taste = TasteService.instance;
    if (!taste.hideSong(s.track)) return null;
    final before = songs.value;
    final reserve = _reserveSongs;
    _setShown(
      artists.value,
      <RecSong>[for (final x in before) if (x.track.id != s.track.id) x],
    );
    final after = songs.value;
    return () {
      taste.unhide(s.track.id);
      if (identical(songs.value, after)) {
        _reserveSongs = reserve;
        songs.value = before;
        _saveSoon();
      }
    };
  }

  // Forgets everything: the lists, the similar songs that were found and what
  // was ignored. The next time Home is shown they are made again.
  Future<void> reset() async {
    _generation++;
    _saveTimer?.cancel();
    _saveTimer = null;
    _related.clear();
    _ignored.clear();
    _reserveArtists = const <RecArtist>[];
    _reserveSongs = const <RecSong>[];
    artists.value = const <RecArtist>[];
    songs.value = const <RecSong>[];
    _builtAt = 0;
    _builtStamp = 0;
    _seen = false;
    try {
      final prefs = await SecurePrefs.getInstance();
      if (!_relLocked) await prefs.remove(_relKey);
      if (!_shelfLocked) await prefs.remove(_shelfKey);
    } catch (e) {
      debugPrint('recommendations: could not remove the saved lists: $e');
    }
  }

  // -- saving ---------------------------------------------------------------------------

  void _saveSoon() {
    _saveTimer ??= Timer(const Duration(seconds: 20), () {
      _saveTimer = null;
      unawaited(_persist());
    });
  }

  Future<void> _persist() async {
    try {
      final prefs = await SecurePrefs.getInstance();
      if (!_relLocked) await prefs.setString(_relKey, jsonEncode(_relatedJson()));
      if (!_shelfLocked) await prefs.setString(_shelfKey, jsonEncode(_shelfJson()));
    } catch (e) {
      debugPrint('recommendations: could not save the lists: $e');
    }
  }

  static List<Object> _packTrack(Track t) => <Object>[t.id, t.title, t.artist, t.duration];

  static Track? _unpackTrack(Object? v) {
    if (v is! List || v.length < 4) return null;
    if (v[0] is! String || v[1] is! String || v[2] is! String || v[3] is! String) return null;
    final t = Track.fromJson(<String, dynamic>{
      'id': v[0],
      'title': v[1],
      'artist': v[2],
      'duration': v[3],
    });
    return t.isPlayable ? t : null;
  }

  Map<String, Object?> _relatedJson() => <String, Object?>{
        'v': 1,
        'lists': <String, Object?>{
          for (final e in _related.entries)
            e.key: <String, Object?>{
              'at': e.value.at,
              't': <Object>[for (final t in e.value.tracks) _packTrack(t)],
            },
        },
      };

  Map<String, Object?> _shelfJson() => <String, Object?>{
        'v': 1,
        'at': _builtAt,
        'lib': _builtStamp,
        'seen': _seen,
        'a': <Object>[for (final x in artists.value) _artistJson(x)],
        's': <Object>[for (final x in songs.value) _songJson(x)],
        'ra': <Object>[for (final x in _reserveArtists) _artistJson(x)],
        'rs': <Object>[for (final x in _reserveSongs) _songJson(x)],
        'ign': _ignored,
      };

  static Map<String, Object?> _artistJson(RecArtist a) => <String, Object?>{
        'k': a.key,
        'n': a.name,
        'i': a.imageUrl,
        'b': a.because,
        's': a.score,
        't': <Object>[for (final t in a.songs) _packTrack(t)],
      };

  static Map<String, Object?> _songJson(RecSong s) => <String, Object?>{
        't': _packTrack(s.track),
        'b': s.because,
        's': s.score,
      };

  void _loadRelated(String? text, bool unreadable) {
    if (text == null) {
      if (unreadable) _relLocked = true;
      return;
    }
    Object? d;
    try {
      d = jsonDecode(text);
    } catch (_) {
      _relLocked = true;
      return;
    }
    if (d is! Map || d['v'] != 1) {
      _relLocked = true;
      return;
    }
    final lists = d['lists'];
    if (lists is! Map) return;
    lists.forEach((k, v) {
      if (k is! String || v is! Map) return;
      final at = v['at'];
      final raw = v['t'];
      if (at is! int || raw is! List) return;
      final tracks = <Track>[];
      for (final x in raw) {
        final t = _unpackTrack(x);
        if (t != null) tracks.add(t);
      }
      if (tracks.isNotEmpty) _related[k] = _Related(at, tracks);
    });
  }

  void _loadShelf(String? text, bool unreadable) {
    if (text == null) {
      if (unreadable) _shelfLocked = true;
      return;
    }
    Object? d;
    try {
      d = jsonDecode(text);
    } catch (_) {
      _shelfLocked = true;
      return;
    }
    if (d is! Map || d['v'] != 1) {
      _shelfLocked = true;
      return;
    }
    _builtAt = _asInt(d['at']);
    _builtStamp = _asInt(d['lib']);
    _seen = d['seen'] == true;
    artists.value = _readArtists(d['a']);
    songs.value = _readSongs(d['s']);
    _reserveArtists = _readArtists(d['ra']);
    _reserveSongs = _readSongs(d['rs']);
    final ign = d['ign'];
    if (ign is Map) {
      ign.forEach((k, v) {
        if (k is String && v is int && v > 0) _ignored[k] = v;
      });
    }
  }

  static int _asInt(Object? v) => v is num && v.isFinite ? v.toInt() : 0;

  static double _asDouble(Object? v) => v is num && v.isFinite ? v.toDouble() : 0.0;

  static List<String> _readNames(Object? v) {
    if (v is! List) return const <String>[];
    return <String>[
      for (final x in v)
        if (x is String && x.isNotEmpty) x,
    ];
  }

  static List<RecArtist> _readArtists(Object? raw) {
    final out = <RecArtist>[];
    if (raw is! List) return out;
    for (final x in raw) {
      if (x is! Map) continue;
      final key = x['k'];
      final name = x['n'];
      if (key is! String || name is! String || key.isEmpty || name.isEmpty) continue;
      final list = <Track>[];
      final packed = x['t'];
      if (packed is List) {
        for (final y in packed) {
          final t = _unpackTrack(y);
          if (t != null) list.add(t);
        }
      }
      if (list.isEmpty) continue;
      final image = x['i'];
      out.add(RecArtist(
        key: key,
        name: name,
        imageUrl: image is String && image.isNotEmpty ? image : list.first.imageUrl,
        because: _readNames(x['b']),
        songs: list,
        score: _asDouble(x['s']),
      ));
    }
    return out;
  }

  static List<RecSong> _readSongs(Object? raw) {
    final out = <RecSong>[];
    if (raw is! List) return out;
    for (final x in raw) {
      if (x is! Map) continue;
      final t = _unpackTrack(x['t']);
      if (t == null) continue;
      out.add(RecSong(track: t, because: _readNames(x['b']), score: _asDouble(x['s'])));
    }
    return out;
  }
}
