import 'package:flutter/foundation.dart';

import '../theme/accent.dart';
import '../theme/look.dart';
import 'secure_prefs.dart';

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
  static const String _accentKey = 'set_accent';
  static const String _lookKey = 'set_look';
  static const String _glassKey = 'set_glass';

  static const int _historyMin = 5;
  static const int _historyMax = 1000;
  static const int defaultHistory = 30;
  static const int defaultMixCount = 15;
  static const int defaultMixSongs = 50;
  static const double defaultGlass = 0.55;

  static const List<int> historyChoices = [10, 20, 30, 50, 100, 200];
  static const List<int> mixCountChoices = [3, 6, 10, 15, 20, 30];
  static const List<int> mixSongChoices = [10, 20, 30, 50, 75, 100];

  final ValueNotifier<bool> discordPresence = ValueNotifier<bool>(true);
  final ValueNotifier<bool> lyricsAuto = ValueNotifier<bool>(false);
  final ValueNotifier<int> historySize = ValueNotifier<int>(defaultHistory);
  final ValueNotifier<int> mixCount = ValueNotifier<int>(defaultMixCount);
  final ValueNotifier<int> mixSongs = ValueNotifier<int>(defaultMixSongs);

  final ValueNotifier<bool> learnTaste = ValueNotifier<bool>(true);
  final ValueNotifier<bool> recommendations = ValueNotifier<bool>(true);

  final ValueNotifier<AppAccent> accent = ValueNotifier<AppAccent>(AppAccent.standard);
  final ValueNotifier<AppLook> look = ValueNotifier<AppLook>(AppLook.classic);
  final ValueNotifier<double> glass = ValueNotifier<double>(defaultGlass);

  bool _historySizeKnown = false;

  bool get historySizeKnown => _historySizeKnown;

  Future<void> init() async {
    try {
      final prefs = await SecurePrefs.getInstance();
      discordPresence.value = prefs.getBool(_discordKey) ?? true;
      lyricsAuto.value = prefs.getBool(_lyricsKey) ?? false;
      learnTaste.value = prefs.getBool(_learnKey) ?? true;
      recommendations.value = prefs.getBool(_recsKey) ?? true;
      accent.value = AppAccent.byId(prefs.getString(_accentKey));
      look.value = AppLook.byId(prefs.getString(_lookKey));
      final savedGlass = double.tryParse(prefs.getString(_glassKey) ?? '');
      if (savedGlass != null && savedGlass.isFinite) {
        glass.value = savedGlass.clamp(0.0, 1.0).toDouble();
      }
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

  Future<bool> setAccent(AppAccent choice) async {
    accent.value = choice;
    try {
      return await (await SecurePrefs.getInstance()).setString(_accentKey, choice.id);
    } catch (e) {
      debugPrint('settings: could not save $_accentKey: $e');
      return false;
    }
  }

  Future<bool> setGlass(double level) async {
    final value = level.isFinite ? level.clamp(0.0, 1.0).toDouble() : defaultGlass;
    glass.value = value;
    try {
      return await (await SecurePrefs.getInstance())
          .setString(_glassKey, value.toStringAsFixed(2));
    } catch (e) {
      debugPrint('settings: could not save $_glassKey: $e');
      return false;
    }
  }

  Future<bool> setLook(AppLook choice) async {
    look.value = choice;
    try {
      return await (await SecurePrefs.getInstance()).setString(_lookKey, choice.id);
    } catch (e) {
      debugPrint('settings: could not save $_lookKey: $e');
      return false;
    }
  }

  Future<bool> setMixCount(int count) {
    mixCount.value = count;
    return _saveInt(_mixCountKey, count);
  }

  Future<bool> setMixSongs(int count) {
    mixSongs.value = count;
    return _saveInt(_mixSongsKey, count);
  }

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
