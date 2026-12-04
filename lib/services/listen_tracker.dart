import '../models/track_model.dart';
import 'taste_math.dart';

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

class ListenTracker {
  ListenTracker(this._sink);

  static const int _stepMs = 1500;

  static const int _endGapMs = 3000;

  static const int _maxLoops = 3;

  final ListenSink _sink;
  _Session? _current;
  _Session? _pending;
  bool _resuming = false;

  static int durationOf(Track t) {
    final parts = t.duration.split(':').map(int.tryParse).toList();
    if (parts.isEmpty || parts.any((p) => p == null)) return 0;
    var seconds = 0;
    for (final p in parts) {
      seconds = seconds * 60 + p!;
    }
    return seconds * 1000;
  }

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
        if (cur.counted && cur.loops < _maxLoops) _sink.replayed(track, source);
      } else {
        _close(cur, byUser: true);
      }
    }
    _pending = _Session(track, source, durationOf(track));
  }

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

  void completed() {
    _current?.completed = true;
  }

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
