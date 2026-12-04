import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import 'audio_service.dart';

class NowPlaying {
  NowPlaying._();
  static final NowPlaying instance = NowPlaying._();

  final ValueNotifier<String?> id = ValueNotifier<String?>(null);
  StreamSubscription<MediaItem?>? _sub;

  void start() {
    if (_sub != null) return;
    final handler = XtifyAudioHandler.instance;
    id.value = handler.mediaItem.valueOrNull?.id;
    _sub = handler.mediaItem.listen(
      (item) {
        final next = item?.id;
        if (id.value != next) id.value = next;
      },
      onError: (Object e) => debugPrint('now playing: $e'),
    );
  }
}
