part of 'player_sheet.dart';

class _GlassOverlay extends StatelessWidget {
  const _GlassOverlay();

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, (inset > 12 ? inset : 12) + 4),
        child: const MiniPlayer(gap: 0),
      ),
    );
  }
}

class MiniPlayer extends StatelessWidget {
  final double gap;

  const MiniPlayer({super.key, this.gap = 10});

  @override
  Widget build(BuildContext context) {
    if (DesktopScope.isWide(context)) return const SizedBox.shrink();
    final h = XtifyAudioHandler.instance;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [DownloadBanner(), SignInStrip()],
          ),
        ),
        StreamBuilder<MediaItem?>(
          stream: h.mediaItem,
          initialData: h.mediaItem.valueOrNull,
          builder: (context, snap) {
            final item = snap.data;
            return AnimatedSwitcher(
              duration: AppMotion.scaled(context, AppMotion.medium),
              switchInCurve: AppMotion.curve,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => SizeTransition(
                sizeFactor: anim,
                alignment: Alignment.topLeft,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.9, end: 1).animate(anim),
                  child: child,
                ),
              ),
              child: item == null
                  ? const SizedBox.shrink(key: ValueKey('none'))
                  : Padding(
                      key: const ValueKey('capsule'),
                      padding: EdgeInsets.only(bottom: gap),
                      child: _MiniCapsule(item: item),
                    ),
            );
          },
        ),
      ],
    );
  }
}

class _MiniCapsule extends StatefulWidget {
  final MediaItem item;

  const _MiniCapsule({required this.item});

  @override
  State<_MiniCapsule> createState() => _MiniCapsuleState();
}

class _MiniCapsuleState extends State<_MiniCapsule> {
  late final Stream<Duration> _position = AudioService.position;

  @override
  Widget build(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    final item = widget.item;
    return Semantics(
      button: true,
      hint: 'Opens the player',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => openFullPlayer(context),
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < -250) openFullPlayer(context);
        },
        child: GlassSurface(
          radius: 36,
          blur: Glass.blurThick,
          tint: 0.08,
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
          child: Row(
            children: [
              ArtImage(
                url: item.artUri?.toString() ?? '',
                size: 52,
                circular: true,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedSwitcher(
                  duration: AppMotion.scaled(context, AppMotion.medium),
                  switchInCurve: AppMotion.curve,
                  child: Column(
                    key: ValueKey(item.id),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.artist ?? 'Unknown Artist',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              StreamBuilder<PlaybackState>(
                stream: h.playbackState,
                initialData: h.playbackState.valueOrNull,
                builder: (context, state) => _MiniPlay(
                  playing: state.data?.playing ?? false,
                  duration: item.duration,
                  position: _position,
                ),
              ),
              Pressable(
                label: 'Next song',
                haptic: true,
                scale: 0.86,
                focusRadius: 24,
                debounce: const Duration(milliseconds: 200),
                onTap: h.skipToNext,
                child: const SizedBox(
                  width: 46,
                  height: 50,
                  child: Icon(
                    Icons.skip_next_rounded,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniPlay extends StatelessWidget {
  final bool playing;
  final Duration? duration;
  final Stream<Duration> position;

  const _MiniPlay({
    required this.playing,
    required this.duration,
    required this.position,
  });

  @override
  Widget build(BuildContext context) {
    final accent = context.accent;
    final total = duration?.inMilliseconds ?? 0;
    return Pressable(
      label: playing ? 'Pause' : 'Play',
      haptic: true,
      scale: 0.9,
      focusRadius: 25,
      debounce: const Duration(milliseconds: 120),
      onTap: () {
        if (playing) {
          XtifyAudioHandler.instance.pause();
        } else {
          XtifyAudioHandler.instance.play();
        }
      },
      child: SizedBox(
        width: 50,
        height: 50,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ExcludeSemantics(
              child: StreamBuilder<Duration>(
                stream: position,
                builder: (context, snap) {
                  final pos = snap.data?.inMilliseconds ?? 0;
                  final v = total <= 0 ? 0.0 : (pos / total).clamp(0.0, 1.0).toDouble();
                  return CustomPaint(
                    size: const Size(50, 50),
                    painter: _RingPainter(value: v, color: accent.fill),
                  );
                },
              ),
            ),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: accent.fill, shape: BoxShape.circle),
              child: AnimatedSwitcher(
                duration: AppMotion.scaled(context, AppMotion.fast),
                transitionBuilder: (child, anim) => ScaleTransition(
                  scale: anim,
                  child: FadeTransition(opacity: anim, child: child),
                ),
                child: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  key: ValueKey(playing),
                  color: accent.onFill,
                  size: 25,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final Color color;

  const _RingPainter({required this.value, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1.5);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white.withValues(alpha: 0.18),
    );
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}

Future<void> openFullPlayer(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      settings: const RouteSettings(name: 'player'),
      transitionDuration: const Duration(milliseconds: 520),
      reverseTransitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (_, _, _) => const FullPlayerPage(),
      transitionsBuilder: (context, animation, _, child) {
        final eased = animation.drive(CurveTween(curve: Curves.easeOutQuart));
        return SlideTransition(
          position: eased.drive(
            Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero),
          ),
          child: child,
        );
      },
    ),
  );
}

class FullPlayerPage extends StatefulWidget {
  const FullPlayerPage({super.key});

  @override
  State<FullPlayerPage> createState() => _FullPlayerPageState();
}

class _FullPlayerPageState extends State<FullPlayerPage>
    with SingleTickerProviderStateMixin {
  late final Stream<Duration> _position = AudioService.position;
  final ValueNotifier<double> _drag = ValueNotifier<double>(0);
  late final AnimationController _snap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  )..addListener(_onSnap);
  double _from = 0;

  @override
  void dispose() {
    _snap.dispose();
    _drag.dispose();
    super.dispose();
  }

  void _onSnap() {
    _drag.value = _from * (1 - Curves.easeOutCubic.transform(_snap.value));
  }

  void _close() {
    if (mounted) Navigator.of(context).maybePop();
  }

  void _dragUpdate(DragUpdateDetails d) {
    _snap.stop();
    _drag.value = (_drag.value + d.delta.dy).clamp(0.0, 2000.0).toDouble();
  }

  void _dragEnd(DragEndDetails d) {
    if (_drag.value > 140 || (d.primaryVelocity ?? 0) > 800) {
      _close();
      return;
    }
    _from = _drag.value;
    _snap.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return ValueListenableBuilder<double>(
      valueListenable: _drag,
      child: Material(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const RepaintBoundary(child: _PlayerBackdrop()),
            ListView(
              padding: EdgeInsets.only(bottom: media.padding.bottom),
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.screen,
                    media.padding.top + 8,
                    AppSpacing.screen,
                    0,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 40,
                        height: 5,
                        decoration: BoxDecoration(
                          color: Glass.white(0.32),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          GlassIconButton(
                            icon: Icons.keyboard_arrow_down_rounded,
                            tooltip: 'Close player',
                            onPressed: _close,
                          ),
                          const Expanded(
                            child: Text(
                              'Now playing',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 44),
                        ],
                      ),
                    ],
                  ),
                ),
                _expanded(context),
              ],
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: media.padding.top + 28,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onVerticalDragUpdate: _dragUpdate,
                onVerticalDragEnd: _dragEnd,
              ),
            ),
          ],
        ),
      ),
      builder: (context, drag, child) {
        final corner = (drag / 60).clamp(0.0, 1.0).toDouble() * 36;
        return Transform.translate(
          offset: Offset(0, drag),
          child: ClipRRect(
            borderRadius: BorderRadius.vertical(top: Radius.circular(corner)),
            child: child,
          ),
        );
      },
    );
  }

  Widget _expanded(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screen,
        12,
        AppSpacing.screen,
        24 + _bottomFade,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ArtBreath(
            child: StreamBuilder<MediaItem?>(
              stream: h.mediaItem,
              initialData: h.mediaItem.valueOrNull,
              builder: (context, snapshot) {
                final url = snapshot.data?.artUri?.toString() ?? '';
                final side = math.max(
                  0.0,
                  math.min(
                    MediaQuery.sizeOf(context).width - 2 * AppSpacing.screen,
                    360.0,
                  ),
                );
                return AnimatedSwitcher(
                  duration: AppMotion.medium,
                  switchInCurve: AppMotion.curve,
                  child: Container(
                    key: ValueKey(url),
                    width: side,
                    height: side,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.7),
                          blurRadius: 30,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: ArtImage(url: url, size: side, radius: 26),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 24),
          StreamBuilder<MediaItem?>(
            stream: h.mediaItem,
            initialData: h.mediaItem.valueOrNull,
            builder: (context, snapshot) {
              final mediaItem = snapshot.data;
              if (mediaItem == null) return const SizedBox.shrink();
              return Column(
                children: [
                  Text(
                    mediaItem.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    mediaItem.artist ?? 'Unknown Artist',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 15,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          _scrubberBar(context, _position),
          const SizedBox(height: 8),
          const _MainControls(),
          const SizedBox(height: 16),
          const PlayerActionRow(),
          const SizedBox(height: 28),
          const Row(
            children: [
              Expanded(
                child: Text(
                  'Up next',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              AutoQueueGear(),
            ],
          ),
          const AutoQueueNotice(),
          const SizedBox(height: 8),
          const _UpNextList(),
          const SizedBox(height: 28),
          const LyricsSection(titleSize: 18),
        ],
      ),
    );
  }
}

class _ArtBreath extends StatelessWidget {
  final Widget child;

  const _ArtBreath({required this.child});

  @override
  Widget build(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    return StreamBuilder<PlaybackState>(
      stream: h.playbackState,
      initialData: h.playbackState.valueOrNull,
      builder: (context, snap) => AnimatedScale(
        scale: (snap.data?.playing ?? false) ? 1 : 0.9,
        duration: AppMotion.scaled(context, AppMotion.slow),
        curve: AppMotion.spring,
        child: child,
      ),
    );
  }
}

class _PlayerBackdrop extends StatelessWidget {
  const _PlayerBackdrop();

  @override
  Widget build(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    return StreamBuilder<MediaItem?>(
      stream: h.mediaItem,
      initialData: h.mediaItem.valueOrNull,
      builder: (context, snap) {
        final url = snap.data?.artUri?.toString() ?? '';
        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black),
            if (url.isNotEmpty)
              AnimatedSwitcher(
                duration: AppMotion.scaled(context, AppMotion.slow),
                child: SizedBox.expand(
                  key: ValueKey(url),
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: ColorFiltered(
                      colorFilter: const ColorFilter.matrix(<double>[
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0, 0, 0, 1, 0,
                      ]),
                      child: Image(
                        image: ResizeImage(artProviderFor(url), width: 64),
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.high,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x8C000000), Color(0xD9000000), Color(0xFF000000)],
                  stops: [0, 0.5, 0.9],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
