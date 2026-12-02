import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import '../desktop/desktop_scope.dart';
import '../models/track_model.dart';
import '../services/audio_url_resolver.dart';
import '../services/connectivity_service.dart';
import '../services/download_service.dart';
import '../services/history_service.dart';
import 'secure_prefs.dart';
import 'artist_credit.dart';
import 'auto_queue_service.dart';
import 'auto_queue_settings.dart';
import 'chunked_audio_source.dart';
import 'cookie_service.dart';
import 'listen_tracker.dart';
import 'taste_math.dart';
import 'taste_service.dart';
import 'package:flutter/foundation.dart';
import 'package:rxdart/rxdart.dart';

enum XtifyRepeat { off, all, one }

class XtifyAudioHandler extends BaseAudioHandler with SeekHandler {
  AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<Object?>> _playerSubs = [];
  DateTime _engineSince = DateTime.now();
  bool _engineSuspect = false;
  bool _userPaused = false;
  Duration _recoverFrom = Duration.zero;
  String? _recoverId;
  Timer? _logRecovery;
  final ValueNotifier<bool> stalled = ValueNotifier<bool>(false);
  static const List<Duration> _outputRetryDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 6),
    Duration(seconds: 8),
    Duration(seconds: 8),
  ];
  static XtifyAudioHandler? _instance;
  final BehaviorSubject<MediaItem?> _mediaItem = BehaviorSubject<MediaItem?>();
  final BehaviorSubject<List<MediaItem>> _queue = BehaviorSubject<List<MediaItem>>.seeded([]);
  int _playToken = 0;
  final AutoQueueService _autoQueue = AutoQueueService();
  // Sees what is listened to and skipped for the taste engine.
  final ListenTracker _listen = ListenTracker(TasteService.instance);
  final Map<String, Track> _tracksById = {};
  final Map<String, ResolvedAudioUrl> _queuedUrls = {};
  Track? _currentTrack;
  List<Track> _context = const [];
  List<Track> _ctxOriginal = const [];
  String? _ctxCursorId;

  List<Track> _userQueue = [];
  Track? _preloaded;
  bool _preloadedFromUser = false;
  int _prepareEpoch = 0;
  DateTime _lastSongStart = DateTime.fromMillisecondsSinceEpoch(0);
  final ValueNotifier<List<Track>> upNextQueue = ValueNotifier<List<Track>>(const []);
  final ValueNotifier<bool> shuffleOn = ValueNotifier<bool>(false);
  final ValueNotifier<XtifyRepeat> repeat = ValueNotifier<XtifyRepeat>(XtifyRepeat.off);
  final ValueNotifier<double> volume = ValueNotifier<double>(1.0);
  final ValueNotifier<int> userPlays = ValueNotifier<int>(0);
  double _volumeBeforeMute = 1.0;

  Track? get currentTrack => _currentTrack;
  bool _nextQueued = false;
  bool _preparingNext = false;
  bool _settingSource = false;
  int _prepareAttempts = 0;
  int _loading = 0;
  DateTime _loadingSince = DateTime.fromMillisecondsSinceEpoch(0);
  bool get _loadingSong =>
      _loading > 0 && DateTime.now().difference(_loadingSince) < const Duration(seconds: 40);
  DateTime _lastPrepareAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _prepareLead = Duration(hours: 24);
  final ValueNotifier<bool> findingNext = ValueNotifier<bool>(false);
  // The waiting song's id, when the auto queue chose it (not the queue or a playlist).
  // Only that song gets the refresh button in Up next.
  final ValueNotifier<String?> autoNextId = ValueNotifier<String?>(null);
  String? _autoPickId;
  bool _refreshingNext = false;
  bool _sourceLoaded = false;
  Duration _restoredPosition = Duration.zero;
  DateTime _lastSaved = DateTime.fromMillisecondsSinceEpoch(0);

  XtifyAudioHandler() {
    _instance = this;
    _bindPlayer();
    _watchdogTimer = Timer.periodic(const Duration(seconds: 4), (_) => _watchdog());
  }

  void _bindPlayer() {
    final player = _player;
    _playerSubs.addAll([
      player.playbackEventStream
          .map(_transformEvent)
          .listen((state) => playbackState.add(state)),
      player.durationStream.listen((duration) {
        final current = _mediaItem.valueOrNull;
        if (current != null) {
          final updated = current.copyWith(duration: duration);
          _mediaItem.add(updated);
        }
      }),
      player.processingStateStream.listen((state) {
        if (state == ProcessingState.completed) {
          if (DateTime.now().difference(_lastSongStart) < const Duration(seconds: 4)) {
            debugPrint('player: ignored a stale "completed" right after a song started');
            return;
          }
          _listen.completed();
          if (repeat.value == XtifyRepeat.one) {
            _listen.looped();
            _player.seek(Duration.zero).then((_) => _player.play());
            return;
          }
          skipToNext().catchError((Object e) {
            debugPrint('auto-advance failed: $e');
          });
        }
      }),
      player.positionStream.listen(_onPosition),
      player.currentIndexStream.listen(_onIndexChanged),
      player.errorStream.listen((error) {
        debugPrint('Audio player error: $error');
        final current = _mediaItem.valueOrNull;
        final videoId = current?.extras?['videoId'] as String?;
        if (videoId != null && videoId.isNotEmpty) {
          AudioUrlResolver.clearCache(videoId);
        }
        if (_settingSource) return;
        try {
          final idx = error.index;
          final cur = _player.currentIndex;
          if (idx == null || idx == cur) {
            debugPrint('current song failed, reloading it');
            _recoverCurrent();
            return;
          }
          if (idx >= _player.sequence.length) return;
          final item = _player.sequence[idx].tag as MediaItem?;
          final track = item == null ? null : _tracksById[item.id];
          if (track == null) return;
          AudioUrlResolver.clearCache(track.id);
          _player.removeAudioSourceAt(idx).catchError((Object e) {});
          _nextQueued = false;
          _preloaded = null;
          _preloadedFromUser = false;
          _publishQueue();
        } catch (e) {
          debugPrint('error recovery failed: $e');
        }
      }),
    ]);
  }

  bool get _engineStale =>
      _engineSuspect ||
      DateTime.now().difference(_engineSince) > const Duration(seconds: 20);

  Future<void> _rebuildPlayer() async {
    final old = _player;
    for (final sub in _playerSubs) {
      unawaited(sub.cancel());
    }
    _playerSubs.clear();
    _player = AudioPlayer(handleInterruptions: false);
    _engineSince = DateTime.now();
    _engineSuspect = false;
    _nextQueued = false;
    _bindPlayer();
    debugPrint('player: opened a fresh audio engine');
    unawaited(old.dispose().catchError((Object e) {
      debugPrint('player: old audio engine did not close cleanly: ${_short(e)}');
    }));
    try {
      await _player.setVolume(volume.value);
    } catch (e) {
      debugPrint('player: could not restore the volume: ${_short(e)}');
    }
  }

  static bool _engineLogSeen = false;

  static void noteEngineLog(String line) {
    if (!isDesktopPlatform || !line.startsWith('MPV: ')) return;
    if (!_engineLogSeen) {
      _engineLogSeen = true;
      debugPrint('player: now watching the sound engine messages');
    }
    final output =
        line.startsWith('MPV: [error] ao/') || line.startsWith('MPV: [fatal] ao/');
    if (!output || line.contains('feeding audio')) return;
    try {
      _instance?._engineFailed();
    } catch (_) {}
  }

  void _engineFailed() {
    if (_currentTrack == null || !_sourceLoaded || _recovering || _settingSource) return;
    _engineSuspect = true;
    if (_logRecovery?.isActive ?? false) return;
    debugPrint('player: the sound output failed, reopening it');
    _logRecovery = Timer(
        const Duration(milliseconds: 800), () => _recoverCurrent(sameUrl: true));
  }

  void _showPaused() {
    playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.ready, playing: false));
  }

  void _stopAfterFailure() {
    _gaveUp = true;
    stalled.value = true;
    unawaited(_player.pause().catchError((Object e) {}));
    playbackState.add(playbackState.value.copyWith(
        processingState: AudioProcessingState.idle, playing: false));
  }

  Timer? _watchdogTimer;
  bool _recovering = false;
  bool _gaveUp = false;
  int _recoveryStreak = 0;
  DateTime _lastRecovery = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _wdPos = Duration.zero;
  DateTime _wdAt = DateTime.now();

  Future<void> _recoverCurrent(
      {Duration? at, bool force = false, bool sameUrl = false}) async {
    final t = _currentTrack;
    if (t == null || _recovering || !_sourceLoaded) return;
    if (isDesktopPlatform) {
      _engineSuspect = true;
      if (_userPaused && !force) {
        _recoverFrom = at ?? _player.position;
        _recoverId = t.id;
        _gaveUp = true;
        return;
      }
    }
    final now = DateTime.now();
    _recoveryStreak = now.difference(_lastRecovery) < const Duration(seconds: 30)
        ? _recoveryStreak + 1
        : 0;
    final limit = isDesktopPlatform ? _outputRetryDelays.length : 3;
    if (!force && _recoveryStreak >= limit) {
      if (!_gaveUp) {
        debugPrint('recovery: giving up after $_recoveryStreak quick failures, press play to retry');
        if (isDesktopPlatform) _stopAfterFailure();
      }
      _gaveUp = true;
      return;
    }
    final live = _player.position;
    final remembered = _recoverId == t.id ? _recoverFrom : Duration.zero;
    final pos = at ??
        (isDesktopPlatform &&
                (_gaveUp || _recoveryStreak > 0) &&
                remembered > live
            ? remembered
            : live);
    _recoverFrom = pos;
    _recoverId = t.id;
    _gaveUp = false;
    _recovering = true;
    _lastRecovery = now;
    final token = _playToken;
    try {
      if (isDesktopPlatform) {
        stalled.value = false;
        playbackState.add(playbackState.value.copyWith(
            processingState: AudioProcessingState.loading, playing: true));
        if (!force) {
          final wait = _outputRetryDelays[_recoveryStreak];
          debugPrint('recovery: trying the sound output again in ${wait.inSeconds}s (attempt ${_recoveryStreak + 1})');
          await Future<void>.delayed(wait);
          if (token != _playToken || _currentTrack?.id != t.id || !_sourceLoaded) return;
          if (_userPaused) {
            _gaveUp = true;
            _showPaused();
            return;
          }
        }
      }
      if (!sameUrl) AudioUrlResolver.clearCache(t.id);
      await playTrack(t, userInitiated: false, keepContext: true, startAt: pos);
    } catch (e) {
      debugPrint('recovery failed: ${_short(e)}');
      if (isDesktopPlatform) _stopAfterFailure();
    } finally {
      _recovering = false;
      _wdAt = DateTime.now();
    }
  }

  void _watchdog() {
    final now = DateTime.now();
    if (!_sourceLoaded || _recovering || _settingSource || _gaveUp || _currentTrack == null) {
      _wdAt = now;
      return;
    }
    final st = _player.processingState;
    final pos = _player.position;
    if (!_player.playing || st == ProcessingState.completed) {
      _wdAt = now;
      _wdPos = pos;
      return;
    }
    if (pos != _wdPos && st != ProcessingState.idle) {
      _wdPos = pos;
      _wdAt = now;
      return;
    }
    final limit = st == ProcessingState.ready
        ? const Duration(seconds: 12)
        : const Duration(seconds: 25);
    if (st == ProcessingState.idle || now.difference(_wdAt) > limit) {
      debugPrint('watchdog: playback stuck ($st), reloading');
      _wdAt = now;
      _recoverCurrent();
    }
  }

  static XtifyAudioHandler get instance => _instance!;

  @override
  BehaviorSubject<MediaItem?> get mediaItem => _mediaItem;

  @override
  BehaviorSubject<List<MediaItem>> get queue => _queue;

  PlaybackState _transformEvent(PlaybackEvent event) {
    return PlaybackState(
      controls: _getPlaybackControls(),
      systemActions: const {
        MediaAction.seek,
        MediaAction.skipToNext,
        MediaAction.skipToPrevious,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: _mapJustAudioStateToAudioServiceState(_player.processingState),
      playing: _player.playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _player.currentIndex ?? 0,
    );
  }

  AudioProcessingState _mapJustAudioStateToAudioServiceState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  List<MediaControl> _getPlaybackControls() {
    return [
      MediaControl.skipToPrevious,
      _player.playing ? MediaControl.pause : MediaControl.play,
      MediaControl.skipToNext,
    ];
  }

  @override
  Future<void> play() async {
    _userPaused = false;
    final t = _currentTrack;
    if (!_sourceLoaded && t != null) {
      playbackState.add(playbackState.value.copyWith(
          processingState: AudioProcessingState.loading, playing: true));
      try {
        await playTrack(t, startAt: _restoredPosition);
      } catch (e) {
        playbackState.add(playbackState.value.copyWith(
            processingState: AudioProcessingState.idle, playing: false));
      }
      return;
    }
    if (_sourceLoaded &&
        (_player.processingState == ProcessingState.idle ||
            (isDesktopPlatform && _gaveUp))) {
      await _recoverCurrent(force: true);
      return;
    }
    await _player.play();
  }

  @override
  Future<void> pause() async {
    _userPaused = true;
    await _player.pause();
    _savePosition(_player.position);
  }

  @override
  Future<void> seek(Duration position) async {
    if (_sourceLoaded &&
        (_player.processingState == ProcessingState.idle ||
            (isDesktopPlatform && _gaveUp))) {
      return _recoverCurrent(at: position, force: true);
    }
    if (_sourceLoaded) return _player.seek(position);
    _restoredPosition = position;
    playbackState.add(playbackState.value.copyWith(updatePosition: position));
  }

  @override
  Future<void> stop() async {
    _listen.leave();
    await _player.stop();
    _sourceLoaded = false;
    stalled.value = false;
  }

  void _savePosition(Duration pos) {
    _lastSaved = DateTime.now();
    SecurePrefs.getInstance().then((p) => p.setInt('last_pos_ms', pos.inMilliseconds));
  }

  Future<void> restoreLast() async {
    final last = HistoryService.instance.tracks.value.firstOrNull;
    if (last == null || _currentTrack != null) return;
    final item = createMediaItem(last);
    final saved = (await SecurePrefs.getInstance()).getInt('last_pos_ms') ?? 0;
    var pos = Duration(milliseconds: saved);
    final total = item.duration;
    if (total != null && pos >= total - const Duration(seconds: 3)) pos = Duration.zero;
    _currentTrack = last;
    _tracksById[last.id] = last;
    _restoredPosition = pos;
    _queue.add([item]);
    _mediaItem.add(item);
    playbackState.add(PlaybackState(
      controls: _getPlaybackControls(),
      systemActions: const {MediaAction.seek, MediaAction.skipToNext, MediaAction.skipToPrevious},
      processingState: AudioProcessingState.idle,
      playing: false,
      updatePosition: pos,
    ));
  }

  @override
  Future<void> addQueueItem(MediaItem mediaItem) async {
    final List<MediaItem> newQueue = List<MediaItem>.from(_queue.value);
    newQueue.add(mediaItem);
    _queue.add(newQueue);
    _mediaItem.add(mediaItem);
  }

  @override
  Future<void> addQueueItems(List<MediaItem> mediaItems) async {
    final List<MediaItem> newQueue = List<MediaItem>.from(_queue.value);
    newQueue.addAll(mediaItems);
    _queue.add(newQueue);
    if (mediaItems.isNotEmpty) {
      _mediaItem.add(mediaItems.last);
    }
  }

  @override
  Future<void> removeQueueItem(MediaItem mediaItem) {
    final List<MediaItem> newQueue = List<MediaItem>.from(_queue.value)
        .where((item) => item.id != mediaItem.id)
        .toList();
    _queue.add(newQueue);
    if (newQueue.isNotEmpty) {
      _mediaItem.add(newQueue.last);
    } else {
      _mediaItem.add(null);
      stop();
    }
    return Future.value();
  }

  @override
  Future<void> skipToQueueItem(int index) {
    final List<MediaItem> queueValue = _queue.value;
    if (index >= 0 && index < queueValue.length) {
      return _player.seek(Duration.zero, index: index);
    }
    return Future.value();
  }

  bool _advancing = false;
  @override
  Future<void> skipToNext() async {
    if (_player.hasNext) {
      final waiting = _preloaded;
      if (isDesktopPlatform && waiting != null && _engineStale) {
        final queued = _queuedUrls[waiting.id];
        if (queued != null) {
          AudioUrlResolver.markWorking(
              waiting.id, AudioUrlResolver.preferredStrategy, queued);
        }
        await playTrack(waiting,
            userInitiated: false,
            keepContext: true,
            source: _preloadedSource(waiting.id));
        return;
      }
      await _player.seekToNext();
      return;
    }
    final seed = _currentTrack;
    if (seed == null || _advancing) return;
    _advancing = true;
    findingNext.value = true;
    try {
      final next = await _nextTrack(seed);
      if (next == null) return;
      final fromQueue = _userQueue.isNotEmpty && _userQueue.first.id == next.id;
      final fromContext = !fromQueue &&
          _contextNext(seed, !ConnectivityService.instance.online.value)?.id == next.id;
      _consumeUserHead(next);
      await playTrack(next,
          userInitiated: false,
          keepContext: true,
          source: fromQueue
              ? TasteSource.queue
              : (fromContext ? TasteSource.context : TasteSource.auto));
    } finally {
      _advancing = false;
      findingNext.value = false;
    }
  }

  @override
  Future<void> skipToPrevious() async {
    final h = HistoryService.instance.tracks.value;
    if (_player.position > const Duration(seconds: 3) || h.length < 2) {
      await _player.seek(Duration.zero);
      return;
    }
    if (_context.isNotEmpty && _currentTrack != null) {
      final i = _context.indexWhere((t) => t.id == _currentTrack!.id);
      if (i > 0) {
        await playTrack(_context[i - 1],
            userInitiated: false, keepContext: true, source: TasteSource.chosen);
        return;
      }
    }
    await playTrack(h[1], userInitiated: false, source: TasteSource.chosen);
  }

  Future<void> clearQueue() {
    _queue.add(<MediaItem>[]);
    _mediaItem.add(null);
    return stop();
  }

  Future<double> getSpeed() => _player.speedStream.first;

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  Future<void> playTrack(Track track,
      {bool userInitiated = true,
      bool keepContext = false,
      Duration? startAt,
      String? searchedFor,
      TasteSource? source}) async {
    _loading++;
    _loadingSince = DateTime.now();
    try {
      await _playTrack(track,
          userInitiated: userInitiated,
          keepContext: keepContext,
          startAt: startAt,
          searchedFor: searchedFor,
          source: source);
    } finally {
      _loading--;
    }
  }

  Future<void> _playTrack(Track track,
      {required bool userInitiated,
      required bool keepContext,
      Duration? startAt,
      String? searchedFor,
      TasteSource? source}) async {
    final token = ++_playToken;
    // The song that was playing is over now. This has to happen before the
    // player is given the new one, because that resets the position.
    _listen.prepare(
      track,
      source ?? (userInitiated ? TasteSource.chosen : TasteSource.context),
      resume: startAt != null && _currentTrack?.id == track.id,
    );
    _gaveUp = false;
    stalled.value = false;
    if (_preloaded != null && _preloadedFromUser) _userQueue = [_preloaded!, ..._userQueue];
    _preloaded = null;
    _preloadedFromUser = false;
    _prepareEpoch++;
    _userQueue = _userQueue.where((x) => x.id != track.id).toList();
    _publishQueue();
    final mediaItem = XtifyAudioHandler.createMediaItem(track);
    final videoId = (mediaItem.extras?['videoId'] as String?) ?? '';
    if (videoId.isEmpty) throw Exception('Missing video ID in media item');
    _nextQueued = false;
    _preparingNext = false;
    findingNext.value = false;
    _prepareAttempts = 0;
    _queuedUrls.clear();
    _currentTrack = track;
    if (!keepContext) {
      _context = const [];
      _ctxOriginal = const [];
      _ctxCursorId = null;
    }
    _tracksById[track.id] = track;
    if (userInitiated) {
      _autoQueue.startSession(track, searchedFor: searchedFor);
    } else {
      _autoQueue.advanced(track);
    }
    _queue.add([mediaItem]);
    _mediaItem.add(mediaItem);
    if (userInitiated) userPlays.value++;

    if (isDesktopPlatform && _sourceLoaded && _engineStale) {
      await _rebuildPlayer();
      if (token != _playToken) return;
    }

    final errors = <String>[];

    final saved = _localUrl(videoId);
    if (saved != null) {
      if (await _tryPlay(saved, mediaItem, token, errors, 'downloaded', start: startAt)) {
        _started(track);
        return;
      }
      if (token != _playToken) return;
    }

    final cached = AudioUrlResolver.cached(videoId);
    if (cached != null) {
      if (await _tryPlay(cached, mediaItem, token, errors, 'cached', start: startAt)) {
        _started(track);
        return;
      }
      if (token != _playToken) return;
      AudioUrlResolver.clearCache(videoId);
    }

    final pre = await AudioUrlResolver.takePrefetched(videoId);
    if (pre != null) {
      if (token != _playToken) return;
      if (await _tryPlay(pre, mediaItem, token, errors, 'prefetched', start: startAt)) {
        AudioUrlResolver.markWorking(videoId, AudioUrlResolver.preferredStrategy, pre);
        _started(track);
        return;
      }
      if (token != _playToken) return;
    }

    for (final idx in AudioUrlResolver.attemptOrder(videoId)) {
      if (token != _playToken) return;
      final label = AudioUrlResolver.strategyLabel(idx);
      try {
        final resolved =
            await AudioUrlResolver().resolve(videoId, strategyIndex: idx);
        if (token != _playToken) return;
        if (await _tryPlay(resolved, mediaItem, token, errors, label, start: startAt)) {
          AudioUrlResolver.markWorking(videoId, idx, resolved);
          _started(track);
          return;
        }
      } catch (e) {
        errors.add('$label: ${_short(e)}');
        debugPrint('resolve failed ($label): ${_short(e)}');
        if (e is TimeoutException) break;
      }
    }

    if (token == _playToken) {
      final all = errors.join(' | ');
      if (CookieService.looksLikeAuthError(all)) CookieService.instance.markExpired();
      throw Exception('Could not play this track. $all');
    }
  }

  Future<bool> _tryPlay(ResolvedAudioUrl r, MediaItem item, int token,
      List<String> errors, String label, {Duration? start}) async {
    _settingSource = true;
    try {
      final sw = Stopwatch()..start();
      await _player.setAudioSource(
        audioSourceFor(r.url, headers: r.headers, tag: item),
        initialPosition: start,
      );
      debugPrint('setAudioSource ($label) took ${sw.elapsedMilliseconds}ms');
      if (token != _playToken) return false;
      _sourceLoaded = true;
      _userPaused = false;
      _lastSongStart = DateTime.now();
      _player.play();
      debugPrint('playing via $label');
      return true;
    } catch (e) {
      errors.add('$label: ${_short(e)}');
      debugPrint('play attempt failed ($label): ${_short(e)}');
      if (r.url.contains('googlevideo.com')) unawaited(AudioUrlResolver.probe(r.url));
      return false;
    } finally {
      _settingSource = false;
    }
  }

  Future<void> playPlaylist(List<Track> tracks,
      {int startIndex = 0, bool shuffle = false}) async {
    final offline = !ConnectivityService.instance.online.value;
    bool ok(Track t) =>
        t.isPlayable && (!offline || DownloadService.instance.isDownloaded(t.id));
    final playable = tracks.where(ok).toList();
    if (playable.isEmpty) {
      throw Exception(offline
          ? 'No downloaded songs here to play offline'
          : 'No playable songs in this playlist');
    }
    final startTrack =
        (startIndex >= 0 && startIndex < tracks.length && ok(tracks[startIndex]))
            ? tracks[startIndex]
            : playable.first;
    _ctxOriginal = [...playable];
    shuffleOn.value = shuffle;
    final list = [...playable];
    if (shuffle) {
      list.removeWhere((t) => t.id == startTrack.id);
      list.shuffle();
      list.insert(0, startTrack);
    }
    _context = list;
    _ctxCursorId = startTrack.id;
    await playTrack(startTrack,
        keepContext: true, source: shuffle ? TasteSource.context : TasteSource.chosen);
  }

  int _ctxIndex(Track seed) {
    var i = _context.indexWhere((t) => t.id == seed.id);
    if (i < 0 && _ctxCursorId != null) {
      i = _context.indexWhere((t) => t.id == _ctxCursorId);
    }
    return i;
  }

  Track? _contextNext(Track seed, bool offline) {
    if (_context.isEmpty) return null;
    final base = _ctxIndex(seed);
    if (base < 0) return null;
    bool ok(Track t) => !offline || DownloadService.instance.isDownloaded(t.id);
    for (var j = base + 1; j < _context.length; j++) {
      if (ok(_context[j])) return _context[j];
    }
    if (repeat.value == XtifyRepeat.all) {
      for (var j = 0; j <= base; j++) {
        if (ok(_context[j])) return _context[j];
      }
    }
    return null;
  }

  Future<Track?> _nextTrack(Track seed, {Track? replacing}) async {
    if (_userQueue.isNotEmpty) return _userQueue.first;
    final offline = !ConnectivityService.instance.online.value;
    final inContext = _contextNext(seed, offline);
    if (inContext != null) return inContext;
    // Never the song that is playing, the one the refresh button is replacing, one
    // that was sent away earlier, or one the person is not interested in.
    bool allowed(Track t) =>
        t.id != seed.id &&
        t.id != replacing?.id &&
        !_autoQueue.isSkipped(t) &&
        !TasteService.instance.isHidden(t);
    if (offline) {
      final followed = _autoQueue.focusFor(seed);
      var saved = DownloadService.instance.items.value.values
          .map((e) => e.track)
          .where(allowed)
          .toList();
      if (followed != null) {
        final mine = saved.where((t) => ArtistCredit.of(t).has(followed)).toList();
        if (mine.isNotEmpty) saved = mine;
      }
      saved.shuffle();
      return saved.firstOrNull;
    }
    final next = await _autoQueue.nextFor(seed, replacing: replacing);
    if (next != null) return next;
    final focus = _autoQueue.focusFor(seed);
    final a = seed.artist.trim().toLowerCase();
    if (focus == null && a.isEmpty) return null;
    final others = HistoryService.instance.tracks.value
        .where((t) =>
            allowed(t) &&
            (focus != null
                ? ArtistCredit.of(t).has(focus)
                : t.artist.trim().toLowerCase() == a))
        .toList()
      ..shuffle();
    return others.firstOrNull;
  }

  bool _autoQueueDrives(Track seed) {
    if (_userQueue.isNotEmpty || _preloadedFromUser) return false;
    final offline = !ConnectivityService.instance.online.value;
    return _contextNext(seed, offline) == null;
  }

  Future<void> _autoQueueChanged() async {
    _autoQueue.restart();
    final t = _currentTrack;
    if (t == null || !_autoQueueDrives(t)) return;
    final followed = _autoQueue.focusFor(t);
    final waiting = _preloaded;
    final fits = _nextQueued &&
        waiting != null &&
        (followed == null || ArtistCredit.of(waiting).has(followed));
    final who = followed == null ? 'similar songs' : 'only songs by "$followed"';
    final next = waiting == null
        ? 'no next song chosen yet'
        : fits
            ? 'next song kept: "${waiting.title}"'
            : 'next song replaced: "${waiting.title}"';
    debugPrint('auto-queue: setting changed ($who), $next');
    if (!fits) await _dropPreloaded();
    _autoQueue.warm(t);
    if (fits) return;
    final dur = _player.duration;
    if (_sourceLoaded && dur != null && dur > Duration.zero) _prepareNext();
  }

  Future<void> setAutoQueueMode(AutoQueueMode mode) async {
    final settings = AutoQueueSettings.instance;
    if (settings.mode.value == mode) return;
    await settings.setMode(mode);
    await _autoQueueChanged();
  }

  // How the waiting song came to be next: from the person's own queue, picked
  // by the auto queue, or the next song of the playlist that is playing.
  TasteSource _preloadedSource(String id) => _preloadedFromUser
      ? TasteSource.queue
      : (_autoPickId == id ? TasteSource.auto : TasteSource.context);

  void _consumeUserHead(Track t) {
    if (_userQueue.isNotEmpty && _userQueue.first.id == t.id) {
      _userQueue = _userQueue.sublist(1);
      _publishQueue();
    }
  }

  void _started(Track t) {    
    _listen.started();
    HistoryService.instance.add(t);    
    if (_context.any((x) => x.id == t.id)) _ctxCursorId = t.id;
    final i = _ctxIndex(t);
    final playlistHasNext = i >= 0 &&
        (i + 1 < _context.length || repeat.value == XtifyRepeat.all);
    if (!playlistHasNext && _userQueue.isEmpty) {
      _autoQueue.warm(t);
    }  
  }  

  void _onPosition(Duration pos) {
    if (_sourceLoaded) _listen.position(pos, _player.duration);
    if (_sourceLoaded && DateTime.now().difference(_lastSaved) > const Duration(seconds: 5)) {
      _savePosition(pos);
    }
    if (_nextQueued || _preparingNext || _currentTrack == null || _loadingSong) return;
    final dur = _player.duration;    
    if (dur == null || dur == Duration.zero) return;    
    if (dur - pos > _prepareLead) return;    
    if (_prepareAttempts >= 6) return;    
    if (DateTime.now().difference(_lastPrepareAt) < Duration(seconds: 6 * (_prepareAttempts + 1))) return;
    _prepareNext();  
  }  

  // [chosen] is a song that was already picked, so the refresh button does not
  // draw a second one.
  Future<void> _prepareNext({Track? chosen}) async {
    final seed = _currentTrack;
    if (seed == null || _preparingNext || _nextQueued || _loadingSong) return;
    if (repeat.value == XtifyRepeat.one) return;
    _preparingNext = true;
    findingNext.value = true;
    _prepareAttempts++;
    _lastPrepareAt = DateTime.now();
    final token = _playToken;
    final epoch = _prepareEpoch;
    bool stale() => token != _playToken || epoch != _prepareEpoch;
    final sw = Stopwatch()..start();
    try {
      // A song picked earlier is only used while nothing was queued meanwhile and the
      // playlist has no next song, so queued songs and playlists keep their place.
      final next = (chosen != null && _autoQueueDrives(seed)) ? chosen : await _nextTrack(seed);
      if (next == null) {
        debugPrint('auto-queue: no candidate for "${seed.title}"');
        return;
      }
      if (next.id == seed.id) return;
      if (stale()) return;
      final fromUser = _userQueue.isNotEmpty && _userQueue.first.id == next.id;
      final fromAuto = !fromUser &&
          _contextNext(seed, !ConnectivityService.instance.online.value) == null;
      final resolved = await _resolveForQueue(next.id);
      if (resolved == null || stale()) return;
      final item = createMediaItem(next);
      _tracksById[next.id] = next;
      _queuedUrls[next.id] = resolved;
      final engine = _player;
      await _removeWaiting();
      if (!identical(engine, _player)) return;
      await _player.addAudioSource(
        audioSourceFor(resolved.url, headers: resolved.headers, tag: item),
      );
      if (stale()) {
        await _removeWaiting();
        return;
      }
      _nextQueued = true;
      _preloaded = next;
      _preloadedFromUser = fromUser;
      _autoPickId = fromAuto ? next.id : null;
      if (fromUser) _consumeUserHead(next);
      _queue.add([..._queue.value, item]);
      _publishQueue();
      debugPrint('auto-queue: "${next.title}" ready in ${sw.elapsedMilliseconds}ms '
          '(player has ${_player.sequence.length} source(s), at ${_player.currentIndex})');
    } catch (e) {
      debugPrint('auto-queue failed: ${_short(e)}');
    } finally {
      if (token == _playToken) {
        _preparingNext = false;
        findingNext.value = false;
      }
    }
  }

  void _publishQueue() {
    upNextQueue.value = [
      if (_preloadedFromUser && _preloaded != null) _preloaded!,
      ..._userQueue,
    ];
    final waiting = _preloaded;
    autoNextId.value =
        waiting != null && !_preloadedFromUser && waiting.id == _autoPickId ? waiting.id : null;
  }

  // The refresh button next to the song the auto queue picked: send that song away
  // before it plays and look for another one. Another song is found first and only
  // then swapped in, so when none can be found nothing changes and this returns
  // false. It also returns true when the tap is ignored because Xtify is busy.
  Future<bool> refreshAutoNext() async {
    final seed = _currentTrack;
    final pick = _preloaded;
    if (seed == null || pick == null || _refreshingNext || _preparingNext || _loadingSong) {
      return true;
    }
    if (_preloadedFromUser || pick.id != _autoPickId) return true;
    final token = _playToken;
    _refreshingNext = true;
    try {
      final other = await _nextTrack(seed, replacing: pick);
      if (other == null || other.id == pick.id) {
        debugPrint('auto-queue: refresh found no other song than "${pick.title}"');
        return false;
      }
      // Something else changed the next song or the song itself meanwhile: leave it.
      if (token != _playToken || !identical(_preloaded, pick)) return true;
      debugPrint('auto-queue: "${pick.title}" sent away, "${other.title}" instead');
      _autoQueue.skip(pick);
      TasteService.instance.rejected(pick);
      await _dropPreloaded();
      if (token != _playToken) return true;
      await _prepareNext(chosen: other);
      return true;
    } finally {
      _refreshingNext = false;
    }
  }

  Future<void> _removeWaiting() async {
    try {
      final cur = _player.currentIndex ?? 0;
      final len = _player.sequence.length;
      if (len > cur + 1) {
        debugPrint('player: removing ${len - cur - 1} waiting song(s)');
        await _player.removeAudioSourceRange(cur + 1, len);
      }
    } catch (e) {
      debugPrint('could not remove the waiting song(s): $e');
    }
  }

  Future<void> _dropPreloaded() async {
    _prepareEpoch++;
    _prepareAttempts = 0;
    _lastPrepareAt = DateTime.fromMillisecondsSinceEpoch(0);
    if (_nextQueued) {
      await _removeWaiting();
      final cur = _mediaItem.valueOrNull;
      if (cur != null) _queue.add([cur]);
      _nextQueued = false;
    }
    final p = _preloaded;
    if (p != null) {
      _queuedUrls.remove(p.id);
      if (_preloadedFromUser) _userQueue = [p, ..._userQueue];
    }
    _preloaded = null;
    _preloadedFromUser = false;
    _publishQueue();
  }

  Future<bool> playNext(Track t) async {
    if (!t.isPlayable) return false;
    if (_currentTrack == null) {
      await playTrack(t);
      return true;
    }
    if (_currentTrack!.id == t.id) return false;
    await _dropPreloaded();
    _tracksById[t.id] = t;
    _userQueue = [t, ..._userQueue.where((x) => x.id != t.id)];
    _publishQueue();
    return true;
  }

  Future<bool> addToQueue(Track t) async {
    if (!t.isPlayable) return false;
    if (_currentTrack == null) {
      await playTrack(t);
      return true;
    }
    if (_currentTrack!.id == t.id) return false;
    await _dropPreloaded();
    if (_userQueue.any((x) => x.id == t.id)) return false;
    _tracksById[t.id] = t;
    _userQueue = [..._userQueue, t];
    _publishQueue();
    return true;
  }

  Future<void> removeFromQueue(int index) async {
    await _dropPreloaded();
    if (index < 0 || index >= _userQueue.length) return;
    _userQueue = [..._userQueue]..removeAt(index);
    _publishQueue();
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    await _dropPreloaded();
    if (oldIndex < 0 || oldIndex >= _userQueue.length) return;
    final list = [..._userQueue];
    final item = list.removeAt(oldIndex);
    list.insert(newIndex.clamp(0, list.length), item);
    _userQueue = list;
    _publishQueue();
  }

  Future<void> clearUserQueue() async {
    await _dropPreloaded();
    _userQueue = [];
    _publishQueue();
  }

  Future<void> playQueueItem(int index) async {
    await _dropPreloaded();
    if (index < 0 || index >= _userQueue.length) return;
    final t = _userQueue[index];
    _userQueue = [..._userQueue]..removeAt(index);
    _publishQueue();
    await playTrack(t, userInitiated: false, keepContext: true, source: TasteSource.queue);
  }

  Future<void> setShuffle(bool on) async {
    if (shuffleOn.value == on) return;
    shuffleOn.value = on;
    if (_context.isEmpty) return;
    await _dropPreloaded();
    final cur = _currentTrack;
    final i = cur == null ? -1 : _ctxIndex(cur);
    if (on) {
      _ctxOriginal = [..._context];
      final head = i >= 0 ? _context.sublist(0, i + 1) : <Track>[];
      final tail = (i >= 0 ? _context.sublist(i + 1) : [..._context])..shuffle();
      _context = [...head, ...tail];
    } else if (_ctxOriginal.isNotEmpty) {
      _context = [..._ctxOriginal];
    }
  }

  Future<void> cycleRepeat() async {
    final next = XtifyRepeat.values[(repeat.value.index + 1) % XtifyRepeat.values.length];
    repeat.value = next;
    await _dropPreloaded();
  }

  Future<void> togglePlayPause() async {
    if (_currentTrack == null) return;
    if (playbackState.value.playing) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seekBy(Duration delta) async {
    if (_currentTrack == null) return;
    var target = (_sourceLoaded ? _player.position : _restoredPosition) + delta;
    final total = _player.duration ?? _mediaItem.valueOrNull?.duration;
    if (total != null && total > Duration.zero && target > total) target = total;
    if (target < Duration.zero) target = Duration.zero;
    await seek(target);
  }

  Timer? _volumeSaveTimer;

  Future<void> setVolume(double value) async {
    final v = value.clamp(0.0, 1.0).toDouble();
    volume.value = v;
    _volumeSaveTimer?.cancel();
    _volumeSaveTimer = Timer(const Duration(milliseconds: 400), () {
      SecurePrefs.getInstance().then((p) => p.setDouble('volume', v));
    });
    await _player.setVolume(v);
  }

  Future<void> toggleMute() async {
    if (volume.value > 0) {
      _volumeBeforeMute = volume.value;
      await setVolume(0);
    } else {
      await setVolume(_volumeBeforeMute > 0 ? _volumeBeforeMute : 1.0);
    }
  }

  Future<void> restoreVolume() async {
    final saved = (await SecurePrefs.getInstance()).getDouble('volume');
    if (saved == null) return;
    final v = saved.clamp(0.0, 1.0).toDouble();
    volume.value = v;
    if (v > 0) _volumeBeforeMute = v;
    await _player.setVolume(v);
  }

  ResolvedAudioUrl? _localUrl(String videoId) {
    final path = DownloadService.instance.localPath(videoId);
    if (path == null) return null;
    return ResolvedAudioUrl(url: Uri.file(path).toString(), headers: const {});
  }

  Future<ResolvedAudioUrl?> _resolveForQueue(String videoId) async {    
    final local = _localUrl(videoId);
    if (local != null) return local;
    final cached = AudioUrlResolver.cached(videoId);    
    if (cached != null) return cached;    
    if (AudioUrlResolver.canLookUpDirectly(videoId)) {
      try {
        return await AudioUrlResolver().resolve(videoId,
            strategyIndex: AudioUrlResolver.nativeIndex, background: true);
      } catch (e) {
        debugPrint('queue resolve failed (native): ${_short(e)}');
      }
    }
    for (var i = 0; i < 80 && AudioUrlResolver.isBusy; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
    }
    final idx = AudioUrlResolver.preferredStrategy % AudioUrlResolver.strategyCount;
    try {
      return await AudioUrlResolver().resolve(videoId, strategyIndex: idx, background: true);
    } catch (e) {
      debugPrint('queue resolve failed (${AudioUrlResolver.strategyLabel(idx)}): ${_short(e)}');
    }
    return null;
  }

  void _onIndexChanged(int? index) {    
    if (index == null) return;    
    List<IndexedAudioSource> seq;    
    try {      
      seq = _player.sequence;    
    } catch (_) {      
      return;    }    
    if (index < 0 || index >= seq.length) return;    
    final item = seq[index].tag as MediaItem?;    
    if (item == null || item.id == _mediaItem.valueOrNull?.id) return;    
    _lastSongStart = DateTime.now();
    final listenSource = _preloadedSource(item.id);
    _mediaItem.add(item);    
    _preloaded = null;
    _preloadedFromUser = false;
    _publishQueue();
    final track = _tracksById[item.id];    
    if (track != null) {      
      _currentTrack = track;      
      _autoQueue.advanced(track);      
      _listen.prepare(track, listenSource, resume: false);
      _started(track);    } else {
      _listen.leave();
    }
    _nextQueued = false;    
    _preparingNext = false;    
    findingNext.value = false;
    _prepareAttempts = 0;    
    final r = _queuedUrls.remove(item.id);    
    if (r != null) {      
      AudioUrlResolver.markWorking(item.id, AudioUrlResolver.preferredStrategy, r);    }    
    _queue.add([item]);    
    if (index > 0) {      
      _player.removeAudioSourceRange(0, index).catchError((Object e) {});    }    
    debugPrint('now playing (auto-queue): ${item.title}');  
  }

  static String _short(Object e) {
    final s = e.toString();
    final err = s.split('\n').firstWhere(
      (l) => l.contains('ERROR:'),
      orElse: () => s.replaceAll('\n', ' '),
    );
    return err.length > 300 ? err.substring(0, 300) : err;
  }

  static MediaItem createMediaItem(Track track) {
    return MediaItem(
      id: track.id,
      album: track.album,
      title: track.title,
      artist: track.artist,
      duration: _parseDuration(track.duration),      
      artUri: _artUriFor(track),
      extras: {
        'videoId': track.id,
      },
    );
  }

  static Uri? _artUriFor(Track track) {
    final local = DownloadService.instance.coverPathOf(track.id);
    if (local != null) return Uri.file(local);
    return track.imageUrl.isEmpty ? null : Uri.tryParse(track.imageUrl);
  }

  static Duration _parseDuration(String duration) {
    final parts = duration.split(':');
    if (parts.length == 2) {
      final minutes = int.tryParse(parts[0]) ?? 0;
      final seconds = int.tryParse(parts[1]) ?? 0;
      return Duration(minutes: minutes, seconds: seconds);
    }
    return Duration.zero;
  }

  Future<void> dispose() {
    _watchdogTimer?.cancel();
    _logRecovery?.cancel();
    return _player.dispose();
  }
}
