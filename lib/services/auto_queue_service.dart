import 'dart:math';
import 'package:flutter/foundation.dart';
import '../models/track_model.dart';
import 'artist_credit.dart';
import 'auto_queue_settings.dart';
import 'history_service.dart';
import 'taste_math.dart';
import 'taste_service.dart';
import 'youtube_catalog.dart';

class _Candidate {
  final String artist;
  final String name;
  final Track? ready;
  const _Candidate(this.artist, this.name, [this.ready]);
  String get key => '${artist.toLowerCase()}|${name.toLowerCase()}';
}

enum _ArtistPool {
  ready,
  none,
  failed,
}

class AutoQueueService {
  final Random _rng = Random();
  final AutoQueueSettings _settings = AutoQueueSettings.instance;
  final Set<String> _usedIds = {};
  final Set<String> _usedKeys = {};
  final Set<String> _playedIds = {};
  final Set<String> _playedTitles = {};
  final Set<String> _skippedIds = {};
  List<_Candidate> _pool = [];
  String? _poolSeedId;
  String? _loadedFor;
  Future<void>? _poolLoading;
  Future<Track?>? _nextFuture;
  int _epoch = 0;
  final Set<String> _ytmTried = {};

  String? _wanted;
  bool _artistOk = true;
  final Set<String> _artistIds = {};
  final List<Track> _recent = [];
  List<_Candidate> _source = const [];
  String _sourceFor = '';
  DateTime _sourceAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _sourceTtl = Duration(minutes: 30);

  static final RegExp _junk = RegExp(
    r'\b(cover|karaoke|reaction|tutorial|nightcore|slowed|sped up|8d)\b',
    caseSensitive: false,
  );

  // True for a real song: not a cover or karaoke version, and not too short or
  // too long. The recommendations use the same rule.
  static bool fits(Track t) => _fits(t);

  static String cleanTitle(String s) {
    var t = s;
    t = t.replaceAll(
      RegExp(
        r'\s*[\(\[][^\)\]]*(official|video|audio|lyrics?|visuali[sz]er|remaster|hd|4k|explicit|mv)[^\)\]]*[\)\]]',
        caseSensitive: false,
      ),
      '',
    );
    t = t.replaceAll(
      RegExp(r'\s*[\(\[]?\b(?:ft|feat|featuring)\b\.?\s.*$', caseSensitive: false),
      '',
    );
    t = t.replaceAll(RegExp(r'\s*\|.*$'), '');
    return t.trim();
  }

  void _reset() {
    _epoch++;
    _pool = [];
    _poolSeedId = null;
    _loadedFor = null;
    _poolLoading = null;
    _nextFuture = null;
    _ytmTried.clear();
  }

  void startSession(Track seed, {String? searchedFor}) {
    _reset();
    _usedIds
      ..clear()
      ..add(seed.id);
    _usedKeys
      ..clear()
      ..add(_Candidate(seed.artist, cleanTitle(seed.title)).key);
    _playedIds
      ..clear()
      ..add(seed.id);
    _playedTitles
      ..clear()
      ..add(_titleKey(seed.title));
    _skippedIds.clear();
    _settings.begin(searchedFor);
    _artistOk = true;
    _artistIds.clear();
    _recent.clear();
    _remember(seed);
  }

  void restart() {
    _reset();
    _artistOk = true;
  }

  static String _titleKey(String title) => _norm(cleanTitle(title));

  bool _alreadyPlayed(Track t) =>
      _playedIds.contains(t.id) || _playedTitles.contains(_titleKey(t.title));

  void advanced(Track t) {
    _usedIds.add(t.id);
    _usedKeys.add(_Candidate(t.artist, cleanTitle(t.title)).key);
    _playedIds.add(t.id);
    _playedTitles.add(_titleKey(t.title));
    _remember(t);
  }

  // The person sent this song away with the refresh button before it played.
  // It is not offered again until they start a song themselves.
  void skip(Track t) {
    _skippedIds.add(t.id);
    _usedIds.add(t.id);
    _usedKeys.add(_Candidate(t.artist, cleanTitle(t.title)).key);
    _playedIds.add(t.id);
    _playedTitles.add(_titleKey(t.title));
  }

  bool isSkipped(Track t) => _skippedIds.contains(t.id);

  void _remember(Track t) {
    _recent.removeWhere((x) => x.id == t.id);
    _recent.add(t);
    if (_recent.length > 6) _recent.removeAt(0);
  }

  String? focusFor(Track seed) {
    if (_settings.mode.value != AutoQueueMode.sameArtist) return null;
    if (!_artistOk) return _wanted;
    if (!(_artistIds.contains(seed.id) && _settings.focus.value != null)) {
      _settings.follow(seed);
    }
    return _settings.focus.value?.name;
  }

  void _syncPool(Track seed) {
    final want = focusFor(seed);
    if (want == _wanted) return;
    _reset();
    _wanted = want;
    _artistOk = true;
  }

  Future<void> warm(Track seed) async {
    _syncPool(seed);
    final epoch = _epoch;
    await _ensurePool(seed);
    if (epoch != _epoch) return;
    _nextFuture ??= _choose();
  }

  // [replacing] is the song the refresh button is sending away: neither it nor
  // another version of it is returned.
  Future<Track?> nextFor(Track seed, {Track? replacing}) async {
    _syncPool(seed);
    final epoch = _epoch;
    await _ensurePool(seed);
    if (epoch != _epoch) return null;
    final f = _nextFuture ?? _choose();
    _nextFuture = null;
    var t = await f;
    if (t == null && epoch == _epoch && _pool.isNotEmpty) t = await _choose();
    bool unwanted(Track x) =>
        _alreadyPlayed(x) ||
        (replacing != null &&
            (x.id == replacing.id || _titleKey(x.title) == _titleKey(replacing.title)));
    for (var i = 0; t != null && unwanted(t) && i < 3; i++) {
      debugPrint('auto-queue: dropped "${t.title}" (${t.id}), it already played or is the same song');
      if (epoch != _epoch) return null;
      t = await _choose();
    }
    if (t != null && unwanted(t)) return null;
    return epoch == _epoch ? t : null;
  }

  Future<void> _ensurePool(Track seed) {
    if (_loadedFor == seed.id || (_loadedFor != null && _pool.length >= 3)) {
      return Future.value();
    }
    final running = _poolLoading;
    if (running != null && _poolSeedId == seed.id) return running;
    _poolSeedId = seed.id;
    final f = _loadPool(seed, _epoch);
    _poolLoading = f;
    return f;
  }

  Future<void> _loadPool(Track seed, int epoch) async {
    final artist = seed.artist.trim();
    final title = cleanTitle(seed.title);
    const enough = 5;

    if (_wanted != null && _artistOk) {
      final result = await _loadArtistPool(seed, epoch);
      if (epoch != _epoch || _poolSeedId != seed.id) return;
      if (result == _ArtistPool.ready) return;
      if (result == _ArtistPool.failed) {
        _poolSeedId = null;
        _poolLoading = null;
        return;
      }
      _artistOk = false;
    } else if (_wanted == null && _settings.mode.value == AutoQueueMode.sameArtist) {
      _artistOk = false;
      _settings.say('The artist of this song is not known, so similar songs play');
    }

    final found = <_Candidate>[];
    if (seed.isPlayable && _ytmTried.add(seed.id)) {
      try {
        final similar = await YouTubeCatalog.similar(
          seed.id,
          query: '$artist $title'.trim(),
          artist: artist,
        );
        for (final t in similar) {
          final secs = _seconds(t.duration);
          if (secs < 60 || secs > 900 || _junk.hasMatch(t.title)) continue;
          if (t.artist.trim().isEmpty) continue;
          if (_norm(cleanTitle(t.title)) == _norm(title)) continue;
          found.add(_Candidate(t.artist, t.title, t));
        }
        debugPrint('auto-queue: YouTube Music gave ${found.length} songs');
      } catch (e) {
        debugPrint('auto-queue: YouTube Music failed: $e');
      }
    }

    if (found.length < enough && seed.isPlayable) {
      try {
        var n = 0;
        for (final t in await YouTubeCatalog.related(seed.id)) {
          final secs = _seconds(t.duration);
          if (secs < 60 || secs > 900 || _junk.hasMatch(t.title)) continue;
          if (t.artist.trim().isEmpty) continue;
          if (_norm(cleanTitle(t.title)) == _norm(title)) continue;
          found.add(_Candidate(t.artist, t.title, t));
          n++;
        }
        debugPrint('auto-queue: YouTube mix gave $n songs');
      } catch (e) {
        debugPrint('auto-queue: YouTube mix failed: $e');
      }
    }

    if (found.length < enough && artist.isNotEmpty) {
      try {
        var n = 0;
        for (final t in await YouTubeCatalog.artistSongs(artist)) {
          if (!_fits(t) || t.artist.trim().isEmpty) continue;
          if (_norm(cleanTitle(t.title)) == _norm(title)) continue;
          found.add(_Candidate(t.artist, t.title, t));
          n++;
        }
        debugPrint('auto-queue: $n songs by "$artist" added');
      } catch (e) {
        debugPrint('auto-queue: songs by "$artist" failed: $e');
      }
    }

    if (epoch != _epoch || _poolSeedId != seed.id) return;
    final seen = <String>{};
    _pool = [...found, ..._pool]
        .where((c) =>
            !_usedKeys.contains(c.key) &&
            !_playedTitles.contains(_titleKey(c.name)) &&
            seen.add(c.key))
        .toList();
    _loadedFor = seed.id;
    debugPrint('auto-queue: ${_pool.length} candidates for "$artist - $title"');
  }

  Future<_ArtistPool> _loadArtistPool(Track seed, int epoch) async {
    var focus = _settings.focus.value;
    if (focus == null) return _ArtistPool.none;

    if (focus.needsCheck) {
      final noArtistText = focus.credit.isEmpty;
      final asked = noArtistText ? focus.name : (focus.credit.act ?? focus.name);
      var songs = <_Candidate>[];
      try {
        songs = await _fetchArtist(asked);
      } catch (e) {
        debugPrint('auto-queue: could not check "$asked": $e');
        return _ArtistPool.failed;
      }
      if (epoch != _epoch) return _ArtistPool.failed;
      if (songs.isNotEmpty) {
        final spelled = noArtistText ? _spelling(songs, asked) : asked;
        _settings.confirm(focus, spelled);
        _keep(spelled, songs);
      } else {
        _settings.deny(focus);
      }
      focus = _settings.focus.value;
      if (focus == null) {
        _wanted = null;
        _settings.say('The artist of this song is not known, so similar songs play');
        return _ArtistPool.none;
      }
      _wanted = focus.name;
    }

    final name = focus.name;
    final source = await _artistSongs(name, epoch);
    if (epoch != _epoch || _poolSeedId != seed.id) return _ArtistPool.failed;
    if (source == null) return _ArtistPool.failed;
    if (source.isEmpty) {
      _settings.say('No songs by $name found, so similar songs play');
      return _ArtistPool.none;
    }
    _artistIds.addAll(source.map((c) => c.ready?.id).whereType<String>());

    final seedTitle = _titleKey(seed.title);
    List<_Candidate> fresh() {
      final seen = <String>{};
      return source.where((c) {
        final id = c.ready?.id;
        final title = _titleKey(c.name);
        return id != seed.id &&
            title != seedTitle &&
            !_usedKeys.contains(c.key) &&
            !(id != null && _usedIds.contains(id)) &&
            !_playedTitles.contains(title) &&
            seen.add(c.key);
      }).toList();
    }

    var cands = fresh();
    if (cands.isEmpty && source.length >= 3) {
      _recycle(max(1, min(4, source.length ~/ 2)));
      cands = fresh();
      debugPrint('auto-queue: every song by "$name" played, starting over (${cands.length} candidates)');
    }
    if (cands.isEmpty) {
      _settings.say('No more songs by $name to play, so similar songs play');
      return _ArtistPool.none;
    }
    _pool = cands;
    _loadedFor = seed.id;
    _settings.say(null);
    debugPrint('auto-queue: ${_pool.length} songs by "$name" for "${seed.artist} - ${seed.title}"');
    return _ArtistPool.ready;
  }

  Future<List<_Candidate>?> _artistSongs(String name, int epoch) async {
    if (_sourceFor == ArtistCredit.norm(name) &&
        DateTime.now().difference(_sourceAt) < _sourceTtl) {
      return _source;
    }
    final songs = <_Candidate>[];
    var answered = false;
    try {
      songs.addAll(await _fetchArtist(name));
      answered = true;
    } catch (e) {
      debugPrint('auto-queue: YouTube Music songs by "$name" failed: $e');
    }
    if (epoch != _epoch) return null;
    if (songs.length < 5) {
      try {
        for (final t in await YouTubeCatalog.search(name, limit: 25)) {
          if (_fits(t) && ArtistCredit.of(t).has(name)) {
            songs.add(_Candidate(name, t.title, _named(t, name)));
          }
        }
      } catch (e) {
        debugPrint('auto-queue: search for "$name" failed: $e');
      }
      if (epoch != _epoch) return null;
    }
    if (songs.isEmpty && !answered) return null;
    if (songs.isNotEmpty) _keep(name, songs);
    return songs;
  }

  Future<List<_Candidate>> _fetchArtist(String name) async {
    final out = <_Candidate>[];
    for (final t in await YouTubeCatalog.artistSongs(name)) {
      if (!_fits(t)) continue;
      out.add(_Candidate(t.artist.trim().isEmpty ? name : t.artist, t.title, _named(t, name)));
    }
    return out;
  }

  void _keep(String name, List<_Candidate> songs) {
    _source = songs;
    _sourceFor = ArtistCredit.norm(name);
    _sourceAt = DateTime.now();
  }

  static String _spelling(List<_Candidate> songs, String typed) {
    final count = <String, int>{};
    for (final c in songs) {
      final n = ArtistCredit.parse(c.artist).named(typed);
      if (n != null) count[n] = (count[n] ?? 0) + 1;
    }
    var best = typed;
    var most = 0;
    for (final e in count.entries) {
      if (e.value > most) {
        best = e.key;
        most = e.value;
      }
    }
    return best;
  }

  static bool _fits(Track t) {
    final secs = _seconds(t.duration);
    return secs >= 60 && secs <= 900 && !_junk.hasMatch(t.title);
  }

  static Track _named(Track t, String artist) => t.artist.trim().isNotEmpty
      ? t
      : Track(
          id: t.id,
          title: t.title,
          artist: artist,
          album: t.album,
          duration: t.duration,
          imageUrl: t.imageUrl,
          previewUrl: t.previewUrl,
          isExplicit: t.isExplicit,
        );

  void _recycle(int keep) {
    final kept = _recent.length <= keep
        ? List<Track>.of(_recent)
        : _recent.sublist(_recent.length - keep);
    _usedIds
      ..clear()
      ..addAll(kept.map((t) => t.id));
    _usedKeys
      ..clear()
      ..addAll(kept.map((t) => _Candidate(t.artist, cleanTitle(t.title)).key));
    _playedIds
      ..clear()
      ..addAll(kept.map((t) => t.id));
    _playedTitles
      ..clear()
      ..addAll(kept.map((t) => _titleKey(t.title)));
  }

  // The place in the pool of the song to take next. Without learning it is a
  // random one of the first five, as it always was. With learning, songs by
  // artists you like come up more often, and songs you skipped, sent away or
  // said you are not interested in come up less or not at all. The best
  // matches are listed first and still count the most.
  int _pickIndex() {
    final fallback = _rng.nextInt(min(_pool.length, 5));
    final taste = TasteService.instance;
    if (!taste.learning) return fallback;
    var count = min(_pool.length, 20);
    var i = TasteMath.pickIndex(_weights(taste, count), _rng.nextDouble());
    if (i < 0 && _pool.length > count) {
      count = _pool.length;
      i = TasteMath.pickIndex(_weights(taste, count), _rng.nextDouble());
    }
    return i < 0 ? fallback : i;
  }

  List<double> _weights(TasteService taste, int count) {
    final out = <double>[];
    for (var i = 0; i < count; i++) {
      final t = _pool[i].ready;
      out.add(t == null ? 0.0 : taste.queueWeight(t, i));
    }
    return out;
  }

  Future<Track?> _choose() async {
    var tries = 0;
    while (_pool.isNotEmpty && tries < 5) {
      final c = _pool.removeAt(_pickIndex());
      if (_usedKeys.contains(c.key) || _playedTitles.contains(_titleKey(c.name))) continue;
      tries++;
      final t = c.ready;
      if (t == null || _usedIds.contains(t.id) || _skippedIds.contains(t.id)) continue;
      // A song or artist the person said they are not interested in is never
      // added, whether learning is on or not.
      if (TasteService.instance.isHidden(t)) continue;
      if (t.artist.trim().isEmpty) {
        debugPrint('auto-queue: skipped "${c.name}" (${t.id}): no artist');
        continue;
      }
      _usedKeys.add(c.key);
      _usedIds.add(t.id);
      if (_wanted != null && _artistOk) _artistIds.add(t.id);
      debugPrint('auto-queue: picked "${c.artist} - ${c.name}" (${t.id}), ${_pool.length} left');
      return t;
    }
    return null;
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '');

  static int _seconds(String d) {
    final p = d.split(':').map(int.tryParse).toList();
    if (p.any((x) => x == null)) return 0;
    if (p.length == 2) return p[0]! * 60 + p[1]!;
    if (p.length == 3) return p[0]! * 3600 + p[1]! * 60 + p[2]!;
    return 0;
  }
}
