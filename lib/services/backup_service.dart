import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../models/playlist_model.dart';
import 'playlist_service.dart';
import 'vault_crypto.dart';

class BackupException implements Exception {
  final String message;
  const BackupException(this.message);

  @override
  String toString() => message;
}

class BackupNeedsPassphrase implements Exception {
  const BackupNeedsPassphrase();
}

class BackupWrongPassphrase implements Exception {
  const BackupWrongPassphrase();
}

// A copy of the playlists in one file that the person saves wherever they
// like. It holds Favourites and the playlists they made, as song lists only.
// Downloaded files, history, settings and the YouTube sign-in are never in it.
//
// The file is plain JSON, or locked with a passphrase. The key comes from the
// passphrase with PBKDF2 (HMAC-SHA256, the number of rounds is saved in the
// file) and the data is sealed with the same cipher the app storage uses. The
// passphrase is never saved anywhere. Making a copy never changes the playlists
// in the app, so a forgotten passphrase only makes that one file unreadable.
class BackupService {
  BackupService._();

  static const List<int> _magic = [0x58, 0x42, 0x4B, 0x31];
  static const String _label = 'xtify-backup/v1';
  static const int _rounds = 120000;
  static const int _minRounds = 1000;
  static const int _maxRounds = 1000000;
  static const int _saltLength = 16;
  static const int _headLength = 8 + _saltLength;

  static const int maxBytes = 64 * 1024 * 1024;
  static const int minPassphrase = 8;

  static bool isEncrypted(Uint8List bytes) {
    if (bytes.length < _headLength + VaultCrypto.overhead) return false;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  // Downloads is the list of files on this device, so it is left out.
  static List<Playlist> playlistsToSave() => [
        for (final p in PlaylistService.instance.playlists.value)
          if (p.id != PlaylistService.downloadsId) p,
      ];

  static int songsIn(List<Playlist> lists) =>
      lists.fold<int>(0, (n, p) => n + p.tracks.length);

  static String fileName({required bool locked}) {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final day = '${now.year}-${two(now.month)}-${two(now.day)}';
    return 'xtify-playlists-$day.${locked ? 'xtbk' : 'json'}';
  }

  static Future<Uint8List> pack(List<Playlist> lists, {String? passphrase}) async {
    final text = jsonEncode(<String, dynamic>{
      'app': 'xtify',
      'kind': 'playlists',
      'format': 1,
      'saved': DateTime.now().toUtc().toIso8601String(),
      'playlists': [for (final p in lists) p.toJson()],
    });
    final plain = Uint8List.fromList(utf8.encode(text));
    if (passphrase == null) return plain;
    if (plain.length > VaultCrypto.maxLength) {
      throw const BackupException('There is too much to save in one file.');
    }
    final salt = VaultCrypto.randomBytes(_saltLength);
    final box = VaultCrypto(await _stretch(passphrase, salt, _rounds));
    final sealed = box.seal(plain, _label);
    // What is about to be saved has to open again with the same key.
    final back = box.open(sealed, _label);
    if (back == null || back.length != plain.length) {
      throw const BackupException(
        'The file could not be locked on this device, so nothing was saved.',
      );
    }
    final out = BytesBuilder(copy: false)
      ..add(_magic)
      ..add(_u32(_rounds))
      ..add(salt)
      ..add(sealed);
    return out.takeBytes();
  }

  static Future<List<Playlist>> unpack(Uint8List bytes, {String? passphrase}) async {
    if (bytes.length > maxBytes) {
      throw const BackupException('This file is too big to be a playlist backup.');
    }
    var plain = bytes;
    if (isEncrypted(bytes)) {
      if (passphrase == null) throw const BackupNeedsPassphrase();
      final rounds = ByteData.sublistView(bytes, 4, 8).getUint32(0, Endian.big);
      if (rounds < _minRounds || rounds > _maxRounds) {
        throw const BackupException('This backup file is damaged.');
      }
      final salt = Uint8List.fromList(bytes.sublist(8, _headLength));
      final sealed = Uint8List.fromList(bytes.sublist(_headLength));
      final box = VaultCrypto(await _stretch(passphrase, salt, rounds));
      final opened = box.open(sealed, _label);
      if (opened == null) throw const BackupWrongPassphrase();
      plain = opened;
    }
    return _parse(plain);
  }

  static List<Playlist> _parse(Uint8List plain) {
    Object? data;
    try {
      data = jsonDecode(utf8.decode(plain));
    } catch (_) {
      throw const BackupException('This file is not a Xtify playlist backup.');
    }
    final Object? list = data is Map ? data['playlists'] : data;
    if (list is! List) {
      throw const BackupException('This file is not a Xtify playlist backup.');
    }
    final out = <Playlist>[];
    for (final item in list) {
      try {
        if (item is! Map) continue;
        final p = Playlist.fromJson(Map<String, dynamic>.from(item));
        if (p.id.isEmpty || p.id == PlaylistService.downloadsId) continue;
        out.add(p);
      } catch (_) {}
    }
    if (out.isEmpty) {
      throw const BackupException('There are no playlists in this file.');
    }
    return out;
  }

  static Uint8List _u32(int value) {
    final out = Uint8List(4);
    ByteData.sublistView(out).setUint32(0, value, Endian.big);
    return out;
  }

  static Future<Uint8List> _stretch(String passphrase, Uint8List salt, int rounds) async {
    final secret = Uint8List.fromList(utf8.encode(passphrase));
    try {
      return await Isolate.run<Uint8List>(() => _pbkdf2(secret, salt, rounds));
    } catch (e) {
      debugPrint('backup: making the key in the background failed, doing it here: $e');
      return _pbkdf2(secret, salt, rounds);
    }
  }

  // PBKDF2 with HMAC-SHA256 and a single 32 byte block.
  static Uint8List _pbkdf2(Uint8List secret, Uint8List salt, int rounds) {
    final mac = Hmac(sha256, secret);
    final first = Uint8List(salt.length + 4)..setRange(0, salt.length, salt);
    first[first.length - 1] = 1;
    var block = Uint8List.fromList(mac.convert(first).bytes);
    final out = Uint8List.fromList(block);
    for (var i = 1; i < rounds; i++) {
      block = Uint8List.fromList(mac.convert(block).bytes);
      for (var j = 0; j < out.length; j++) {
        out[j] ^= block[j];
      }
    }
    return out;
  }
}
