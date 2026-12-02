import '../models/track_model.dart';
import 'taste_math.dart';

// Where the tracker reports what it saw.
abstract class ListenSink {
  void listened(Track track, TasteSource source);
  void finished(Track track, TasteSource source);
  void replayed(Track track, TasteSource source);
  void skipped(Track track, TasteSource source, double weight);
}

class _Session {
  final Track track;
  final TasteSource source;
  int durationMs;
  int listenedMs = 0;
  int lastPosMs = -1;
  bool counted = false;
  bool completed = false;
  int loops = 0;

  _Session(this.track, this.source, this.durationMs);
}

// Turns what the player does into "listened", "finished", "played again" and
// "skipped". It knows nothing about audio: the player tells it when a song is
// about to start, when it has started, where it is, and when it ends.
//
// What counts:
//  - listened: 30 seconds of the song were really played (or half of a short
//    song). Seeking forward does not count, only time that was played.
//  - finished: it was listened to and then ended by itself, or was played to
//    the last 15% before the next song took over.
//  - played again: the person started a song they had listened to once more.
//  - skipped: the next song took over before the song counted as listened to.
//    A song that stops, fails or is closed with the app is never a skip.
class ListenTracker {
  ListenTracker(this._sink);

  // The largest step of the position that still counts as playing. A bigger
  // jump is a seek.
  static const int _stepMs = 1500;

  // A song that is left this close to its end ended by itself.
  static const int _endGapMs = 3000;

  // On repeat one only the first loops count, so a song that is left running
  // all night does not fill the points up.
  static const int _maxLoops = 3;

  final ListenSink _sink;
  _Session? _current;
  _Session? _pending;
  bool _resuming = false;

  // The length of a song from its text ("3:45" or "1:02:10"), 0 when unknown.
  static int durationOf(Track t) {
    final parts = t.duration.split(':').map(int.tryParse).toList();
    if (parts.isEmpty || parts.any((p) => p == null)) return 0;
    var seconds = 0;
    for (final p in parts) {
      seconds = seconds * 60 + p!;
    }
    return seconds * 1000;
  }

  // A song is about to be loaded. The song that was playing is over now, so
  // this is where it is counted. Nothing starts until [started].
  //
  // [resume] is true when the same song is loaded again from where it was
  // (the sound was reopened after a problem): that is the same listen, not a
  // new one.
  void prepare(Track track, TasteSource source, {required bool resume}) {
    final cur = _current;
    if (resume && cur != null && cur.track.id == track.id) {
      _resuming = true;
      return;
    }
    _resuming = false;
    _pending = null;
    if (cur != null) {
      _current = null;
      if (cur.track.id == track.id) {
        // The same song once more, from the start: a replay when it counted.
        if (cur.counted && cur.loops < _maxLoops) _sink.replayed(track, source);
      } else {
        _close(cur, byUser: true);
      }
    }
    _pending = _Session(track, source, durationOf(track));
  }

  // The song that was prepared is playing now.
  void started() {
    if (_resuming) {
      _resuming = false;
      _current?.lastPosMs = -1;
      return;
    }
    final next = _pending;
    if (next == null) return;
    _pending = null;
    _current = next;
  }

  // The player's position. Called often, so it only adds up numbers.
  void position(Duration pos, Duration? duration) {
    final s = _current;
    if (s == null) return;
    if (s.durationMs <= 0 && duration != null && duration > Duration.zero) {
      s.durationMs = duration.inMilliseconds;
    }
    final ms = pos.inMilliseconds;
    final last = s.lastPosMs;
    if (last >= 0) {
      final step = ms - last;
      if (step > 0 && step <= _stepMs) s.listenedMs += step;
    }
    s.lastPosMs = ms;
    if (!s.counted && s.listenedMs >= TasteMath.listenThresholdMs(s.durationMs)) {
      s.counted = true;
      if (s.loops < _maxLoops) _sink.listened(s.track, s.source);
    }
  }

  // The player says the song ended by itself.
  void completed() {
    _current?.completed = true;
  }

  // Repeat one started the song over: that was one more time to the end.
  void looped() {
    final s = _current;
    if (s == null) return;
    if (s.counted && s.loops < _maxLoops) _sink.finished(s.track, s.source);
    s.loops++;
    s.listenedMs = 0;
    s.lastPosMs = -1;
    s.counted = false;
    s.completed = false;
  }

  // Playback stopped, for any reason other than the next song taking over.
  void leave() {
    _pending = null;
    _resuming = false;
    final cur = _current;
    _current = null;
    if (cur != null) _close(cur, byUser: false);
  }

  void _close(_Session s, {required bool byUser}) {
    if (s.loops >= _maxLoops) return;
    final reached = s.listenedMs >= TasteMath.listenThresholdMs(s.durationMs);
    final nearEnd = s.completed ||
        (s.durationMs > 0 && s.lastPosMs >= 0 && s.durationMs - s.lastPosMs <= _endGapMs);
    if (reached) {
      final mostly = s.durationMs > 0 &&
          s.listenedMs >= TasteMath.finishShare * s.durationMs;
      if (nearEnd || mostly) _sink.finished(s.track, s.source);
      return;
    }
    if (byUser && !nearEnd) {
      _sink.skipped(s.track, s.source, TasteMath.skipWeight(s.listenedMs, s.durationMs));
    }
  }
}
