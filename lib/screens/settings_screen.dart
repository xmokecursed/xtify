import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../desktop/desktop_scope.dart' show isDesktopPlatform;
import '../models/playlist_model.dart';
import '../services/app_settings.dart';
import '../services/audio_service.dart';
import '../services/auto_queue_settings.dart';
import '../services/backup_service.dart';
import '../services/cookie_service.dart';
import '../services/debug_log.dart';
import '../services/download_service.dart';
import '../services/history_service.dart';
import '../services/playlist_service.dart';
import '../services/recommendation_service.dart';
import '../services/taste_service.dart';
import '../services/update_service.dart' show versionFromPubspec;
import '../services/vault.dart';
import '../theme/app_theme.dart';
import '../widgets/download_widgets.dart' show showDownloadFolderSheet;
import '../widgets/player_sheet.dart';
import '../widgets/settings_widgets.dart';
import 'taste_screen.dart';
import 'youtube_login_screen.dart';

const String _infoAccent =
    'The colour Xtify uses for what is selected or playing: the tab you are on, the '
    'song that plays, switches, buttons and the progress of a download. White keeps '
    'Xtify black and white, like it has always been. Every colour is picked so that '
    'words on it stay easy to read on black. '
    'Cost: nothing. Only the name of the colour is saved, encrypted like your other '
    'settings.';

const String _infoLook =
    'Classic is the normal Xtify look. Rack, Studio and Glass are experimental looks. '
    'Rack has graphite panels, thin lines and small lights, like audio gear. '
    'Studio has square covers, smaller text, grouped lists and a floating player. '
    'Glass has frosted floating bars over black and rounder shapes. '
    'They may have rough edges, and you can switch back at any time. Nothing in the '
    'app changes except how it looks. '
    'Cost: nothing. Only the name of the design is saved, encrypted like your other '
    'settings.';

const String _infoGlass =
    'Sets how see-through the floating bars and panels are. Clear lets more of the '
    'picture behind them show through. Tinted is darker and easier to read. '
    'Cost: nothing. Only how things look changes, and the setting is saved, '
    'encrypted like your other settings.';

const String _infoAutoQueue =
    'Chooses what Xtify adds when your queue and playlist run out. '
    'Similar songs follows the style of the song that is playing. '
    'Same artist stays with the artist you started from. '
    'The refresh button next to that song in Up next swaps it for another one, '
    'and it is not picked again until you start a song yourself. '
    'Cost: nothing extra, both ask YouTube Music for songs in the same way, '
    'and the refresh button uses songs that were already found.';

const String _infoLyrics =
    'Loads lyrics by itself whenever the lyrics card or page is on screen, '
    'so you never have to tap Show lyrics. '
    'Cost: one small request to lrclib.net for each song shown. It receives the '
    'title, artist and length of the song, and your IP address like any website does. '
    'Lyrics that are already saved are used first.';

const String _infoLearn =
    'Xtify notes what you play, skip, like, download and add to playlists, and gives '
    'songs and artists points for it. Listening, liking and downloading add points, '
    'skipping takes points away, and old points fade over weeks, so it follows your '
    'taste as it changes. The auto queue uses the points to pick songs you are more '
    'likely to enjoy, and the suggestions on Home are made from them. '
    'Cost: nothing you will notice. A small list of points is saved encrypted on this '
    'device and is never sent anywhere. Turning this off keeps what was learned but '
    'stops adding to it and stops using it for the auto queue. Not interested keeps '
    'working either way.';

const String _infoRecs =
    'Shows Artists you may like and Songs you may like on Home: artists and songs that '
    'are close to what you play but that you have not played yet. Not interested on a '
    'suggestion removes it, and it is not suggested again. '
    'Cost: new lists are made at most every 12 hours, or once an hour after you add '
    'or remove songs in your library. Each time Xtify asks YouTube Music for songs '
    'similar to at most 6 of the songs you like most, and reuses what it found for 14 '
    'days. Only the song IDs are sent, like when you play a song, and nothing about '
    'your points. Turning this off hides the lists and stops those requests.';

const String _infoTaste =
    'Shows what Xtify has learned: the artists and songs with the most points, what '
    'comes up less often, and the songs and artists you said you are not interested in. '
    'You can allow those again there.';

const String _infoResetTaste =
    'Forgets the points Xtify collected from your plays and skips, and the songs and '
    'artists you said you are not interested in. The suggestions on Home are made '
    'again. Favourites, playlists, downloads and your listening history are not '
    'touched, and clearing the listening history does not clear this. Songs you liked, '
    'downloaded or put in playlists still count, because that is read from your '
    'library. It cannot be undone.';

const String _infoHistory =
    'How many songs Recently played remembers. The artist mixes on Home start from '
    'these songs too. '
    'Cost: a longer list takes a little more storage and a little more work each time '
    'a song starts. Choosing a smaller number removes the oldest entries, after asking '
    'you. Playlists and downloads are never touched.';

const String _infoMixCount =
    'How many artist mixes Home builds, for the artists you played at least twice, '
    'most played first. '
    'Cost: each mix needs a request to YouTube Music and is rebuilt every 12 hours, '
    'so more mixes use more data and battery. Showing fewer mixes never deletes '
    'anything you saved.';

const String _infoMixSongs =
    'The most songs one mix can hold. A mix can only be as long as the songs YouTube '
    'Music lists for the artist plus the songs you played, so very high numbers may '
    'change little. '
    'Cost: when you choose a larger number the mixes are rebuilt once, which needs a '
    'request per artist. A smaller number shortens them right away.';

const String _infoClear =
    'Removes Recently played, your artists list and the mixes made from them. '
    'Playlists, favourites and downloads are not touched. It cannot be undone, but '
    'the lists start filling again as you play songs.';

const String _infoFolder =
    'Where new downloads are saved. Songs you already downloaded stay where they are. '
    'Cost: storage space on this device. Downloaded songs and covers are normal files '
    'and are not encrypted, so other programs that can read that folder can play them.';

const String _infoYoutube =
    'Signing in lets Xtify play songs that YouTube would otherwise refuse, like '
    'age-restricted songs or when YouTube asks you to prove you are not a bot. '
    'The sign-in is saved encrypted on this device and used only to talk to YouTube. '
    'Signing out deletes it.';

const String _infoDiscord =
    'Shows the song you are playing on your Discord profile. '
    'Cost: while it is on, Xtify keeps a small connection to the Discord app on this '
    'computer and sends it the song title, artist, cover and playback time each time '
    'something changes. Turning it off closes that connection and removes the activity.';

const String _infoSave =
    'Saves Favourites and your playlists as one file, and you choose where it goes. '
    'Only the song lists are saved, never the downloaded files, history, taste points, '
    'settings or your YouTube sign-in. Lock the file with a passphrase to keep it private: a file '
    'without one is plain text that any program can read. If you forget the passphrase, '
    'that file cannot be opened, but your playlists in Xtify are not affected.';

const String _infoAdd =
    'Adds the playlists from a file that was saved here. Playlists you already have '
    'keep their names and only get the songs they were missing. Nothing is deleted or '
    'replaced. A locked file asks for its passphrase first.';

const String _infoStorage =
    'Your playlists, history, settings, YouTube sign-in and the activity log are saved '
    'encrypted, with a key that the device keeps safe (Android Keystore or Windows data '
    'protection). Not encrypted: downloaded songs and covers, cached pictures and saved '
    'lyrics. This keeps other apps and copied files out. On a computer, a program that '
    'already runs as you can still ask Windows for the key.';

const String _infoDebug =
    'Copies a report for bug reports: the app version, your device and system version, '
    'the state of the saved data and the recent activity log. Xtify hides cookies and '
    'tokens in it. The log is saved encrypted on this device, but the copy on your '
    'clipboard is plain text, so paste it only where you trust the reader.';

String _n(int count, String one, [String? many]) =>
    count == 1 ? '1 $one' : '$count ${many ?? '${one}s'}';

const double _pageWidth = 760;

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AppSettings _s = AppSettings.instance;
  bool _busy = false;
  String _version = '';

  @override
  void initState() {
    super.initState();
    _readVersion();
  }

  Future<void> _readVersion() async {
    try {
      final v = versionFromPubspec(await rootBundle.loadString('pubspec.yaml'));
      if (mounted && v != null) setState(() => _version = v);
    } catch (_) {}
  }

  void _say(String text) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  void _setBusy(bool value) {
    if (mounted && _busy != value) setState(() => _busy = value);
  }

  Future<void> _remember(Future<bool> saved) async {
    if (await saved) return;
    _say('Could not save this setting. It goes back to what it was when Xtify restarts.');
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
  }) async {
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(title),
        content: Text(message, style: const TextStyle(fontSize: 14, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  static List<int> _withCurrent(List<int> choices, int current) =>
      {...choices, current}.toList()..sort();

  Future<void> _pickHistory(int size) async {
    final have = HistoryService.instance.tracks.value.length;
    if (size < have) {
      final ok = await _confirm(
        title: 'Keep only the last $size songs?',
        message: 'Recently played holds ${_n(have, 'song')} now. The oldest '
            '${have - size} will be removed from it. Your playlists, downloads and '
            'favourites are not touched. This cannot be undone.',
        action: 'Remove them',
      );
      if (!ok || !mounted) return;
    }
    final saved = await _s.setHistorySize(size);
    if (!saved) {
      _say('Could not save this setting, so nothing was changed.');
      return;
    }
    await HistoryService.instance.fit();
  }

  Future<void> _resetTaste() async {
    final taste = TasteService.instance;
    if (taste.locked) {
      _say('A newer version of Xtify saved this data, so this version leaves it alone.');
      return;
    }
    final ok = await _confirm(
      title: 'Reset your taste profile?',
      message: 'Xtify forgets the points it collected from your plays and skips, and '
          'the songs and artists you said you are not interested in. The suggestions '
          'on Home are made again. Favourites, playlists, downloads and your listening '
          'history are not touched, and songs you liked or downloaded still count. '
          'This cannot be undone.',
      action: 'Reset',
    );
    if (!ok || !mounted) return;
    if (!await taste.reset()) {
      _say('Could not reset it right now. Nothing was changed.');
      return;
    }
    await RecommendationService.instance.reset();
    RecommendationService.instance.maybeRefresh();
    _say('Taste profile reset.');
  }

  Future<void> _clearHistory() async {
    final ok = await _confirm(
      title: 'Clear your listening history?',
      message: 'This removes Recently played, your artists list and the mixes made from '
          'them. Your playlists, downloads and favourites are not touched. This cannot '
          'be undone.',
      action: 'Clear',
    );
    if (!ok || !mounted) return;
    await HistoryService.instance.clear();
    _say('Listening history cleared.');
  }

  Future<void> _signIn() async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(builder: (_) => const YoutubeLoginScreen()),
    );
    if (ok == true) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(const SnackBar(content: Text('Signed in to YouTube.')));
    }
  }

  Future<void> _signOut() async {
    final ok = await _confirm(
      title: 'Sign out of YouTube?',
      message: 'Xtify deletes the saved sign-in from this device. Songs that need a '
          'signed-in account may stop playing until you sign in again.',
      action: 'Sign out',
    );
    if (!ok || !mounted) return;
    try {
      await CookieService.instance.signOut();
      _say('Signed out of YouTube.');
    } catch (e) {
      debugPrint('settings: sign out failed: $e');
      _say('Could not sign out. Nothing was changed.');
    }
  }

  Future<void> _copyDebug() async {
    try {
      await DebugLog.copy();
      _say('Debug info copied. Paste it in your bug report.');
    } catch (e) {
      debugPrint('settings: copying the debug info failed: $e');
      _say('Could not copy the debug info.');
    }
  }

  Future<void> _export() async {
    if (_busy) return;
    final lists = BackupService.playlistsToSave();
    final songs = BackupService.songsIn(lists);
    if (songs == 0) {
      _say('There are no songs in your playlists to save yet.');
      return;
    }
    final choice = await showDialog<_ExportChoice>(
      context: context,
      builder: (_) => _ExportDialog(playlists: lists.length, songs: songs),
    );
    if (choice == null || !mounted) return;
    _setBusy(true);
    try {
      final locked = choice.passphrase != null;
      final bytes = await BackupService.pack(lists, passphrase: choice.passphrase);
      final where = await FilePicker.saveFile(
        fileName: BackupService.fileName(locked: locked),
        bytes: bytes,
        mimeType: locked ? 'application/octet-stream' : 'application/json',
        dialogTitle: 'Save your playlists',
      );
      _say(where == null
          ? 'Nothing was saved.'
          : 'Saved ${_n(lists.length, 'playlist')} with ${_n(songs, 'song')}.');
    } on BackupException catch (e) {
      _say(e.message);
    } catch (e) {
      debugPrint('backup: saving the file failed: $e');
      _say('Could not save the file.');
    } finally {
      _setBusy(false);
    }
  }

  static Future<Uint8List> _read(PlatformFile file) async {
    const tooBig = BackupException('This file is too big to be a playlist backup.');
    final size = await file.length();
    if (size != null && size > BackupService.maxBytes) throw tooBig;
    final out = BytesBuilder();
    await for (final chunk in file.readAsByteStream()) {
      out.add(chunk);
      if (out.length > BackupService.maxBytes) throw tooBig;
    }
    return out.takeBytes();
  }

  Future<List<Playlist>?> _unlock(Uint8List bytes) async {
    String? passphrase;
    while (mounted) {
      try {
        _setBusy(true);
        return await BackupService.unpack(bytes, passphrase: passphrase);
      } on BackupNeedsPassphrase {
        _setBusy(false);
        passphrase = await _askPassphrase(retry: false);
      } on BackupWrongPassphrase {
        _setBusy(false);
        passphrase = await _askPassphrase(retry: true);
      } finally {
        _setBusy(false);
      }
      if (passphrase == null) return null;
    }
    return null;
  }

  Future<String?> _askPassphrase({required bool retry}) {
    if (!mounted) return Future<String?>.value(null);
    return showDialog<String>(
      context: context,
      builder: (_) => _PassphraseDialog(retry: retry),
    );
  }

  Future<void> _import() async {
    if (_busy) return;
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(dialogTitle: 'Choose a playlist backup');
    } catch (e) {
      debugPrint('backup: the file picker failed: $e');
      _say('Could not open the file picker.');
      return;
    }
    if (picked == null || !mounted) return;
    try {
      _setBusy(true);
      final bytes = await _read(picked);
      _setBusy(false);
      final found = await _unlock(bytes);
      if (found == null || !mounted) return;
      final ok = await _confirm(
        title: 'Add these playlists?',
        message: '${_n(found.length, 'playlist')} with '
            '${_n(BackupService.songsIn(found), 'song')}. Playlists you already have keep '
            'their names and only get the songs they were missing. Nothing is deleted '
            'or replaced.',
        action: 'Add',
      );
      if (!ok || !mounted) return;
      final done = await PlaylistService.instance.importAll(found);
      if (done == null) {
        _say('Nothing was added: your playlists could not be saved right now.');
      } else if (done.playlists == 0 && done.songs == 0) {
        _say('Everything in this file is already in your library.');
      } else {
        _say('Added ${_n(done.playlists, 'playlist')} and ${_n(done.songs, 'song')}.');
      }
    } on BackupException catch (e) {
      _say(e.message);
    } catch (e) {
      debugPrint('backup: reading the file failed: $e');
      _say('Could not read that file.');
    } finally {
      _setBusy(false);
      await _forgetPickedCopy();
    }
  }

  static Future<void> _forgetPickedCopy() async {
    try {
      await FilePicker.clearTemporaryFiles();
    } catch (e) {
      debugPrint('backup: could not remove the temporary copy: $e');
    }
  }

  static String _storageStatus(Vault vault, List<String> notes) {
    final summary = vault.summary;
    final keeper = summary.contains('windows-dpapi')
        ? 'Windows data protection'
        : summary.contains('android-keystore')
            ? 'the Android Keystore'
            : 'this device';
    final text = switch (vault.state) {
      VaultState.on => 'Encrypted. The key is kept by $keeper.',
      VaultState.off => 'Not encrypted: this device did not give Xtify a key, so your '
          'data is saved as normal files.',
      VaultState.locked => 'Locked: Xtify could not unlock your saved data. Nothing was '
          'deleted or changed.',
      VaultState.starting => 'Starting.',
    };
    if (notes.isEmpty) return text;
    return '$text ${_n(notes.length, 'notice')} about saved data, shown at the top '
        'of the app.';
  }

  Widget _appearance() {
    return ValueListenableBuilder<AppLook>(
      valueListenable: _s.look,
      builder: (context, look, _) => SettingsGroup(
        title: 'Appearance',
        children: [
          SettingRow(
            title: 'Design',
            subtitle:
                'Classic is the usual look. Rack, Studio and Glass are experimental.',
            info: _infoLook,
            below: OptionPills<AppLook>(
              options: AppLook.values,
              selected: look,
              label: (choice) => choice.name,
              onPick: (choice) => _remember(_s.setLook(choice)),
            ),
          ),
          if (look == AppLook.glass)
            SettingRow(
              title: 'Glass',
              subtitle: 'How see-through bars and panels are.',
              info: _infoGlass,
              below: Row(
                children: [
                  const Text(
                    'Clear',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                  ),
                  Expanded(
                    child: ValueListenableBuilder<double>(
                      valueListenable: _s.glass,
                      builder: (context, level, _) => Slider(
                        value: level,
                        onChanged: (value) => _s.glass.value = value,
                        onChangeEnd: (value) => _remember(_s.setGlass(value)),
                      ),
                    ),
                  ),
                  const Text(
                    'Tinted',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ValueListenableBuilder<AppAccent>(
            valueListenable: _s.accent,
            builder: (context, accent, _) => SettingRow(
              title: 'Accent colour',
              subtitle: 'White keeps Xtify black and white.',
              info: _infoAccent,
              below: AccentPicker(
                selected: accent,
                onPick: (choice) => _remember(_s.setAccent(choice)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _playback() {
    return SettingsGroup(
      title: 'Playback',
      children: [
        ValueListenableBuilder<AutoQueueMode>(
          valueListenable: AutoQueueSettings.instance.mode,
          builder: (context, mode, _) => SettingRow(
            title: 'Auto queue',
            subtitle: 'What plays when your queue and playlist run out.',
            info: _infoAutoQueue,
            below: OptionPills<AutoQueueMode>(
              options: AutoQueueMode.values,
              selected: mode,
              label: (m) => m == AutoQueueMode.similar ? 'Similar songs' : 'Same artist',
              onPick: (m) => XtifyAudioHandler.instance.setAutoQueueMode(m),
            ),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: _s.lyricsAuto,
          builder: (context, on, _) => SettingSwitchRow(
            title: 'Always load lyrics',
            subtitle: 'No need to tap Show lyrics for every song.',
            info: _infoLyrics,
            value: on,
            onChanged: (value) => _remember(_s.setLyricsAuto(value)),
          ),
        ),
      ],
    );
  }

  Widget _taste() {
    return SettingsGroup(
      title: 'Taste and recommendations',
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: _s.learnTaste,
          builder: (context, on, _) => SettingSwitchRow(
            title: 'Learn from what I play',
            subtitle: 'Plays, skips, likes and downloads shape what Xtify picks.',
            info: _infoLearn,
            value: on,
            onChanged: (value) => _remember(_s.setLearnTaste(value)),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: _s.recommendations,
          builder: (context, on, _) => SettingSwitchRow(
            title: 'Recommendations on Home',
            subtitle: 'Artists and songs you may like.',
            info: _infoRecs,
            value: on,
            onChanged: (value) {
              _remember(_s.setRecommendations(value));
              if (value) RecommendationService.instance.maybeRefresh();
            },
          ),
        ),
        SettingRow(
          title: 'Your taste',
          subtitle: 'What Xtify learned, and what you are not interested in.',
          info: _infoTaste,
          trailing: const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const TasteScreen()),
          ),
        ),
        SettingRow(
          title: 'Reset taste profile',
          subtitle: 'Forget the points from your plays and skips.',
          info: _infoResetTaste,
          trailing: const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Icon(Icons.delete_outline_rounded, color: AppColors.textSecondary),
          ),
          onTap: _resetTaste,
        ),
      ],
    );
  }

  Widget _library() {
    final history = HistoryService.instance;
    return SettingsGroup(
      title: 'Library and Home',
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([_s.historySize, history.tracks]),
          builder: (context, _) {
            final size = _s.historySize.value;
            final have = history.tracks.value.length;
            return SettingRow(
              title: 'Recently played size',
              subtitle: 'Keeps up to $size songs. ${_n(have, 'song')} saved now.',
              info: _infoHistory,
              below: OptionPills<int>(
                options: _withCurrent(AppSettings.historyChoices, size),
                selected: size,
                label: (n) => '$n',
                onPick: _pickHistory,
              ),
            );
          },
        ),
        ValueListenableBuilder<int>(
          valueListenable: _s.mixCount,
          builder: (context, count, _) => SettingRow(
            title: 'Artist mixes',
            subtitle: 'Up to $count mixes on Home.',
            info: _infoMixCount,
            below: OptionPills<int>(
              options: _withCurrent(AppSettings.mixCountChoices, count),
              selected: count,
              label: (n) => '$n',
              onPick: (n) => _remember(_s.setMixCount(n)),
            ),
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: _s.mixSongs,
          builder: (context, count, _) => SettingRow(
            title: 'Songs per mix',
            subtitle: 'Up to $count songs in each mix.',
            info: _infoMixSongs,
            below: OptionPills<int>(
              options: _withCurrent(AppSettings.mixSongChoices, count),
              selected: count,
              label: (n) => '$n',
              onPick: (n) => _remember(_s.setMixSongs(n)),
            ),
          ),
        ),
        SettingRow(
          title: 'Clear listening history',
          subtitle: 'Recently played, your artists and the mixes made from them.',
          info: _infoClear,
          trailing: const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Icon(Icons.delete_outline_rounded, color: AppColors.textSecondary),
          ),
          onTap: _clearHistory,
        ),
      ],
    );
  }

  Widget _downloads() {
    return SettingsGroup(
      title: 'Downloads',
      children: [
        ValueListenableBuilder<String>(
          valueListenable: DownloadService.instance.folder,
          builder: (context, path, _) => SettingRow(
            title: 'Download folder',
            subtitle: path.isEmpty ? 'Xtify default folder' : path,
            info: _infoFolder,
            trailing: const Padding(
              padding: EdgeInsets.only(right: 8),
              child: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
            ),
            onTap: () => showDownloadFolderSheet(context),
          ),
        ),
      ],
    );
  }

  Widget _youtube() {
    final cookies = CookieService.instance;
    return SettingsGroup(
      title: 'YouTube',
      children: [
        ListenableBuilder(
          listenable: Listenable.merge([cookies.signedInListener, cookies.needsSignInListener]),
          builder: (context, _) {
            final signedIn = cookies.signedInListener.value;
            final expired = signedIn && cookies.needsSignInListener.value;
            final status = !signedIn
                ? 'Not signed in.'
                : expired
                    ? 'The sign-in expired.'
                    : 'Signed in.';
            return SettingRow(
              title: 'YouTube account',
              subtitle: status,
              info: _infoYoutube,
              trailing: TextButton(
                onPressed: signedIn && !expired ? _signOut : _signIn,
                child: Text(
                  !signedIn
                      ? 'Sign in'
                      : expired
                          ? 'Sign in again'
                          : 'Sign out',
                ),
              ),
              below: expired
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _signOut,
                        child: const Text('Sign out and delete it'),
                      ),
                    )
                  : null,
            );
          },
        ),
      ],
    );
  }

  Widget _desktop() {
    return SettingsGroup(
      title: 'Desktop',
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: _s.discordPresence,
          builder: (context, on, _) => SettingSwitchRow(
            title: 'Discord presence',
            subtitle: 'Show the song you play on your Discord profile.',
            info: _infoDiscord,
            value: on,
            onChanged: (value) => _remember(_s.setDiscordPresence(value)),
          ),
        ),
      ],
    );
  }

  Widget _backup() {
    return SettingsGroup(
      title: 'Backup',
      children: [
        SettingRow(
          title: 'Save playlists to a file',
          subtitle: 'Favourites and your playlists, locked with a passphrase if you like.',
          info: _infoSave,
          trailing: const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Icon(Icons.upload_file_rounded, color: AppColors.textSecondary),
          ),
          onTap: _busy ? null : _export,
        ),
        SettingRow(
          title: 'Add playlists from a file',
          subtitle: 'Nothing you have is deleted or replaced.',
          info: _infoAdd,
          trailing: const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Icon(Icons.file_open_rounded, color: AppColors.textSecondary),
          ),
          onTap: _busy ? null : _import,
        ),
      ],
    );
  }

  Widget _privacy() {
    return SettingsGroup(
      title: 'Privacy and storage',
      children: [
        ValueListenableBuilder<List<String>>(
          valueListenable: Vault.instance.notices,
          builder: (context, notes, _) => SettingRow(
            title: 'Storage protection',
            subtitle: _storageStatus(Vault.instance, notes),
            info: _infoStorage,
          ),
        ),
      ],
    );
  }

  Widget _help() {
    return SettingsGroup(
      title: 'Help',
      children: [
        SettingRow(
          title: 'Copy debug info',
          subtitle: 'For bug reports. Paste it where you report the problem.',
          info: _infoDebug,
          trailing: const Padding(
            padding: EdgeInsets.only(right: 8),
            child: Icon(Icons.bug_report_outlined, color: AppColors.textSecondary),
          ),
          onTap: _copyDebug,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) {
                final side =
                    ((box.maxWidth - _pageWidth) / 2).clamp(0.0, double.infinity).toDouble();
                return ListView(
                  padding: EdgeInsets.fromLTRB(side, 8, side, 140),
                  children: [
                    _appearance(),
                    _playback(),
                    _library(),
                    _taste(),
                    _downloads(),
                    _youtube(),
                    if (isDesktopPlatform) _desktop(),
                    _backup(),
                    _privacy(),
                    _help(),
                    if (_version.isNotEmpty)
                      Center(
                        child: Text(
                          'Xtify $_version',
                          style: const TextStyle(fontSize: 12, color: AppColors.textTertiary),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          if (_busy)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 2),
            ),
          const PlayerSheet(),
        ],
      ),
    );
  }
}

class _ExportChoice {
  final String? passphrase;

  const _ExportChoice(this.passphrase);
}

class _ExportDialog extends StatefulWidget {
  final int playlists;
  final int songs;

  const _ExportDialog({required this.playlists, required this.songs});

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  final TextEditingController _first = TextEditingController();
  final TextEditingController _second = TextEditingController();
  bool _lock = true;
  String? _tooShort;
  String? _notSame;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _save() {
    if (!_lock) {
      Navigator.pop(context, const _ExportChoice(null));
      return;
    }
    if (_first.text.length < BackupService.minPassphrase) {
      setState(() {
        _tooShort = 'Use at least ${BackupService.minPassphrase} characters.';
        _notSame = null;
      });
      return;
    }
    if (_first.text != _second.text) {
      setState(() {
        _tooShort = null;
        _notSame = 'The two passphrases are not the same.';
      });
      return;
    }
    Navigator.pop(context, _ExportChoice(_first.text));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      title: const Text('Save your playlists'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_n(widget.playlists, 'playlist')} with ${_n(widget.songs, 'song')} go '
              'into one file. Only the song lists are saved: no downloaded files, '
              'history, settings or YouTube sign-in.',
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lock it with a passphrase'),
              value: _lock,
              onChanged: (value) => setState(() {
                _lock = value;
                _tooShort = null;
                _notSame = null;
              }),
            ),
            if (_lock) ...[
              TextField(
                controller: _first,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'Passphrase',
                  errorText: _tooShort,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _second,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: 'Type it again',
                  errorText: _notSame,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Xtify does not keep the passphrase. If you forget it, this file cannot '
                'be opened. Your playlists in Xtify are not affected, so you can always '
                'save a new file.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
            ] else
              const Text(
                'Without a passphrase, any program or person that can read the file can '
                'see your playlists.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

class _PassphraseDialog extends StatefulWidget {
  final bool retry;

  const _PassphraseDialog({required this.retry});

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _open() {
    if (_text.text.isEmpty) return;
    Navigator.pop(context, _text.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      title: const Text('This file is locked'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.retry
                ? 'That did not open the file. Check the passphrase and try again. '
                    'The file may also be damaged.'
                : 'Type the passphrase you chose when you saved it.',
            style: const TextStyle(fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            autofocus: true,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _open(),
            decoration: const InputDecoration(labelText: 'Passphrase'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _open, child: const Text('Open')),
      ],
    );
  }
}
