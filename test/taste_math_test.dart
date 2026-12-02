// The expected numbers in this file come from the reference model that the taste engine was
// tuned with: a small Python program that does the same arithmetic step by step. When one of
// these tests fails, the Dart code and the model no longer agree, so look at what changed in
// lib/services/taste_math.dart or listen_tracker.dart before touching the numbers.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:xtify_app/models/track_model.dart';
import 'package:xtify_app/services/listen_tracker.dart';
import 'package:xtify_app/services/taste_math.dart';

const double _eps = 1e-9;
const int _t0 = 1700000000000;
const int _day = 86400000;

Matcher _near(double v) => closeTo(v, _eps);

void main() {
  group('arithmetic', () {
    test('points fade by half after one half life', () {
      expect(TasteMath.decayed(10.0, 0, 60 * _day, 60.0), _near(5.0));
      expect(TasteMath.decayed(10.0, 0, 30 * _day, 60.0), _near(7.0710678118654755));
      expect(TasteMath.decayed(7.5, 5 * _day, 5 * _day, 60.0), _near(7.5));
      expect(TasteMath.decayed(7.5, 9 * _day, 5 * _day, 60.0), _near(7.5));
      expect(TasteMath.decayed(0.0, 0, 5 * _day, 60.0), 0.0);
    });

    test('saturation grows slowly', () {
      expect(TasteMath.sat(0), 0.0);
      expect(TasteMath.sat(1), _near(1.0));
      expect(TasteMath.sat(2), _near(1.6931471805599454));
      expect(TasteMath.sat(5), _near(2.6094379124341005));
      expect(TasteMath.sat(40), _near(4.688879454113936));
      expect(TasteMath.sat(200), _near(6.298317366548036));
    });

    test('affinity', () {
      expect(TasteMath.affinity(0.0, 0.0, 3.0, prior: 0.0), _near(0.0));
      expect(TasteMath.affinity(3.0, 1.0, 3.0, prior: 0.0), _near(0.2857142857142857));
      expect(TasteMath.affinity(0.5, 4.0, 2.0, prior: 0.0), _near(-0.5384615384615384));
      expect(TasteMath.affinity(0.0, 0.0, 2.0, prior: 0.36), _near(0.36));
      expect(TasteMath.affinity(1.2, 0.4, 2.0, prior: 0.3), _near(0.38888888888888884));
      expect(TasteMath.affinity(10.0, 0.0, 3.0, prior: 0.0), _near(0.7692307692307693));
      expect(TasteMath.affinity(0.0, 10.0, 3.0, prior: 0.0), _near(-0.7692307692307693));
      expect(TasteMath.affinity(2.0, 2.0, 2.0, prior: -0.2), _near(-0.06666666666666667));
    });

    test('weights of the auto queue', () {
      expect(TasteMath.pickWeight(1.0), _near(6.0496474644129465));
      expect(TasteMath.pickWeight(0.5), _near(2.45960311115695));
      expect(TasteMath.pickWeight(0.0), _near(1.0));
      expect(TasteMath.pickWeight(-0.1), _near(0.6703200460356393));
      expect(TasteMath.pickWeight(-0.3), _near(0.30119421191220214));
      expect(TasteMath.pickWeight(-0.55), _near(0.11080315836233387));
      expect(TasteMath.excluded(-0.56, 0.0), isTrue);
      expect(TasteMath.excluded(-0.55, 0.0), isFalse);
      expect(TasteMath.excluded(0.9, 0.5), isTrue);
      expect(TasteMath.excluded(0.9, 0.49), isFalse);
    });

    test('choosing an index follows the weights', () {
      const weights = <double>[0.0, 2.0, 0.0, 1.0, 1.0];
      expect(TasteMath.pickIndex(weights, 0.0), 1);
      expect(TasteMath.pickIndex(weights, 0.49), 1);
      expect(TasteMath.pickIndex(weights, 0.5), 3);
      expect(TasteMath.pickIndex(weights, 0.74), 3);
      expect(TasteMath.pickIndex(weights, 0.75), 4);
      expect(TasteMath.pickIndex(weights, 0.999999), 4);
      expect(TasteMath.pickIndex(const <double>[0.0, 0.0], 0.3), -1);
      expect(TasteMath.pickIndex(const <double>[], 0.3), -1);
    });

    test('what counts as listened to, and how much a skip says', () {
      expect(TasteMath.listenThresholdMs(200000), 30000);
      expect(TasteMath.listenThresholdMs(40000), 20000);
      expect(TasteMath.listenThresholdMs(20000), 10000);
      expect(TasteMath.listenThresholdMs(0), 30000);
      expect(TasteMath.listenThresholdMs(59999), 29999);
      expect(TasteMath.skipWeight(0, 200000), _near(1.0));
      expect(TasteMath.skipWeight(10000, 200000), _near(0.8));
      expect(TasteMath.skipWeight(15000, 200000), _near(0.7));
      expect(TasteMath.skipWeight(30000, 200000), _near(0.4));
      expect(TasteMath.skipWeight(60000, 200000), _near(0.4));
      expect(TasteMath.skipWeight(5000, 40000), _near(0.85));
      expect(TasteMath.skipWeight(20000, 40000), _near(0.4));
    });
  });

  group('profile', () {
    TasteProfile replayed() {
      final p = TasteProfile();
      p.record(TasteEvent.listen, 'S1', const [Credit('A', 1.0)], _t0 + 0 * _day, source: TasteSource.chosen, weight: 1.0);
      p.record(TasteEvent.finish, 'S1', const [Credit('A', 1.0)], _t0 + 0 * _day, source: TasteSource.chosen, weight: 1.0);
      p.record(TasteEvent.listen, 'S2', const [Credit('A', 1.0), Credit('B', 0.4)], _t0 + 1 * _day, source: TasteSource.auto, weight: 1.0);
      p.record(TasteEvent.skip, 'S3', const [Credit('C', 1.0)], _t0 + 2 * _day, source: TasteSource.queue, weight: 0.7);
      p.record(TasteEvent.reject, 'S4', const [Credit('C', 1.0)], _t0 + 3 * _day, source: TasteSource.auto, weight: 1.0);
      p.record(TasteEvent.replay, 'S1', const [Credit('A', 1.0)], _t0 + 4 * _day, source: TasteSource.chosen, weight: 1.0);
      p.record(TasteEvent.listen, 'S6', const [Credit('D', 1.0)], _t0 + 4 * _day, source: TasteSource.context, weight: 1.0);
      p.record(TasteEvent.skip, 'S6', const [Credit('D', 1.0)], _t0 + 4 * _day, source: TasteSource.chosen, weight: 0.4);
      p.hideSong('S5', _t0 + 5 * _day);
      p.hideArtist('H', _t0 + 5 * _day);
      return p;
    }

    TasteState library() {
      final s = TasteState();
      s.liked.add('S1');
      s.downloaded.add('S2');
      s.inPlaylists.addAll(const <String, int>{'S1': 2, 'S2': 1, 'S7': 5});
      s.songArtists.addAll(const <String, List<String>>{
        'S1': ['A'],
        'S2': ['A', 'B'],
        'S7': ['G'],
      });
      return s;
    }

    const now = _t0 + 20 * _day;

    test('what the library says is read live', () {
      final s = library();
      expect(s.songPoints('S1'), _near(7.0));
      expect(s.songPoints('S2'), _near(4.5));
      expect(s.songPoints('S7'), _near(3.0));
      expect(s.songPoints('nothing'), _near(0.0));
      expect(s.artistPoints('A'), _near(4.854517744447956));
      expect(s.artistPoints('B'), _near(2.3));
      expect(s.artistPoints('G'), _near(0.8));
      expect(s.artistPoints('nothing'), _near(0.0));
      s.liked.remove('S1');
      s.invalidate();
      expect(s.songPoints('S1'), _near(3.0));
      expect(s.artistPoints('A'), _near(2.854517744447956));
    });

    test('affinity of artists and songs after the replay', () {
      final p = replayed();
      final s = library();
      expect(p.artistAff('A', now, s), _near(0.6846917683754105));
      expect(p.artistAff('B', now, s), _near(0.45066970299049947));
      expect(p.artistAff('C', now, s), _near(-0.1412682778178271));
      expect(p.artistAff('D', now, s), _near(0.08110967826307493));
      expect(p.artistAff('G', now, s), _near(0.2105263157894737));
      expect(p.artistAff('H', now, s), _near(-1.0));
      expect(p.artistAff('Z', now, s), _near(0.0));
      expect(p.songAff('S1', const [Credit('A', 1.0)], now, s), _near(0.8931090022227451));
      expect(p.songAff('S2', const [Credit('A', 1.0), Credit('B', 0.4)], now, s), _near(0.8222362282312011));
      expect(p.songAff('S3', const [Credit('C', 1.0)], now, s), _near(-0.21211454955905804));
      expect(p.songAff('S4', const [Credit('C', 1.0)], now, s), _near(-0.31575389085360367));
      expect(p.songAff('S5', const [Credit('E', 1.0)], now, s), _near(-1.0));
      expect(p.songAff('S6', const [Credit('D', 1.0)], now, s), _near(0.17813145178910542));
      expect(p.songAff('S7', const [Credit('G', 1.0)], now, s), _near(0.6505263157894736));
      expect(p.songAff('X1', const [Credit('A', 1.0)], now, s), _near(0.4108150610252463));
      expect(p.songAff('X2', const [Credit('A', 1.0), Credit('B', 0.4)], now, s), _near(0.3706969926735473));
      expect(p.songAff('X3', const [Credit('H', 1.0)], now, s), _near(-1.0));
      expect(p.songAff('X4', const [Credit('H', 0.4), Credit('A', 1.0)], now, s), _near(0.1220107578751759));
      expect(p.songAff('X5', const [], now, s), _near(0.0));
    });

    test('what is known', () {
      final p = replayed();
      final s = library();
      expect(p.knownSong('S1', s), isTrue);
      expect(p.knownSong('S3', s), isTrue);
      expect(p.knownSong('S5', s), isTrue);
      expect(p.knownSong('S7', s), isTrue);
      expect(p.knownSong('X1', s), isFalse);
      expect(p.knownArtist('A', s), isTrue);
      expect(p.knownArtist('B', s), isTrue);
      expect(p.knownArtist('C', s), isTrue);
      expect(p.knownArtist('D', s), isTrue);
      expect(p.knownArtist('G', s), isTrue);
      expect(p.knownArtist('H', s), isTrue);
      expect(p.knownArtist('Z', s), isFalse);
    });

    test('a hidden song and a hidden artist', () {
      final p = replayed();
      expect(p.isSongHidden('S5'), isTrue);
      expect(p.isSongHidden('S1'), isFalse);
      expect(p.isArtistHidden('H'), isTrue);
      expect(p.isArtistHidden('A'), isFalse);
      expect(p.isSongHidden('H'), isFalse);
    });

    test('taking a hide back leaves the song where it was', () {
      final p = TasteProfile();
      p.record(TasteEvent.listen, 'S1', const [Credit('A', 1.0)], _t0, source: TasteSource.chosen);
      final s = TasteState();
      final before = p.songAff('S1', const [Credit('A', 1.0)], _t0 + _day, s);
      p.hideSong('S1', _t0 + _day);
      expect(p.songAff('S1', const [Credit('A', 1.0)], _t0 + _day, s), -1.0);
      p.unhide('S1', _t0 + _day);
      expect(p.isSongHidden('S1'), isFalse);
      expect(p.songAff('S1', const [Credit('A', 1.0)], _t0 + _day, s), _near(before));
      // later on, a part of the hide has faded: it is taken away by what is left of it
      p.hideSong('S1', _t0 + _day);
      p.unhide('S1', _t0 + 11 * _day);
      final after = p.songAff('S1', const [Credit('A', 1.0)], _t0 + 11 * _day, s);
      final listenedOnly = TasteProfile()
        ..record(TasteEvent.listen, 'S1', const [Credit('A', 1.0)], _t0, source: TasteSource.chosen);
      expect(after, _near(listenedOnly.songAff('S1', const [Credit('A', 1.0)], _t0 + 11 * _day, s)));
    });

    test('unhiding something that is not hidden does nothing', () {
      final p = replayed();
      final s = library();
      final before = p.songAff('S1', const [Credit('A', 1.0)], now, s);
      p.unhide('S1', now);
      p.unhide('nothing', now);
      expect(p.songAff('S1', const [Credit('A', 1.0)], now, s), _near(before));
    });

    test('what the history knew is taken over once', () {
      final p = TasteProfile();
      p.seedArtist('A', 'Artist A', 9, _t0, _t0 + 10 * _day);
      p.seedArtist('A', 'Artist A', 500, _t0, _t0 + 10 * _day);
      p.seedArtist('B', 'Artist B', 0, _t0, _t0 + 10 * _day);
      p.seedSong('S1', 'Song', 'Artist A', _t0);
      p.seedSong('S1', 'Song', 'Artist A', _t0 + _day);
      expect(p.artists.keys, ['A']);
      expect(p.artists['A']!.plays, 9);
      expect(p.songs.keys, ['S1']);
      expect(p.songs['S1']!.plays, 1);
      final s = TasteState();
      expect(p.artistAff('A', _t0 + 10 * _day, s), _near(0.39678815050873495));
    });
  });

  group('saving', () {
    TasteProfile made() {
      final p = TasteProfile();
      p.record(TasteEvent.listen, 'S1', const [Credit('A', 1.0, 'Artist A')], _t0,
          source: TasteSource.chosen, title: 'First', artistText: 'Artist A');
      p.record(TasteEvent.skip, 'S2', const [Credit('B', 1.0, 'Artist B')], _t0 + _day,
          source: TasteSource.auto, weight: 0.8, title: 'Second', artistText: 'Artist B');
      p.hideSong('S3', _t0 + 2 * _day, title: 'Third', artistText: 'Artist C');
      p.hideArtist('C', _t0 + 2 * _day, name: 'Artist C');
      p.seeded = true;
      return p;
    }

    test('a saved profile comes back as it was', () {
      final p = made();
      final text = jsonEncode(p.toJson());
      final back = TasteProfile.fromJson(jsonDecode(text));
      expect(back, isNotNull);
      final q = back!;
      expect(q.seeded, isTrue);
      expect(q.firstMs, p.firstMs);
      expect(q.songs.keys.toSet(), p.songs.keys.toSet());
      expect(q.artists.keys.toSet(), p.artists.keys.toSet());
      expect(q.hidden.keys.toSet(), {'S3', 'C'});
      expect(q.hidden['S3']!.artist, isFalse);
      expect(q.hidden['C']!.artist, isTrue);
      expect(q.hidden['S3']!.label, 'Third');
      expect(q.songs['S1']!.name, 'First');
      expect(q.songs['S1']!.artist, 'Artist A');
      expect(q.songs['S2']!.skips, 1);
      final s = TasteState();
      final now = _t0 + 30 * _day;
      for (final k in ['S1', 'S2', 'S3']) {
        expect(q.songAff(k, const [], now, s), closeTo(p.songAff(k, const [], now, s), 1e-3));
      }
      for (final k in ['A', 'B', 'C']) {
        expect(q.artistAff(k, now, s), closeTo(p.artistAff(k, now, s), 1e-3));
      }
    });

    test('what this version does not know is kept for the next one', () {
      final map = jsonDecode(jsonEncode(made().toJson())) as Map<String, dynamic>;
      map['future'] = {'a': 1, 'b': [1, 2, 3]};
      map['mood'] = 'calm';
      final p = TasteProfile.fromJson(map)!;
      final again = jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>;
      expect(again['future'], {'a': 1, 'b': [1, 2, 3]});
      expect(again['mood'], 'calm');
      expect(again['v'], TasteProfile.version);
    });

    test('a profile of another version is not read', () {
      final map = jsonDecode(jsonEncode(made().toJson())) as Map<String, dynamic>;
      map['v'] = TasteProfile.version + 1;
      expect(TasteProfile.versionOf(map), TasteProfile.version + 1);
      expect(TasteProfile.fromJson(map), isNull);
      expect(TasteProfile.versionOf(<String, dynamic>{}), isNull);
      expect(TasteProfile.versionOf('text'), isNull);
      expect(TasteProfile.fromJson(<String, dynamic>{'songs': {}}), isNull);
      expect(TasteProfile.fromJson([1, 2, 3]), isNull);
      expect(TasteProfile.fromJson(null), isNull);
    });

    test('damaged entries are skipped and never crash', () {
      final p = TasteProfile.fromJson(<String, dynamic>{
        'v': 1,
        'first': 'soon',
        'seeded': 'yes',
        'songs': {
          'ok': {'p': 2, 'n': 1, 't': 5, 'c': 1, 'k': 0, 'l': 5},
          'text': 'nope',
          'neg': {'p': -4, 'n': double.infinity, 't': 5},
          'late': {'p': 1, 't': -3},
          7: {'p': 1},
        },
        'artists': [1, 2],
        'hidden': {'a': ['a', 4, 'Name'], 'b': ['x', 4], 'c': 'q', 'd': ['s']},
      });
      expect(p, isNotNull);
      expect(p!.seeded, isFalse);
      expect(p.firstMs, 0);
      expect(p.songs.keys.toSet(), {'ok', 'neg'});
      expect(p.songs['neg']!.p, 0.0);
      expect(p.songs['neg']!.n, 0.0);
      expect(p.artists, isEmpty);
      expect(p.hidden.keys.toSet(), {'a'});
    });

    test('making the lists shorter never drops what was hidden', () {
      final p = TasteProfile();
      for (var i = 0; i < 30; i++) {
        p.record(TasteEvent.listen, 'song$i', const [Credit('artist', 1.0)], _t0 + i * 1000);
      }
      p.hideSong('song0', _t0);
      p.compact(_t0 + 1000 * _day, maxSongs: 10, maxArtists: 10);
      expect(p.songs.containsKey('song0'), isTrue);
      expect(p.songs.length, lessThanOrEqualTo(10));
      expect(p.artists.containsKey('artist'), isTrue);
      expect(p.isSongHidden('song0'), isTrue);
    });
  });

  group('recommendations', () {
    // Four songs the person likes, each with the list of songs that YouTube Music calls
    // similar. A list item is: song, main artist, featured artist (or '').
    const lists = <String, List<(String, String, String)>>{
      'A1': [
        ('s56', 'U23', ''),
        ('s01', 'U05', ''),
        ('s31', 'U01', ''),
        ('s33', 'U12', ''),
        ('s43', 'U13', ''),
        ('s55', 'U02', ''),
        ('s54', 'U01', 'U11'),
        ('s52', 'U10', 'U24'),
        ('s26', 'H', ''),
        ('s21', 'H', ''),
        ('s35', 'U04', ''),
        ('s18', 'U04', ''),
        ('s40', 'G', 'U16'),
        ('s27', 'U06', ''),
        ('s29', 'U02', ''),
        ('s49', 'U04', 'U14'),
        ('s60', 'U13', ''),
        ('s39', 'U23', ''),
        ('s47', 'U03', ''),
        ('s04', 'U02', ''),
      ],
      'A2': [
        ('s28', 'U05', ''),
        ('s56', 'U23', ''),
        ('s26', 'H', ''),
        ('A1', 'A', ''),
        ('s30', 'U17', ''),
        ('s41', 'U01', ''),
        ('s18', 'U04', ''),
        ('s10', 'U01', 'U13'),
        ('s44', 'U02', 'U04'),
        ('s04', 'U02', ''),
        ('s32', 'U02', ''),
        ('s09', 'U02', ''),
        ('s39', 'U23', ''),
        ('s21', 'H', ''),
        ('s12', 'U22', ''),
        ('s58', 'U18', ''),
        ('s24', 'U16', ''),
        ('s42', 'U14', ''),
        ('s49', 'U04', 'U14'),
        ('s36', 'U11', ''),
      ],
      'F1': [
        ('s58', 'U18', ''),
        ('s54', 'U01', 'U11'),
        ('s33', 'U12', ''),
        ('A1', 'A', ''),
        ('s22', 'U05', ''),
        ('s48', 'U01', ''),
        ('s28', 'U05', ''),
        ('s08', 'U09', ''),
        ('s26', 'H', ''),
        ('s31', 'U01', ''),
        ('s12', 'U22', ''),
        ('s56', 'U23', ''),
        ('s13', 'U02', ''),
        ('G1', 'G', ''),
        ('s02', 'U03', ''),
        ('s24', 'U16', ''),
        ('s59', 'U01', 'U22'),
        ('s45', 'U05', ''),
        ('s20', 'U01', 'U07'),
        ('s06', 'U13', ''),
      ],
      'G1': [
        ('s53', 'U15', ''),
        ('s35', 'U04', ''),
        ('s28', 'U05', ''),
        ('s52', 'U10', 'U24'),
        ('s39', 'U23', ''),
        ('s29', 'U02', ''),
        ('s58', 'U18', ''),
        ('s33', 'U12', ''),
        ('s14', 'U03', ''),
        ('s37', 'U13', ''),
        ('s47', 'U03', ''),
        ('s54', 'U01', 'U11'),
        ('s09', 'U02', ''),
        ('s46', 'U18', ''),
        ('F1', 'F', ''),
        ('s44', 'U02', 'U04'),
        ('s12', 'U22', ''),
        ('s51', 'U01', ''),
        ('s50', 'U02', ''),
        ('s32', 'U02', ''),
      ],
    };

    List<Credit> creditsOf(String main, String feat) =>
        [Credit(main, 1.0), if (feat.isNotEmpty) Credit(feat, 0.4)];

    // (profile, state, songArtists, related lists)
    (TasteProfile, TasteState, Map<String, List<Credit>>, Map<String, RelatedList>) world() {
      final songArtists = <String, List<Credit>>{};
      const seedArtist = <String, String>{'A1': 'A', 'A2': 'A', 'F1': 'F', 'G1': 'G'};
      for (final e in seedArtist.entries) {
        songArtists[e.key] = [Credit(e.value, 1.0)];
      }
      final related = <String, RelatedList>{};
      for (final e in lists.entries) {
        final items = <RelatedItem>[];
        for (final (song, main, feat) in e.value) {
          final cs = creditsOf(main, feat);
          songArtists[song] = cs;
          items.add(RelatedItem(song, cs));
        }
        related[e.key] = RelatedList(e.key, items);
      }
      final p = TasteProfile();
      // songs the person played that are in none of the lists
      songArtists['s40'] = const [Credit('G', 1.0), Credit('U16', 0.4)];
      songArtists['s41'] = const [Credit('U01', 1.0)];
      void rec(int day, TasteEvent kind, String song,
          {TasteSource source = TasteSource.chosen, double weight = 1.0}) {
        p.record(kind, song, songArtists[song]!, _t0 + day * _day, source: source, weight: weight);
      }

      rec(0, TasteEvent.listen, 'A1');
      rec(1, TasteEvent.finish, 'A1');
      rec(2, TasteEvent.listen, 'A2');
      rec(3, TasteEvent.finish, 'F1');
      rec(4, TasteEvent.listen, 'G1');
      rec(5, TasteEvent.finish, 'A2');
      rec(6, TasteEvent.listen, 'F1');
      rec(7, TasteEvent.listen, 's40', source: TasteSource.auto);
      rec(7, TasteEvent.skip, 's41', source: TasteSource.auto, weight: 0.9);
      p.hideSong('s05', _t0 + 8 * _day);
      p.hideArtist('H', _t0 + 8 * _day);
      final s = TasteState();
      s.liked.addAll(const ['A1', 'F1']);
      s.downloaded.add('A2');
      s.inPlaylists.addAll(const <String, int>{'G1': 1, 'A1': 2, 'A2': 1});
      s.songArtists.addAll(const <String, List<String>>{'A1': ['A'], 'A2': ['A'], 'F1': ['F'], 'G1': ['G']});
      return (p, s, songArtists, related);
    }

    const now = _t0 + 12 * _day;

    test('the songs that are asked about', () {
      final (p, s, songArtists, _) = world();
      final seeds = TasteRanking.chooseSeeds(profile: p, state: s, now: now, songArtists: songArtists);
      expect(seeds.map((e) => e.key).toList(), ['A1', 'A2', 'F1', 'G1', 's40']);
      const wantAff = <double>[0.8908010583639848, 0.8593068247105657, 0.8220110988936806, 0.659974024125914, 0.4138318775292295];
      for (var i = 0; i < wantAff.length; i++) {
        expect(seeds[i].aff, _near(wantAff[i]));
      }
      final onlyOne = TasteRanking.chooseSeeds(
          profile: p, state: s, now: now, songArtists: songArtists, playable: (k) => k == 'F1');
      expect(onlyOne.map((e) => e.key).toList(), ['F1']);
    });

    test('the lists of artists and songs match the reference model', () {
      final (p, s, songArtists, related) = world();
      final seeds = TasteRanking.chooseSeeds(profile: p, state: s, now: now, songArtists: songArtists);
      final shelves = TasteRanking.buildShelves(
          profile: p, state: s, now: now, seeds: seeds, related: related, songArtists: songArtists);
      final artists = shelves.artists;
      expect(artists.map((e) => e.key).toList(), ['U02', 'U05', 'U23', 'U18', 'U04', 'U12', 'U03', 'U13', 'U10', 'U22', 'U11', 'U24']);
      const wantArtists = <(String, double, List<String>)>[('U02', 0.5728327464878308, ['A', 'G']), ('U05', 0.3652558889167301, ['A', 'F']), ('U23', 0.259235135161771, ['A', 'G']), ('U18', 0.2024274889084816, ['F', 'G']), ('U04', 0.15916232432430782, ['A', 'G']), ('U12', 0.15342607698009994, ['F', 'A']), ('U03', 0.13842484855378853, ['G', 'F']), ('U13', 0.09305846771536784, ['A', 'G']), ('U10', 0.07544242964942578, ['G', 'A']), ('U22', 0.07460248658034838, ['F', 'A']), ('U11', 0.046849993117573326, ['A', 'F']), ('U24', 0.0317721027633939, ['G', 'A'])];
      for (var i = 0; i < wantArtists.length; i++) {
        expect(artists[i].score, _near(wantArtists[i].$2), reason: 'score of ${wantArtists[i].$1}');
        expect(artists[i].reasons, wantArtists[i].$3, reason: 'reasons of ${wantArtists[i].$1}');
      }
      expect(shelves.reserveArtists.length, 1);
      final songs = shelves.songs;
      expect(songs.map((e) => e.key).toList(), ['s56', 's28', 's33', 's58', 's35', 's29', 's12', 's39', 's52', 's54', 's43', 's47', 's01', 's18', 's53', 's04', 's08', 's37', 's31', 's02']);
      const wantSongs = <(String, double, List<String>)>[('s56', 0.26401986465382604, ['A', 'F']), ('s28', 0.1960421947084858, ['A', 'G']), ('s33', 0.19178259622512492, ['F', 'A']), ('s58', 0.13866878638934496, ['F', 'G']), ('s35', 0.11369087485005074, ['G', 'A']), ('s29', 0.07707223065307728, ['G', 'A']), ('s12', 0.06648605633845406, ['F', 'A']), ('s39', 0.06318369524832557, ['A', 'G']), ('s52', 0.060353943719540636, ['G', 'A']), ('s54', 0.04696720999640121, ['F', 'A']), ('s43', 0.04242609247623174, ['A']), ('s47', 0.0336154554068659, ['G', 'A']), ('s01', 0.029959343651767736, ['A']), ('s18', 0.022987301493109135, ['A']), ('s53', 0.021880842312141564, ['G']), ('s04', 0.01618337148123535, ['A']), ('s08', 0.014534952044549992, ['F']), ('s37', 0.009940071105288167, ['G']), ('s31', 0.009756221695239016, ['A', 'F']), ('s02', 0.00793344163280434, ['F'])];
      for (var i = 0; i < wantSongs.length; i++) {
        expect(songs[i].score, _near(wantSongs[i].$2), reason: 'score of ${wantSongs[i].$1}');
        expect(songs[i].reasons, wantSongs[i].$3, reason: 'reasons of ${wantSongs[i].$1}');
      }
      expect(shelves.reserveSongs.length, 6);
    });

    test('what was shown and ignored comes back lower', () {
      final (p, s, songArtists, related) = world();
      final seeds = TasteRanking.chooseSeeds(profile: p, state: s, now: now, songArtists: songArtists);
      final shelves = TasteRanking.buildShelves(
          profile: p, state: s, now: now, seeds: seeds, related: related, songArtists: songArtists,
          ignored: const <String, int>{'a:U02': 2, 'a:U05': 1, 's:s56': 1, 's:s33': 3});
      final artists = shelves.artists;
      expect(artists.map((e) => e.key).toList(), ['U02', 'U05', 'U23', 'U18', 'U04', 'U12', 'U03', 'U13', 'U10', 'U22', 'U11', 'U24']);
      const wantArtists = <(String, double, List<String>)>[('U02', 0.46399452465514296, ['A', 'G']), ('U05', 0.32873030002505715, ['A', 'F']), ('U23', 0.259235135161771, ['A', 'G']), ('U18', 0.2024274889084816, ['F', 'G']), ('U04', 0.15916232432430782, ['A', 'G']), ('U12', 0.15342607698009994, ['F', 'A']), ('U03', 0.13842484855378853, ['G', 'F']), ('U13', 0.09305846771536784, ['A', 'G']), ('U10', 0.07544242964942578, ['G', 'A']), ('U22', 0.07460248658034838, ['F', 'A']), ('U11', 0.046849993117573326, ['A', 'F']), ('U24', 0.0317721027633939, ['G', 'A'])];
      for (var i = 0; i < wantArtists.length; i++) {
        expect(artists[i].score, _near(wantArtists[i].$2), reason: 'score of ${wantArtists[i].$1}');
        expect(artists[i].reasons, wantArtists[i].$3, reason: 'reasons of ${wantArtists[i].$1}');
      }
      final songs = shelves.songs;
      expect(songs.map((e) => e.key).toList(), ['s28', 's58', 's56', 's35', 's12', 's29', 's39', 's33', 's52', 's54', 's43', 's47', 's01', 's18', 's53', 's04', 's08', 's37', 's31', 's02']);
      const wantSongs = <(String, double, List<String>)>[('s28', 0.24505274338560723, ['A', 'G']), ('s58', 0.1733359829866812, ['F', 'G']), ('s56', 0.16897271337844869, ['A', 'F']), ('s35', 0.11369087485005074, ['G', 'A']), ('s12', 0.08310757042306756, ['F', 'A']), ('s29', 0.07707223065307728, ['G', 'A']), ('s39', 0.06318369524832557, ['A', 'G']), ('s33', 0.06284332113104897, ['F', 'A']), ('s52', 0.060353943719540636, ['G', 'A']), ('s54', 0.04696720999640121, ['F', 'A']), ('s43', 0.04242609247623174, ['A']), ('s47', 0.0336154554068659, ['G', 'A']), ('s01', 0.029959343651767736, ['A']), ('s18', 0.022987301493109135, ['A']), ('s53', 0.021880842312141564, ['G']), ('s04', 0.01618337148123535, ['A']), ('s08', 0.014534952044549992, ['F']), ('s37', 0.009940071105288167, ['G']), ('s31', 0.009756221695239016, ['A', 'F']), ('s02', 0.00793344163280434, ['F'])];
      for (var i = 0; i < wantSongs.length; i++) {
        expect(songs[i].score, _near(wantSongs[i].$2), reason: 'score of ${wantSongs[i].$1}');
        expect(songs[i].reasons, wantSongs[i].$3, reason: 'reasons of ${wantSongs[i].$1}');
      }
    });

    test('nothing the person already knows, hid or plays is suggested', () {
      final (p, s, songArtists, related) = world();
      final seeds = TasteRanking.chooseSeeds(profile: p, state: s, now: now, songArtists: songArtists);
      final shelves = TasteRanking.buildShelves(
          profile: p, state: s, now: now, seeds: seeds, related: related, songArtists: songArtists);
      final artists = [...shelves.artists, ...shelves.reserveArtists].map((e) => e.key).toSet();
      final songs = [...shelves.songs, ...shelves.reserveSongs].map((e) => e.key).toSet();
      expect(artists.intersection({'A', 'F', 'G', 'H'}), isEmpty);
      expect(songs.intersection({'A1', 'A2', 'F1', 'G1', 's05', 's40', 's41'}), isEmpty);
      for (final k in songs) {
        expect(songArtists[k]!.first.key, isNot('H'), reason: 'a song of a hidden artist: $k');
      }
      expect(shelves.songs.length, lessThanOrEqualTo(TasteMath.songsShown));
      expect(shelves.artists.length, lessThanOrEqualTo(TasteMath.artistsShown));
      final perArtist = <String, int>{};
      for (final e in shelves.songs) {
        final main = songArtists[e.key]!.first.key;
        perArtist[main] = (perArtist[main] ?? 0) + 1;
      }
      expect(perArtist.values.every((n) => n <= TasteMath.songsPerArtist), isTrue);
    });

    test('a hidden artist or song is left out at once', () {
      final (p, s, songArtists, related) = world();
      final seeds = TasteRanking.chooseSeeds(profile: p, state: s, now: now, songArtists: songArtists);
      Shelves build() => TasteRanking.buildShelves(
          profile: p, state: s, now: now, seeds: seeds, related: related, songArtists: songArtists);
      final before = build();
      final firstArtist = before.artists.first.key;
      final firstSong = before.songs.first.key;
      p.hideArtist(firstArtist, now);
      p.hideSong(firstSong, now);
      final after = build();
      final keys = [...after.artists, ...after.reserveArtists].map((e) => e.key);
      expect(keys, isNot(contains(firstArtist)));
      final songKeys = [...after.songs, ...after.reserveSongs].map((e) => e.key);
      expect(songKeys, isNot(contains(firstSong)));
      for (final k in songKeys) {
        expect(songArtists[k]!.first.key, isNot(firstArtist));
      }
    });
  });

  group('listening', () {
    Track song(String id, {String duration = '3:20'}) => Track(
          id: id,
          title: 'Title $id',
          artist: 'Artist',
          album: '',
          duration: duration,
          imageUrl: '',
          previewUrl: '',
        );

    // Plays [from]..[to] (milliseconds) one second at a time, as the player reports it.
    void play(ListenTracker t, int from, int to, {Duration? total}) {
      for (var ms = from; ms <= to; ms += 1000) {
        t.position(Duration(milliseconds: ms), total);
      }
    }

    test('how long a song is, from its text', () {
      expect(ListenTracker.durationOf(song('a', duration: '3:45')), 225000);
      expect(ListenTracker.durationOf(song('a', duration: '1:02:10')), 3730000);
      expect(ListenTracker.durationOf(song('a', duration: '0:40')), 40000);
      expect(ListenTracker.durationOf(song('a', duration: 'abc')), 0);
      expect(ListenTracker.durationOf(song('a', duration: '')), 0);
    });

    test('a song that plays to its end was listened to and finished', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a'), TasteSource.chosen, resume: false);
      t.started();
      play(t, 0, 200000);
      t.completed();
      t.prepare(song('b'), TasteSource.auto, resume: false);
      expect(sink.log, ['listened a chosen', 'finished a chosen']);
    });

    test('the next song taking over early is a skip, the earlier the clearer', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a'), TasteSource.auto, resume: false);
      t.started();
      play(t, 0, 10000);
      t.prepare(song('b'), TasteSource.auto, resume: false);
      expect(sink.log, ['skipped a auto']);
      expect(sink.weight, _near(0.8));
    });

    test('a seek forward does not count as listening', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a'), TasteSource.chosen, resume: false);
      t.started();
      play(t, 0, 10000);
      play(t, 100000, 105000);
      t.prepare(song('b'), TasteSource.chosen, resume: false);
      expect(sink.log, ['skipped a chosen']);
      expect(sink.weight, _near(0.7));
    });

    test('leaving before the end is not a skip when nothing took over', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a'), TasteSource.chosen, resume: false);
      t.started();
      play(t, 0, 5000);
      t.leave();
      expect(sink.log, isEmpty);
    });

    test('a song left in its last seconds is not a skip', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a'), TasteSource.chosen, resume: false);
      t.started();
      play(t, 190000, 198000);
      t.prepare(song('b'), TasteSource.chosen, resume: false);
      expect(sink.log, isEmpty);
    });

    test('a short song counts after half of it', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a', duration: '0:40'), TasteSource.chosen, resume: false);
      t.started();
      play(t, 0, 19000);
      expect(sink.log, isEmpty);
      play(t, 20000, 21000);
      expect(sink.log, ['listened a chosen']);
    });

    test('starting a song that counted again is a replay', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a'), TasteSource.chosen, resume: false);
      t.started();
      play(t, 0, 40000);
      t.prepare(song('a'), TasteSource.chosen, resume: false);
      expect(sink.log, ['listened a chosen', 'replayed a chosen']);
    });

    test('opening the same sound again after a problem is the same listen', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a'), TasteSource.chosen, resume: false);
      t.started();
      play(t, 0, 20000);
      t.prepare(song('a'), TasteSource.chosen, resume: true);
      t.started();
      play(t, 20000, 40000);
      t.leave();
      expect(sink.log, ['listened a chosen']);
    });

    test('repeat one counts the first loops only', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a', duration: '1:00'), TasteSource.chosen, resume: false);
      t.started();
      for (var i = 0; i < 6; i++) {
        play(t, 0, 60000);
        t.looped();
      }
      t.leave();
      expect(sink.log, [
        'listened a chosen', 'finished a chosen',
        'listened a chosen', 'finished a chosen',
        'listened a chosen', 'finished a chosen',
      ]);
    });

    test('a song that fails to start is not counted at all', () {
      final sink = _Sink();
      final t = ListenTracker(sink);
      t.prepare(song('a'), TasteSource.chosen, resume: false);
      t.leave();
      t.prepare(song('b'), TasteSource.chosen, resume: false);
      t.started();
      play(t, 0, 3000);
      t.leave();
      expect(sink.log, isEmpty);
    });
  });
}

class _Sink implements ListenSink {
  final List<String> log = <String>[];
  double weight = 0.0;

  @override
  void listened(Track track, TasteSource source) => log.add('listened ${track.id} ${source.name}');

  @override
  void finished(Track track, TasteSource source) => log.add('finished ${track.id} ${source.name}');

  @override
  void replayed(Track track, TasteSource source) => log.add('replayed ${track.id} ${source.name}');

  @override
  void skipped(Track track, TasteSource source, double weight) {
    log.add('skipped ${track.id} ${source.name}');
    this.weight = weight;
  }
}
