import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;

import '../models/track_model.dart';
import 'app_settings.dart';
import 'artist_credit.dart';
import 'download_service.dart';
import 'history_service.dart';
import 'listen_tracker.dart';
import 'playlist_service.dart';
import 'secure_prefs.dart';
import 'taste_math.dart';

class TasteLine {
  final String key;
  final String title;
  final String subtitle;
  final double aff;

  const TasteLine({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.aff,
  });

  int get points => (aff * 100).round();
}

class HiddenLine {
  final String key;
  final bool artist;
  final String label;
  final int at;

  const HiddenLine({
    required this.key,
    required this.artist,
    required this.label,
    required this.at,
  });
}

class TasteService implements ListenSink {
  TasteService._();
  static final TasteService instance = TasteService._();

  static const String _key = 'taste_v1';
  static const Duration _saveAfter = Duration(seconds: 40);
  static const Duration _retryAfter = Duration(minutes: 5);
  static const int _textMax = 80;

  static const double _lessOftenBelow = 0.2;

  TasteProfile _profile = TasteProfile();
  final TasteState _state = TasteState();
  final Map<String, List<Credit>> _credits = <String, List<Credit>>{};
  final Map<String, Track> _library = <String, Track>{};
  final Map<String, String> _names = <String, String>{};

  bool _loaded = false;
  bool _locked = false;
  bool _stateDirty = true;
  bool _dirty = false;
  bool _saving = false;
  int _libraryRevision = 0;
  Timer? _saveTimer;
  Timer? _notifyTimer;

  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  bool get ready => _loaded;

  bool get locked => _locked;

  bool get learning => _loaded && !_locked && AppSettings.instance.learnTaste.value;

  TasteProfile get profile => _profile;

  int get libraryRevision => _libraryRevision;

  int get libraryStamp {
    _ensureState();
    return _state.liked.length * 100003 +
        _state.downloaded.length * 1009 +
        _state.inPlaylists.length;
  }

  TasteState get state {
    _ensureState();
    return _state;
  }

  int now() => DateTime.now().millisecondsSinceEpoch;

  static String songKey(Track t) => t.id;

  static String artistKey(String name) => ArtistCredit.norm(name);

  static List<Credit> creditsOf(Track t) => _fromCredit(ArtistCredit.of(t));

  static List<Credit> _fromCredit(ArtistCredit c) {
    final out = <Credit>[];
    final seen = <String>{};
    for (final n in c.main) {
      final k = artistKey(n);
      if (k.isNotEmpty && seen.add(k)) out.add(Credit(k, 1.0, n));
    }
    for (final n in c.guests) {
      final k = artistKey(n);
      if (k.isNotEmpty && seen.add(k)) out.add(Credit(k, 0.4, n));
    }
    return out;
  }

  static String _cut(String s) {
    final text = s.trim();
    if (text.length <= _textMax) return text;
    return String.fromCharCodes(text.runes.take(_textMax));
  }

  List<Credit> creditsOfTrack(Track t) {
    final cached = _credits[t.id];
    if (cached != null) return cached;
    final list = creditsOf(t);
    if (list.isNotEmpty) _credits[t.id] = list;
    return list;
  }

  List<Credit> creditsOfKey(String key) {
    final cached = _credits[key];
    if (cached != null) return cached;
    final e = _profile.songs[key];
    final list = e == null
        ? const <Credit>[]
        : _fromCredit(ArtistCredit.parse(e.artist, title: e.name));
    if (list.isNotEmpty) _credits[key] = list;
    return list;
  }

  String artistName(String key) {
    final e = _profile.artists[key];
    if (e != null && e.name.isNotEmpty) return e.name;
    return _names[key] ?? '';
  }

  void rememberNames(Iterable<Credit> credits) {
    for (final c in credits) {
      if (c.name.isNotEmpty) _names.putIfAbsent(c.key, () => c.name);
    }
  }

  Future<void> init() async {
    try {
      final prefs = await SecurePrefs.getInstance();
      final text = prefs.getString(_key);
      if (text != null) {
        Object? decoded;
        try {
          decoded = jsonDecode(text);
        } catch (_) {
          decoded = null;
        }
        final loaded = TasteProfile.fromJson(decoded);
        if (loaded != null) {
          _profile = loaded;
        } else {
          _locked = true;
          debugPrint('taste: the saved profile is left as it is');
        }
      } else if (prefs.isUnreadable(_key)) {
        _locked = true;
        debugPrint('taste: the saved profile could not be read, it is left as it is');
      }
    } catch (e) {
      _locked = true;
      debugPrint('taste: could not read the saved profile: $e');
    }
    _loaded = true;
    PlaylistService.instance.playlists.addListener(_libraryChanged);
    DownloadService.instance.items.addListener(_libraryChanged);
    AppSettings.instance.learnTaste.addListener(_learningChanged);
    WidgetsBinding.instance.addObserver(_Lifecycle(this));
    _seedIfNeeded();
  }

  void _learningChanged() {
    if (AppSettings.instance.learnTaste.value) _seedIfNeeded();
    _notify();
  }

  void _seedIfNeeded() {
    if (!learning || _profile.seeded) return;
    final at = now();
    final history = HistoryService.instance;
    for (final a in history.artists.value) {
      for (final name in ArtistCredit.parse(a.name).main) {
        _profile.seedArtist(artistKey(name), _cut(name), a.plays, a.lastPlayedMs, at);
      }
    }
    var i = 0;
    for (final t in history.tracks.value) {
      if (!t.isPlayable) continue;
      _profile.seedSong(songKey(t), _cut(t.title), _cut(t.artist), at - i * 7200000);
      i++;
    }
    _profile.seeded = true;
    _changed();
  }

  @override
  void listened(Track track, TasteSource source) =>
      _record(TasteEvent.listen, track, source, 1.0);

  @override
  void finished(Track track, TasteSource source) =>
      _record(TasteEvent.finish, track, source, 1.0);

  @override
  void replayed(Track track, TasteSource source) =>
      _record(TasteEvent.replay, track, source, 1.0);

  @override
  void skipped(Track track, TasteSource source, double weight) =>
      _record(TasteEvent.skip, track, source, weight);

  void rejected(Track track) => _record(TasteEvent.reject, track, TasteSource.auto, 1.0);

  void _record(TasteEvent kind, Track track, TasteSource source, double weight) {
    if (!learning || !track.isPlayable) return;
    final credits = creditsOfTrack(track);
    rememberNames(credits);
    _profile.record(
      kind,
      songKey(track),
      credits,
      now(),
      source: source,
      weight: weight,
      title: _cut(track.title),
      artistText: _cut(track.artist),
    );
    _changed();
  }

  bool hideSong(Track t) {
    if (!_loaded || _locked || !t.isPlayable) return false;
    _profile.hideSong(songKey(t), now(), title: _cut(t.title), artistText: _cut(t.artist));
    _changed();
    return true;
  }

  bool hideArtist(String name) {
    final key = artistKey(name);
    if (!_loaded || _locked || key.isEmpty) return false;
    _profile.hideArtist(key, now(), name: _cut(name));
    _changed();
    return true;
  }

  void unhide(String key) {
    if (!_loaded || _locked) return;
    _profile.unhide(key, now());
    _changed();
  }

  bool isHidden(Track t) {
    if (_profile.isSongHidden(songKey(t))) return true;
    for (final c in creditsOfTrack(t)) {
      if (c.share >= 1.0 && _profile.isArtistHidden(c.key)) return true;
    }
    return false;
  }

  double songAffinity(Track t) {
    _ensureState();
    return _profile.songAff(songKey(t), creditsOfTrack(t), now(), _state);
  }

  double skipPoints(String key) {
    _ensureState();
    return _profile.songPoints(key, now(), _state).$2;
  }

  double queueWeight(Track t, int index) {
    final aff = songAffinity(t);
    if (TasteMath.excluded(aff, skipPoints(songKey(t)))) return 0.0;
    final place = index < 5 ? 1.0 : (index < 10 ? 0.5 : 0.25);
    return place * TasteMath.pickWeight(aff);
  }

  List<TasteLine> topArtists(int limit) {
    _ensureState();
    final at = now();
    final keys = <String>{..._profile.artists.keys, ..._state.artistKeys};
    final out = <TasteLine>[];
    for (final k in keys) {
      if (_profile.isArtistHidden(k)) continue;
      final e = _profile.artists[k];
      final fromLibrary = _state.artistPoints(k) > 0;
      if (!fromLibrary && (e == null || e.plays <= 0)) continue;
      final aff = _profile.artistAff(k, at, _state);
      if (aff <= 0) continue;
      final name = artistName(k);
      final plays = e?.plays ?? 0;
      final skips = e?.skips ?? 0;
      final parts = <String>[
        if (plays > 0) plays == 1 ? '1 play' : '$plays plays',
        if (skips > 0) skips == 1 ? '1 skip' : '$skips skips',
        if (fromLibrary) 'in your library',
      ];
      out.add(TasteLine(
        key: k,
        title: name.isEmpty ? k : name,
        subtitle: parts.join(' · '),
        aff: aff,
      ));
    }
    out.sort((a, b) => b.aff.compareTo(a.aff));
    return out.length > limit ? out.sublist(0, limit) : out;
  }

  List<TasteLine> topSongs(int limit) {
    _ensureState();
    final at = now();
    final keys = <String>{..._library.keys};
    _profile.songs.forEach((k, e) {
      if (e.name.isNotEmpty && e.plays > 0) keys.add(k);
    });
    final out = <TasteLine>[];
    for (final k in keys) {
      if (_profile.isSongHidden(k)) continue;
      final e = _profile.songs[k];
      final t = _library[k];
      final title = (e != null && e.name.isNotEmpty) ? e.name : (t?.title ?? '');
      if (title.isEmpty) continue;
      final artist = (e != null && e.artist.isNotEmpty) ? e.artist : (t?.artist ?? '');
      final aff = _profile.songAff(k, creditsOfKey(k), at, _state);
      if (aff <= 0) continue;
      final plays = e?.plays ?? 0;
      out.add(TasteLine(
        key: k,
        title: title,
        subtitle: plays > 1 ? '$artist · $plays plays' : artist,
        aff: aff,
      ));
    }
    out.sort((a, b) => b.aff.compareTo(a.aff));
    return out.length > limit ? out.sublist(0, limit) : out;
  }

  List<TasteLine> lessOften(int limit) {
    _ensureState();
    final at = now();
    final out = <TasteLine>[];
    _profile.artists.forEach((k, e) {
      if (_profile.isArtistHidden(k)) return;
      final aff = _profile.artistAff(k, at, _state);
      if (aff > -_lessOftenBelow) return;
      final name = artistName(k);
      if (name.isEmpty) return;
      out.add(TasteLine(
        key: k,
        title: name,
        subtitle: e.skips > 0
            ? (e.skips == 1 ? 'Artist · 1 skip' : 'Artist · ${e.skips} skips')
            : 'Artist',
        aff: aff,
      ));
    });
    _profile.songs.forEach((k, e) {
      if (e.name.isEmpty || _profile.isSongHidden(k) || _hiddenWithArtist(k)) return;
      final aff = _profile.songAff(k, creditsOfKey(k), at, _state);
      if (aff > -_lessOftenBelow) return;
      out.add(TasteLine(
        key: k,
        title: e.name,
        subtitle: e.artist.isEmpty ? 'Song' : 'Song · ${e.artist}',
        aff: aff,
      ));
    });
    out.sort((a, b) => a.aff.compareTo(b.aff));
    return out.length > limit ? out.sublist(0, limit) : out;
  }

  bool _hiddenWithArtist(String songKey) {
    for (final c in creditsOfKey(songKey)) {
      if (c.share >= 1.0 && _profile.isArtistHidden(c.key)) return true;
    }
    return false;
  }

  List<HiddenLine> hiddenItems() {
    final out = <HiddenLine>[
      for (final e in _profile.hidden.entries)
        HiddenLine(
          key: e.key,
          artist: e.value.artist,
          label: e.value.label.isNotEmpty
              ? e.value.label
              : (e.value.artist ? artistName(e.key) : e.key),
          at: e.value.at,
        ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  void _libraryChanged() {
    _stateDirty = true;
    _libraryRevision++;
    _notify();
  }

  void _ensureState() {
    if (!_stateDirty) return;
    _stateDirty = false;
    final s = _state;
    s.clear();
    _library.clear();
    final fav = PlaylistService.instance.byId(PlaylistService.favouritesId);
    for (final t in fav?.tracks ?? const <Track>[]) {
      if (!t.isPlayable) continue;
      s.liked.add(t.id);
      _remember(t);
    }
    for (final item in DownloadService.instance.items.value.values) {
      final t = item.track;
      if (!t.isPlayable) continue;
      s.downloaded.add(t.id);
      _remember(t);
    }
    for (final p in PlaylistService.instance.userPlaylists) {
      final seen = <String>{};
      for (final t in p.tracks) {
        if (!t.isPlayable || !seen.add(t.id)) continue;
        s.inPlaylists[t.id] = (s.inPlaylists[t.id] ?? 0) + 1;
        _remember(t);
      }
    }
    s.invalidate();
  }

  void _remember(Track t) {
    final credits = creditsOfTrack(t);
    _state.songArtists[t.id] = <String>[
      for (final c in credits)
        if (c.share >= 1.0) c.key,
    ];
    _library[t.id] = t;
    rememberNames(credits);
  }

  void _changed() {
    _dirty = true;
    _saveTimer ??= Timer(_saveAfter, () {
      _saveTimer = null;
      unawaited(_save());
    });
    _notify();
  }

  void _notify() {
    _notifyTimer ??= Timer(const Duration(milliseconds: 400), () {
      _notifyTimer = null;
      revision.value++;
    });
  }

  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    await _save();
  }

  Future<void> _save() async {
    if (_locked || !_dirty || _saving) return;
    _saving = true;
    try {
      _profile.compact(now());
      final text = jsonEncode(_profile.toJson());
      _dirty = false;
      final prefs = await SecurePrefs.getInstance();
      if (!await prefs.setString(_key, text)) {
        _dirty = true;
        _saveTimer ??= Timer(_retryAfter, () {
          _saveTimer = null;
          unawaited(_save());
        });
      }
    } catch (e) {
      _dirty = true;
      debugPrint('taste: could not save the profile: $e');
    } finally {
      _saving = false;
    }
  }

  Future<bool> reset() async {
    if (!_loaded || _locked) return false;
    _saveTimer?.cancel();
    _saveTimer = null;
    final fresh = TasteProfile()..seeded = true;
    final text = jsonEncode(fresh.toJson());
    final prefs = await SecurePrefs.getInstance();
    if (!await prefs.setString(_key, text)) return false;
    _profile = fresh;
    _dirty = false;
    _credits.clear();
    _stateDirty = true;
    _notify();
    return true;
  }
}

class _Lifecycle with WidgetsBindingObserver {
  final TasteService _service;

  _Lifecycle(this._service);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_service.flush());
  }
}
