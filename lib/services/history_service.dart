import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'app_settings.dart';
import 'artist_credit.dart';
import 'secure_prefs.dart';
import '../models/track_model.dart';

class ArtistEntry {
  final String name;
  final int plays;
  final int lastPlayedMs;
  final String imageUrl;

  const ArtistEntry({
    required this.name,
    required this.plays,
    required this.lastPlayedMs,
    required this.imageUrl,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'plays': plays,
        'last': lastPlayedMs,
        'img': imageUrl,
      };

  factory ArtistEntry.fromJson(Map<String, dynamic> j) => ArtistEntry(
        name: (j['name'] ?? '').toString(),
        plays: (j['plays'] as num?)?.toInt() ?? 0,
        lastPlayedMs: (j['last'] as num?)?.toInt() ?? 0,
        imageUrl: (j['img'] ?? '').toString(),
      );
}

class HistoryService {
  HistoryService._();
  static final HistoryService instance = HistoryService._();

  static const String _key = 'play_history';
  static const String _fullKey = 'play_history_full';
  static const String _artistKey = 'artist_stats';
  static const int _maxArtists = 100;

  static const int _headSize = 30;

  final ValueNotifier<List<Track>> tracks = ValueNotifier<List<Track>>(const []);

  final ValueNotifier<List<ArtistEntry>> artists =
      ValueNotifier<List<ArtistEntry>>(const []);

  Future<void> init() async {
    final prefs = await SecurePrefs.getInstance();
    final out = <Track>[];
    final seen = <String>{};
    final saved = [
      ...?prefs.getStringList(_key),
      ...?prefs.getStringList(_fullKey),
    ];
    for (final s in saved) {
      try {
        final t = Track.fromJson(json.decode(s) as Map<String, dynamic>);
        if (seen.add(t.id)) out.add(t);
      } catch (_) {}
    }
    tracks.value = out;

    final stats = <ArtistEntry>[];
    for (final s in prefs.getStringList(_artistKey) ?? const <String>[]) {
      try {
        stats.add(ArtistEntry.fromJson(json.decode(s) as Map<String, dynamic>));
      } catch (_) {}
    }
    final folded = _fold(stats);
    artists.value = folded.list;
    if (folded.changed) {
      try {
        await prefs.setStringList(
          _artistKey,
          folded.list.map((a) => json.encode(a.toJson())).toList(),
        );
      } catch (_) {}
    }
  }

  static List<ArtistEntry> _sorted(List<ArtistEntry> list) {
    final copy = [...list];
    copy.sort((a, b) {
      final byPlays = b.plays.compareTo(a.plays);
      return byPlays != 0 ? byPlays : b.lastPlayedMs.compareTo(a.lastPlayedMs);
    });
    return copy;
  }

  static final RegExp _noise = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

  static String _id(String name) {
    final id = name.toLowerCase().replaceAll(_noise, '');
    return id.isEmpty ? name.trim().toLowerCase() : id;
  }

  static final Map<String, List<String>> _credited = <String, List<String>>{};

  static List<String> creditedTo(Track t) {
    final key = '${t.artist}\u0001${t.title}';
    final known = _credited[key];
    if (known != null) return known;
    final leads = ArtistCredit.leads(t.artist, title: t.title);
    final raw = t.artist.trim();
    final names = List<String>.unmodifiable(
      leads.isNotEmpty ? leads : (raw.isEmpty ? const <String>[] : <String>[raw]),
    );
    if (_credited.length >= 2000) _credited.clear();
    _credited[key] = names;
    return names;
  }

  static bool isBy(Track t, String artist) {
    final id = _id(artist);
    if (id.isEmpty) return false;
    if (t.artist.trim().toLowerCase() == artist.trim().toLowerCase()) return true;
    return creditedTo(t).any((n) => _id(n) == id);
  }

  static ({List<ArtistEntry> list, bool changed}) _fold(List<ArtistEntry> stored) {
    final merged = <String, ArtistEntry>{};
    final plain = <String>{};
    final loose = <ArtistEntry>[];
    var changed = false;
    for (final e in stored) {
      final names = ArtistCredit.parse(e.name).main;
      if (names.isEmpty) {
        loose.add(e);
        continue;
      }
      final alone = names.length == 1 && _id(names.first) == _id(e.name);
      if (!alone) changed = true;
      for (final n in names) {
        final id = _id(n);
        final have = merged[id];
        if (have == null) {
          merged[id] = ArtistEntry(
            name: alone ? e.name : n,
            plays: e.plays,
            lastPlayedMs: e.lastPlayedMs,
            imageUrl: e.imageUrl,
          );
          if (alone) plain.add(id);
          continue;
        }
        changed = true;
        final newer = e.lastPlayedMs > have.lastPlayedMs;
        final picture = newer
            ? (e.imageUrl.isNotEmpty ? e.imageUrl : have.imageUrl)
            : (have.imageUrl.isNotEmpty ? have.imageUrl : e.imageUrl);
        final own = alone && plain.add(id);
        merged[id] = ArtistEntry(
          name: own ? e.name : have.name,
          plays: have.plays + e.plays,
          lastPlayedMs: newer ? e.lastPlayedMs : have.lastPlayedMs,
          imageUrl: picture,
        );
      }
    }
    return (list: _sorted([...merged.values, ...loose]), changed: changed);
  }

  Future<void> add(Track t) async {
    final list = [t, ...tracks.value.where((x) => x.id != t.id)];
    final cap = _capFor(tracks.value.length);
    if (list.length > cap) list.removeRange(cap, list.length);
    tracks.value = list;

    _countArtists(creditedTo(t), t.imageUrl);

    await _persist();
  }

  int _capFor(int length) {
    final settings = AppSettings.instance;
    final size = settings.historySize.value;
    if (settings.historySizeKnown || size > length) return size;
    return length;
  }

  Future<void> fit() async {
    final list = tracks.value;
    final cap = _capFor(list.length);
    if (list.length <= cap) return;
    tracks.value = list.sublist(0, cap);
    await _persist();
  }

  Future<void> _persist() async {
    final prefs = await SecurePrefs.getInstance();
    final all = tracks.value.map((x) => json.encode(x.toJson())).toList();
    final split = all.length > _headSize;
    if (split) await prefs.setStringList(_fullKey, all);
    await prefs.setStringList(_key, split ? all.sublist(0, _headSize) : all);
    if (!split && prefs.containsKey(_fullKey)) await prefs.remove(_fullKey);
    await prefs.setStringList(
      _artistKey,
      artists.value.map((a) => json.encode(a.toJson())).toList(),
    );
  }

  bool contains(String trackId) => tracks.value.any((t) => t.id == trackId);

  Future<void> restore(Track t, int index) async {
    if (contains(t.id)) return;
    final list = [...tracks.value];
    list.insert(index.clamp(0, list.length), t);
    tracks.value = list;
    _countArtists(creditedTo(t), t.imageUrl);
    await _persist();
  }

  Future<void> remove(String trackId) async {
    final i = tracks.value.indexWhere((t) => t.id == trackId);
    if (i < 0) return;
    final t = tracks.value[i];
    tracks.value = [...tracks.value]..removeAt(i);

    final ids = {for (final n in creditedTo(t)) _id(n)};
    if (ids.isNotEmpty) {
      final list = <ArtistEntry>[];
      for (final a in artists.value) {
        if (!ids.contains(_id(a.name))) {
          list.add(a);
        } else if (a.plays > 1) {
          list.add(ArtistEntry(
            name: a.name,
            plays: a.plays - 1,
            lastPlayedMs: a.lastPlayedMs,
            imageUrl: a.imageUrl,
          ));
        }
      }
      artists.value = _sorted(list);
    }
    await _persist();
  }

  void _countArtists(List<String> names, String imageUrl) {
    if (names.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = [...artists.value];
    for (final name in names) {
      final id = _id(name);
      final i = list.indexWhere((a) => _id(a.name) == id);
      if (i >= 0) {
        final a = list[i];
        list[i] = ArtistEntry(
          name: a.name,
          plays: a.plays + 1,
          lastPlayedMs: now,
          imageUrl: imageUrl.isNotEmpty ? imageUrl : a.imageUrl,
        );
      } else {
        list.add(ArtistEntry(name: name, plays: 1, lastPlayedMs: now, imageUrl: imageUrl));
      }
    }
    var sorted = _sorted(list);
    if (sorted.length > _maxArtists) sorted = sorted.sublist(0, _maxArtists);
    artists.value = sorted;
  }

  Future<void> clear() async {
    tracks.value = const [];
    artists.value = const [];
    final prefs = await SecurePrefs.getInstance();
    await prefs.remove(_key);
    await prefs.remove(_fullKey);
    await prefs.remove(_artistKey);
  }
}
