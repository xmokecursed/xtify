import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'app_settings.dart';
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

  // The longest list that versions before 3.6.0 keep. A longer history is
  // saved twice: the newest songs under the old name, and the whole list under
  // a new one. An older version only ever sees and cuts the first copy, and
  // the whole list is waiting when the newer version is installed again. Both
  // are joined when the history is loaded, and a song that is in both is listed
  // once.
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
    artists.value = _sorted(stats);
  }

  static List<ArtistEntry> _sorted(List<ArtistEntry> list) {
    final copy = [...list];
    copy.sort((a, b) {
      final byPlays = b.plays.compareTo(a.plays);
      return byPlays != 0 ? byPlays : b.lastPlayedMs.compareTo(a.lastPlayedMs);
    });
    return copy;
  }

  Future<void> add(Track t) async {
    final list = [t, ...tracks.value.where((x) => x.id != t.id)];
    final cap = _capFor(tracks.value.length);
    if (list.length > cap) list.removeRange(cap, list.length);
    tracks.value = list;

    final name = t.artist.trim();
    if (name.isNotEmpty) _countArtist(name, t.imageUrl);

    await _persist();
  }

  // The size chosen in Settings. While that choice could not be read, the
  // list keeps the length it has now, so it is never cut below that and it
  // does not grow either.
  int _capFor(int length) {
    final settings = AppSettings.instance;
    final size = settings.historySize.value;
    if (settings.historySizeKnown || size > length) return size;
    return length;
  }

  // Applies a smaller size at once. Settings calls it after the new size was
  // saved and the person agreed to lose the oldest entries.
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
    // The whole list goes first, then the short one that older versions read,
    // and the whole list is only removed once everything is in the short one.
    // At every moment each song is in at least one of them, so if Xtify stops
    // in between, a few songs are listed twice and joined again at the next
    // start, instead of being lost.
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
    final name = t.artist.trim();
    if (name.isNotEmpty) _countArtist(name, t.imageUrl);
    await _persist();
  }

  Future<void> remove(String trackId) async {
    final i = tracks.value.indexWhere((t) => t.id == trackId);
    if (i < 0) return;
    final t = tracks.value[i];
    tracks.value = [...tracks.value]..removeAt(i);

    final name = t.artist.trim().toLowerCase();
    if (name.isNotEmpty) {
      final list = <ArtistEntry>[];
      for (final a in artists.value) {
        if (a.name.toLowerCase() != name) {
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

  void _countArtist(String name, String imageUrl) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final list = [...artists.value];
    final i = list.indexWhere((a) => a.name.toLowerCase() == name.toLowerCase());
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
