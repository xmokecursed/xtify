import 'package:flutter/foundation.dart';

import 'secure_prefs.dart';

// The choices made in Settings. Each choice is saved on its own, under a name
// that older versions of Xtify do not use, so an older version just ignores
// them and a choice that cannot be read falls back to what Xtify always did.
// The auto queue choice is not here: it already has its own place in
// AutoQueueSettings and Settings shows that one.
class AppSettings {
  AppSettings._();
  static final AppSettings instance = AppSettings._();

  static const String _discordKey = 'set_discord';
  static const String _lyricsKey = 'set_lyrics_auto';
  static const String _historyKey = 'set_history_max';
  static const String _mixCountKey = 'set_mix_count';
  static const String _mixSongsKey = 'set_mix_songs';
  static const String _learnKey = 'set_taste_learn';
  static const String _recsKey = 'set_taste_recs';

  static const int _historyMin = 5;
  static const int _historyMax = 1000;
  static const int defaultHistory = 30;
  static const int defaultMixCount = 15;
  static const int defaultMixSongs = 50;

  static const List<int> historyChoices = [10, 20, 30, 50, 100, 200];
  static const List<int> mixCountChoices = [3, 6, 10, 15, 20, 30];
  static const List<int> mixSongChoices = [10, 20, 30, 50, 75, 100];

  final ValueNotifier<bool> discordPresence = ValueNotifier<bool>(true);
  final ValueNotifier<bool> lyricsAuto = ValueNotifier<bool>(false);
  final ValueNotifier<int> historySize = ValueNotifier<int>(defaultHistory);
  final ValueNotifier<int> mixCount = ValueNotifier<int>(defaultMixCount);
  final ValueNotifier<int> mixSongs = ValueNotifier<int>(defaultMixSongs);

  // Learning from what is played, skipped, liked and downloaded, and the
  // recommendations on Home. Both are on unless the person turns them off.
  final ValueNotifier<bool> learnTaste = ValueNotifier<bool>(true);
  final ValueNotifier<bool> recommendations = ValueNotifier<bool>(true);

  bool _historySizeKnown = false;

  // False until the saved history size was read, or was never saved. While it
  // is false the history is never cut down, because the size in use is only a
  // default and a longer list saved by the person must not be trimmed by it.
  bool get historySizeKnown => _historySizeKnown;

  Future<void> init() async {
    try {
      final prefs = await SecurePrefs.getInstance();
      discordPresence.value = prefs.getBool(_discordKey) ?? true;
      lyricsAuto.value = prefs.getBool(_lyricsKey) ?? false;
      learnTaste.value = prefs.getBool(_learnKey) ?? true;
      recommendations.value = prefs.getBool(_recsKey) ?? true;
      mixCount.value = _number(prefs, _mixCountKey, defaultMixCount, 1, 50);
      mixSongs.value = _number(prefs, _mixSongsKey, defaultMixSongs, 5, 200);
      historySize.value =
          _number(prefs, _historyKey, defaultHistory, _historyMin, _historyMax);
      final saved = prefs.getInt(_historyKey);
      _historySizeKnown = !prefs.isUnreadable(_historyKey) &&
          (!prefs.containsKey(_historyKey) ||
              (saved != null && saved >= _historyMin && saved <= _historyMax));
    } catch (e) {
      debugPrint('settings: could not read them, using the defaults: $e');
    }
  }

  static int _number(SecurePrefs prefs, String key, int fallback, int min, int max) {
    final value = prefs.getInt(key);
    return value != null && value >= min && value <= max ? value : fallback;
  }

  Future<bool> setDiscordPresence(bool on) {
    discordPresence.value = on;
    return _saveBool(_discordKey, on);
  }

  Future<bool> setLyricsAuto(bool on) {
    lyricsAuto.value = on;
    return _saveBool(_lyricsKey, on);
  }

  Future<bool> setLearnTaste(bool on) {
    learnTaste.value = on;
    return _saveBool(_learnKey, on);
  }

  Future<bool> setRecommendations(bool on) {
    recommendations.value = on;
    return _saveBool(_recsKey, on);
  }

  Future<bool> setMixCount(int count) {
    mixCount.value = count;
    return _saveInt(_mixCountKey, count);
  }

  Future<bool> setMixSongs(int count) {
    mixSongs.value = count;
    return _saveInt(_mixSongsKey, count);
  }

  // The size only counts as known when it was saved. The history is cut down
  // by the caller after a true answer, never before.
  Future<bool> setHistorySize(int size) async {
    final saved = await _saveInt(_historyKey, size);
    if (!saved) return false;
    historySize.value = size;
    _historySizeKnown = true;
    return true;
  }

  Future<bool> _saveBool(String key, bool value) async {
    try {
      return await (await SecurePrefs.getInstance()).setBool(key, value);
    } catch (e) {
      debugPrint('settings: could not save $key: $e');
      return false;
    }
  }

  Future<bool> _saveInt(String key, int value) async {
    try {
      return await (await SecurePrefs.getInstance()).setInt(key, value);
    } catch (e) {
      debugPrint('settings: could not save $key: $e');
      return false;
    }
  }
}
