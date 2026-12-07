import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import '../desktop/desktop_scope.dart';
import 'download_widgets.dart';
import 'glass.dart';
import 'media_tile.dart';
import 'pressable.dart';
import 'rack.dart';
import 'studio.dart';
import 'youtube_link.dart';
import '../screens/queue_screen.dart';
import '../models/track_model.dart';
import '../theme/app_theme.dart';
import 'favourite_button.dart';
import 'lyrics_section.dart';
import 'playlist_sheets.dart';
import 'signin_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_video_progress_bar/audio_video_progress_bar.dart';
import 'package:xtify_app/services/audio_service.dart';
import 'package:xtify_app/services/auto_queue_settings.dart';
import 'package:rxdart/rxdart.dart';

part 'player_glass.dart';

const double _collapsedFraction = 0.11;
const double _expandedFraction = 0.70;
const double _studioExpandedFraction = 0.93;
const double _studioInset = 10;
const double _studioLift = 8;
const double _studioRadius = 14;
const double _studioMini = 62;
const int _collapsedPercent = 11;
const double kPlayerSettle = 0.005;
const double _bottomFade = 56;

double _reveal(double extent) =>
    ((extent - _collapsedFraction) / 0.2).clamp(0.0, 1.0).toDouble();

class PlayerSheet extends StatefulWidget {
  const PlayerSheet({super.key});

  @override
  State<PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<PlayerSheet> {
  final ValueNotifier<double> _extent = ValueNotifier<double>(_collapsedFraction);
  final DraggableScrollableController _ctl = DraggableScrollableController();

  ScrollController? _scroll;
  bool _rewindQueued = false;

  late final Stream<Duration> _position = AudioService.position;

  @override
  void dispose() {
    _extent.dispose();
    _ctl.dispose();
    super.dispose();
  }

  bool get _down => _extent.value <= _collapsedFraction + kPlayerSettle;

  void _queueRewind() {
    if (_rewindQueued) return;
    _rewindQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rewindQueued = false;
      if (!mounted || !_down) return;
      final list = _scroll;
      if (list == null || !list.hasClients || list.offset <= 0) return;
      list.jumpTo(0);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  double _maxFraction() =>
      context.studio ? _studioExpandedFraction : _expandedFraction;

  void _expand() {
    if (!_ctl.isAttached) return;
    _ctl.animateTo(
      _maxFraction(),
      duration: AppMotion.medium,
      curve: AppMotion.curve,
    );
  }

  void _collapse() {
    if (!_ctl.isAttached || _extent.value <= _collapsedFraction + kPlayerSettle) return;
    _ctl.animateTo(
      _collapsedFraction,
      duration: AppMotion.medium,
      curve: AppMotion.curve,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (DesktopScope.isWide(context)) return const SizedBox.shrink();
    if (context.glass) return const _GlassOverlay();
    return ValueListenableBuilder<double>(
      valueListenable: _extent,
      builder: (context, extent, child) => PopScope(
        canPop: extent <= _collapsedFraction + kPlayerSettle,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _collapse();
        },
        child: child!,
      ),
      child: _stack(context),
    );
  }

  Widget _stack(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<DraggableScrollableNotification>(
          onNotification: (n) {
            _extent.value = n.extent;
            if (_down) _queueRewind();
            return false;
          },
          child: NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.depth == 0 && n.metrics.pixels > 0 && _down) _queueRewind();
              return false;
            },
            child: _sheet(context),
          ),
        ),
        Positioned.fill(
          child: Column(
            children: [
              Expanded(
                flex: 100 - _collapsedPercent,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: ValueListenableBuilder<double>(
                        valueListenable: _extent,
                        builder: (_, e, child) => IgnorePointer(
                          ignoring: e > 0.2,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 200),
                            opacity: e > 0.2 ? 0 : 1,
                            child: child,
                          ),
                        ),
                        child: const Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DownloadBanner(),
                            SignInStrip(),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(flex: _collapsedPercent),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sheet(BuildContext context) {
    return DraggableScrollableSheet(
      controller: _ctl,
      initialChildSize: _collapsedFraction,
      minChildSize: _collapsedFraction,
      maxChildSize: _maxFraction(),
      snap: true,
      snapSizes: [_collapsedFraction, _maxFraction()],
      builder: (context, scrollController) {
        _scroll = scrollController;
        if (context.studio) return _studioSurface(context, scrollController);
        final rack = context.rack;
        final radius = BorderRadius.vertical(
          top: Radius.circular(rack ? 8 : AppRadius.sheet),
        );
        final panel = DecoratedBox(
          decoration: BoxDecoration(
            color: rack
                ? RackColors.panel
                : const Color(0xFF0C0C0C).withValues(alpha: 0.66),
            borderRadius: radius,
            border: Border(
              top: BorderSide(color: rack ? RackColors.line : AppColors.hairline),
            ),
          ),
          child: ValueListenableBuilder<double>(
            valueListenable: _extent,
            builder: (context, extent, child) {
              final feather = _bottomFade * _reveal(extent);
              return ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (rect) {
                  final start = rect.height <= 0
                      ? 1.0
                      : (1 - feather / rect.height).clamp(0.0, 1.0).toDouble();
                  return LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [Colors.white, Colors.white, Colors.transparent],
                    stops: [0.0, start, 1.0],
                  ).createShader(rect);
                },
                child: child,
              );
            },
            child: ListView(
              controller: scrollController,
              padding: EdgeInsets.zero,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 6),
                  child: Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
                _buildHeader(context),
                ValueListenableBuilder<double>(
                  valueListenable: _extent,
                  builder: (context, extent, child) =>
                      Opacity(opacity: _reveal(extent), child: child),
                  child: _buildExpandedContent(context),
                ),
              ],
            ),
          ),
        );
        return ClipRRect(
          borderRadius: radius,
          child: rack
              ? panel
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: panel,
                ),
        );
      },
    );
  }

  Widget _studioSurface(BuildContext outer, ScrollController scrollController) {
    final expanded = _studioExpanded(outer);
    return LayoutBuilder(
      builder: (context, box) => ValueListenableBuilder<double>(
        valueListenable: _extent,
        child: expanded,
        builder: (context, extent, child) {
          final r = _reveal(extent);
          final inset = _studioInset * (1 - r);
          final lift = _studioLift * (1 - r);
          final slack =
              math.max(0.0, box.maxHeight - lift - _studioMini) * (1 - r) / 2;
          final radius = BorderRadius.vertical(
            top: const Radius.circular(_studioRadius),
            bottom: Radius.circular(_studioRadius * (1 - r)),
          );
          final feather = _bottomFade * r;
          return Padding(
            padding: EdgeInsets.fromLTRB(inset, 0, inset, lift),
            child: ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: StudioColors.card.withValues(alpha: 0.8 + 0.12 * r),
                    borderRadius: radius,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.12 * (1 - r)),
                      width: 0.5,
                    ),
                  ),
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) {
                      final start = rect.height <= 0
                          ? 1.0
                          : (1 - feather / rect.height).clamp(0.0, 1.0).toDouble();
                      return LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: const [Colors.white, Colors.white, Colors.transparent],
                        stops: [0.0, start, 1.0],
                      ).createShader(rect);
                    },
                    child: ListView(
                      controller: scrollController,
                      padding: EdgeInsets.zero,
                      children: [
                        _studioHeader(context, slack, r),
                        Opacity(opacity: r, child: child),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _studioHeader(BuildContext context, double slack, double r) {
    final h = XtifyAudioHandler.instance;
    final shown = 1 - r;
    return ClipRect(
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: shown,
        child: Opacity(
          opacity: shown,
          child: StreamBuilder<MediaItem?>(
            stream: h.mediaItem,
            initialData: h.mediaItem.valueOrNull,
            builder: (context, itemSnap) {
              final mediaItem = itemSnap.data;
              if (mediaItem == null) {
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                      AppSpacing.screen, 20 + slack, AppSpacing.screen, 20),
                  child: Text(
                    'Nothing playing',
                    style: StudioText.row.copyWith(color: StudioColors.secondary),
                  ),
                );
              }
              return Semantics(
                button: true,
                hint: 'Opens the player',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _expand,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(10, 7 + slack, 2, 5 + slack),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            ArtImage(
                              url: mediaItem.artUri?.toString() ?? '',
                              size: 44,
                              radius: 8,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    mediaItem.title,
                                    style: StudioText.row,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    mediaItem.artist ?? 'Unknown Artist',
                                    style: StudioText.sub,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            StreamBuilder<PlaybackState>(
                              stream: h.playbackState,
                              initialData: h.playbackState.valueOrNull,
                              builder: (context, stateSnap) => _PlayPauseButton(
                                playing: stateSnap.data?.playing ?? false,
                                size: 34,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Next song',
                              iconSize: 28,
                              color: Colors.white,
                              icon: const Icon(Icons.skip_next_rounded),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                h.skipToNext();
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ExcludeSemantics(
                            child: _MiniProgress(
                              duration: mediaItem.duration,
                              position: _position,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _studioExpanded(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    final side =
        math.max(0.0, math.min(MediaQuery.sizeOf(context).width - 56, 340.0));
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen, 0, AppSpacing.screen, 24 + _bottomFade),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 20),
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2.5),
                ),
              ),
            ),
          ),
          StreamBuilder<MediaItem?>(
            stream: h.mediaItem,
            builder: (context, snapshot) {
              final url = snapshot.data?.artUri?.toString() ?? '';
              return Center(
                child: StreamBuilder<PlaybackState>(
                  stream: h.playbackState,
                  initialData: h.playbackState.valueOrNull,
                  builder: (context, state) => AnimatedScale(
                    scale: (state.data?.playing ?? false) ? 1.0 : 0.88,
                    duration: AppMotion.scaled(context, AppMotion.medium),
                    curve: AppMotion.curve,
                    child: AnimatedSwitcher(
                      duration: AppMotion.medium,
                      switchInCurve: AppMotion.curve,
                      child: Container(
                        key: ValueKey(url),
                        width: side,
                        height: side,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(studioArtRadius(side)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.5),
                              blurRadius: 24,
                              offset: const Offset(0, 12),
                            ),
                          ],
                        ),
                        child: ArtImage(url: url, size: side, radius: 8),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 26),
          StreamBuilder<MediaItem?>(
            stream: h.mediaItem,
            builder: (context, snapshot) {
              final mediaItem = snapshot.data;
              if (mediaItem == null) return const SizedBox.shrink();
              final track = h.currentTrack;
              return Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mediaItem.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: StudioText.title.copyWith(fontSize: 20),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          mediaItem.artist ?? 'Unknown Artist',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: StudioText.body.copyWith(
                            fontSize: 16,
                            color: StudioColors.secondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (track != null)
                    StudioCircleButton(
                      icon: Icons.more_horiz_rounded,
                      label: 'More options for ${track.title}',
                      onTap: () => showTrackOptions(context, track),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          _scrubber(context),
          const SizedBox(height: 4),
          const _MainControls(),
          const SizedBox(height: 14),
          const PlayerActionRow(),
          const SizedBox(height: 18),
          const StudioSeparator(),
          const SizedBox(height: 18),
          const Row(
            children: [
              Expanded(child: Text('Up next', style: StudioText.title)),
              AutoQueueGear(),
            ],
          ),
          const AutoQueueNotice(),
          const SizedBox(height: 4),
          const _UpNextList(),
          const SizedBox(height: 24),
          const StudioSeparator(),
          const SizedBox(height: 18),
          const LyricsSection(titleSize: 19),
        ],
      ),
    );
  }

  Widget _scrubber(BuildContext context) => _scrubberBar(context, _position);

  Widget _buildHeader(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    return StreamBuilder<MediaItem?>(
      stream: h.mediaItem,
      initialData: h.mediaItem.valueOrNull,
      builder: (context, itemSnap) {
        final mediaItem = itemSnap.data;
        if (mediaItem == null) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: AppSpacing.screen, vertical: 14),
            child: Text(
              'Nothing playing',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }

        return Semantics(
          button: true,
          hint: 'Opens the player',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _expand,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 4, AppSpacing.screen, 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      ArtImage(
                        url: mediaItem.artUri?.toString() ?? '',
                        size: 44,
                        radius: 10,
                      ),
                      const SizedBox(width: AppSpacing.gap),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              mediaItem.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              mediaItem.artist ?? 'Unknown Artist',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12.5,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      StreamBuilder<PlaybackState>(
                        stream: h.playbackState,
                        initialData: h.playbackState.valueOrNull,
                        builder: (context, stateSnap) => _PlayPauseButton(
                          playing: stateSnap.data?.playing ?? false,
                          size: 40,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ExcludeSemantics(
                    child: _MiniProgress(duration: mediaItem.duration, position: _position),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildExpandedContent(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 12, AppSpacing.screen, 24 + _bottomFade),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (context.rack) ...[
            const _RackStatus(),
            const SizedBox(height: 16),
          ],
          StreamBuilder<MediaItem?>(
            stream: XtifyAudioHandler.instance.mediaItem,
            builder: (context, snapshot) {
              final mediaItem = snapshot.data;
              final url = mediaItem?.artUri?.toString() ?? '';
              final side = math.max(
                  0.0,
                  math.min(MediaQuery.sizeOf(context).width - 2 * AppSpacing.screen,
                      300.0));
              return AnimatedSwitcher(
                duration: AppMotion.medium,
                switchInCurve: AppMotion.curve,
                child: Container(
                  key: ValueKey(url),
                  width: side,
                  height: side,
                  decoration: BoxDecoration(
                    borderRadius:
                        BorderRadius.circular(context.rounded(AppRadius.card + 4)),
                    boxShadow: context.rack
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.7),
                              blurRadius: 30,
                              offset: const Offset(0, 14),
                            ),
                          ],
                  ),
                  child: ArtImage(
                    url: url,
                    size: side,
                    radius: AppRadius.card + 4,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          StreamBuilder<MediaItem?>(
            stream: XtifyAudioHandler.instance.mediaItem,
            builder: (context, snapshot) {
              final mediaItem = snapshot.data;
              if (mediaItem == null) {
                return const SizedBox.shrink();
              }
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
          _scrubber(context),
          const SizedBox(height: 8),
          const _MainControls(),
          const SizedBox(height: 16),
          const PlayerActionRow(),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: context.rack
                    ? Semantics(
                        header: true,
                        label: 'Up next',
                        excludeSemantics: true,
                        child: Text(
                          'UP NEXT',
                          style: rackLabel(color: RackColors.ink, size: 13),
                        ),
                      )
                    : const Text(
                        'Up next',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
              ),
              const AutoQueueGear(),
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

Widget _scrubberBar(BuildContext context, Stream<Duration> ticks) {
  return StreamBuilder<Duration>(
    stream: ticks,
    builder: (context, positionSnapshot) {
      final position = positionSnapshot.data ?? Duration.zero;
      return StreamBuilder<MediaItem?>(
        stream: XtifyAudioHandler.instance.mediaItem,
        builder: (context, mediaItemSnapshot) {
          final mediaItem = mediaItemSnapshot.data;
          final duration = mediaItem?.duration ?? Duration.zero;
          final PlaybackState playbackState =
              XtifyAudioHandler.instance.playbackState.value;
          return _SeekSemantics(
            position: position,
            total: duration,
            child: ProgressBar(
              progress: position,
              buffered: playbackState.bufferedPosition,
              total: duration,
              onSeek: (position) async {
                await XtifyAudioHandler.instance.seek(position);
              },
              barHeight: 4.0,
              baseBarColor: Colors.white.withValues(alpha: 0.16),
              bufferedBarColor: Colors.white.withValues(alpha: 0.12),
              progressBarColor: Colors.white,
              thumbColor: Colors.white,
              thumbGlowColor: Colors.transparent,
              thumbRadius: context.studio ? 5.0 : 6.0,
              barCapShape: context.rack ? BarCapShape.square : BarCapShape.round,
              timeLabelLocation: TimeLabelLocation.below,
              timeLabelTextStyle: context.rack
                  ? rackTime
                  : (context.studio
                      ? StudioText.caption.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        )
                      : const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        )),
            ),
          );
        },
      );
    },
  );
}

class _UpNextList extends StatelessWidget {
  const _UpNextList();

  @override
  Widget build(BuildContext context) {
    final studio = context.studio;
    return StreamBuilder<List<MediaItem>>(
      stream: XtifyAudioHandler.instance.queue,
      builder: (context, snapshot) {
        final queue = snapshot.data ?? [];
        final upcoming = queue.length > 1 ? queue.sublist(1) : <MediaItem>[];
        return ValueListenableBuilder<bool>(
          valueListenable: XtifyAudioHandler.instance.findingNext,
          builder: (context, finding, _) {
            if (upcoming.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    if (finding) ...[
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white54,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Text(
                        finding
                            ? 'Finding the next song…'
                            : 'The next song is picked automatically',
                        style: const TextStyle(
                            color: AppColors.textSecondary, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              );
            }
            return Column(
              children: [
                for (var i = 0; i < upcoming.length; i++) ...[
                  InkWell(
                    onTap: () =>
                        XtifyAudioHandler.instance.skipToQueueItem(i + 1),
                    borderRadius: BorderRadius.circular(context.rounded(12)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          ArtImage(
                            url: upcoming[i].artUri?.toString() ?? '',
                            size: studio ? 46 : 48,
                            radius: 8,
                          ),
                          SizedBox(width: studio ? 12 : AppSpacing.gap),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  upcoming[i].title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: studio
                                      ? StudioText.row
                                      : const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  upcoming[i].artist ?? 'Unknown Artist',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: studio
                                      ? StudioText.sub
                                      : const TextStyle(
                                          color: AppColors.textSecondary,
                                          fontSize: 12.5,
                                        ),
                                ),
                              ],
                            ),
                          ),
                          ValueListenableBuilder<String?>(
                            valueListenable: XtifyAudioHandler.instance.autoNextId,
                            builder: (_, autoId, _) => autoId == upcoming[i].id
                                ? const AutoQueueRefresh()
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (studio && i < upcoming.length - 1)
                    const StudioSeparator(indent: 58),
                ],
              ],
            );
          },
        );
      },
    );
  }
}

class _PlayPauseButton extends StatelessWidget {
  final bool playing;
  final double size;
  const _PlayPauseButton({required this.playing, required this.size});

  @override
  Widget build(BuildContext context) {
    final accent = context.accent;
    final rack = context.rack;
    final studio = context.studio;
    final glyph = AnimatedSwitcher(
      duration: AppMotion.scaled(context, AppMotion.fast),
      transitionBuilder: (child, anim) => ScaleTransition(
        scale: anim,
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: Icon(
        playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
        key: ValueKey(playing),
        color: studio ? Colors.white : accent.onFill,
        size: studio ? size * 0.85 : size * 0.62,
      ),
    );
    return Pressable(
      label: playing ? 'Pause' : 'Play',
      haptic: true,
      scale: 0.9,
      debounce: const Duration(milliseconds: 120),
      onTap: () {
        if (playing) {
          XtifyAudioHandler.instance.pause();
        } else {
          XtifyAudioHandler.instance.play();
        }
      },
      child: SizedBox(
        width: math.max(48.0, size),
        height: math.max(44.0, size),
        child: Center(
          child: studio
              ? glyph
              : Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    color: accent.fill,
                    shape: rack ? BoxShape.rectangle : BoxShape.circle,
                    borderRadius:
                        rack ? BorderRadius.circular(RackColors.radius) : null,
                    boxShadow: context.glass && size >= 60
                        ? [
                            BoxShadow(
                              color: accent.fill.withValues(alpha: 0.28),
                              blurRadius: 30,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                  child: glyph,
                ),
        ),
      ),
    );
  }
}

class _MiniProgress extends StatelessWidget {
  final Duration? duration;
  final Stream<Duration> position;
  const _MiniProgress({required this.duration, required this.position});

  @override
  Widget build(BuildContext context) {
    final total = duration?.inMilliseconds ?? 0;
    return StreamBuilder<Duration>(
      stream: position,
      builder: (context, snap) {
        final pos = snap.data?.inMilliseconds ?? 0;
        final v = total <= 0 ? 0.0 : (pos / total).clamp(0.0, 1.0);
        if (context.rack) return SegmentMeter(value: v, height: 5);
        return ClipRRect(
          borderRadius: BorderRadius.circular(1.5),
          child: LinearProgressIndicator(
            value: v,
            minHeight: context.studio ? 2 : 3,
            backgroundColor: Colors.white.withValues(alpha: 0.12),
            valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
          ),
        );
      },
    );
  }
}

class _RackStatus extends StatelessWidget {
  const _RackStatus();

  @override
  Widget build(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    return ExcludeSemantics(
      child: StreamBuilder<PlaybackState>(
        stream: h.playbackState,
        initialData: h.playbackState.valueOrNull,
        builder: (context, snapshot) {
          final state = snapshot.data;
          final playing = state?.playing ?? false;
          final waiting =
              state?.processingState == AudioProcessingState.buffering ||
                  state?.processingState == AudioProcessingState.loading;
          return Row(
            children: [
              Led(lit: playing || waiting),
              const SizedBox(width: 10),
              Text(
                'NOW PLAYING',
                style: rackLabel(color: RackColors.ink, size: 11),
              ),
              const Spacer(),
              Text(
                waiting ? 'BUFFERING' : (playing ? 'PLAYING' : 'PAUSED'),
                style: rackLabel(size: 11),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SeekSemantics extends StatelessWidget {
  final Duration position;
  final Duration total;
  final Widget child;

  const _SeekSemantics({
    required this.position,
    required this.total,
    required this.child,
  });

  static String _say(Duration d) {
    final seconds = d.inSeconds < 0 ? 0 : d.inSeconds;
    final minutes = seconds ~/ 60;
    final rest = seconds % 60;
    final secondsText = rest == 1 ? '1 second' : '$rest seconds';
    if (minutes == 0) return secondsText;
    final minutesText = minutes == 1 ? '1 minute' : '$minutes minutes';
    return rest == 0 ? minutesText : '$minutesText $secondsText';
  }

  static Duration _step(Duration d) =>
      Duration(seconds: (d.inSeconds < 0 ? 0 : d.inSeconds) ~/ 5 * 5);

  Duration _moved(int seconds) {
    final target = position + Duration(seconds: seconds);
    if (target < Duration.zero) return Duration.zero;
    if (target > total) return total;
    return target;
  }

  @override
  Widget build(BuildContext context) {
    final known = total > Duration.zero;
    final here = _step(position);
    return Semantics(
      slider: true,
      label: 'Song position',
      value: known ? '${_say(here)} of ${_say(total)}' : _say(here),
      increasedValue: known ? _say(_step(_moved(10))) : null,
      decreasedValue: known ? _say(_step(_moved(-10))) : null,
      onIncrease: known ? () => XtifyAudioHandler.instance.seek(_moved(10)) : null,
      onDecrease: known ? () => XtifyAudioHandler.instance.seek(_moved(-10)) : null,
      excludeSemantics: true,
      child: child,
    );
  }
}

class _MainControls extends StatelessWidget {
  const _MainControls();

  @override
  Widget build(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    const off = AppColors.textTertiary;
    final studio = context.studio;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: h.shuffleOn,
          builder: (_, shuffle, _) => _ModeButton(
            icon: Icons.shuffle_rounded,
            active: shuffle,
            tooltip: shuffle ? 'Shuffle on' : 'Shuffle off',
            onTap: () => h.setShuffle(!shuffle),
          ),
        ),
        IconButton(
          tooltip: 'Previous song',
          iconSize: studio ? 38 : 34,
          icon: const Icon(Icons.skip_previous_rounded),
          color: Colors.white,
          onPressed: () {
            HapticFeedback.selectionClick();
            h.skipToPrevious();
          },
        ),
        StreamBuilder<PlaybackState>(
          stream: h.playbackState,
          builder: (context, snapshot) =>
              _PlayPauseButton(
                  playing: snapshot.data?.playing ?? false,
                  size: studio ? 64 : 68),
        ),
        IconButton(
          tooltip: 'Next song',
          iconSize: studio ? 38 : 34,
          icon: const Icon(Icons.skip_next_rounded),
          color: Colors.white,
          onPressed: () {
            HapticFeedback.selectionClick();
            h.skipToNext();
          },
        ),
        ValueListenableBuilder<XtifyRepeat>(
          valueListenable: h.repeat,
          builder: (_, mode, _) => _ModeButton(
            icon: mode == XtifyRepeat.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
            active: mode != XtifyRepeat.off,
            tooltip: switch (mode) {
              XtifyRepeat.off => 'Repeat off',
              XtifyRepeat.all => 'Repeat all',
              XtifyRepeat.one => 'Repeat this song',
            },
            onTap: h.cycleRepeat,
          ),
        ),
      ],
    );
  }
}

class _ModeButton extends StatelessWidget {
  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;
  const _ModeButton({
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final on = context.accent.text;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Pressable(
        label: tooltip,
        haptic: true,
        debounce: const Duration(milliseconds: 150),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedSwitcher(
                duration: AppMotion.scaled(context, AppMotion.fast),
                child: Icon(
                  icon,
                  key: ValueKey(icon),
                  size: 24,
                  color: active ? on : AppColors.textTertiary,
                ),
              ),
              const SizedBox(height: 4),
              if (context.rack)
                Led(lit: active, size: 6)
              else
                AnimatedContainer(
                  duration: AppMotion.scaled(context, AppMotion.fast),
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? on : Colors.transparent,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class PlayerActionRow extends StatelessWidget {
  final VoidCallback? onOpenQueue;

  const PlayerActionRow({super.key, this.onOpenQueue});

  @override
  Widget build(BuildContext context) {
    final h = XtifyAudioHandler.instance;
    return StreamBuilder<MediaItem?>(
      stream: h.mediaItem,
      builder: (context, _) {
        final t = h.currentTrack;
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: context.studio
              ? null
              : BoxDecoration(
                  color: context.rack
                      ? RackColors.panel
                      : (context.glass
                          ? Colors.white.withValues(alpha: 0.07)
                          : AppColors.card.withValues(alpha: 0.6)),
                  borderRadius: BorderRadius.circular(
                      context.glass ? 22 : context.rounded(AppRadius.card)),
                  border: Border.all(
                    color: context.rack ? RackColors.line : AppColors.hairline,
                  ),
                ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              t == null
                  ? const SizedBox(width: 48, height: 48)
                  : FavouriteButton(track: t, size: 24),
              t == null
                  ? const SizedBox(width: 48, height: 48)
                  : DownloadButton(track: t, size: 24),
              IconButton(
                icon: const Icon(Icons.playlist_add_rounded, size: 26),
                tooltip: 'Add to playlist',
                onPressed: () {
                  if (t != null) showAddToPlaylistSheet(context, t);
                },
              ),
              ValueListenableBuilder<List<Track>>(
                valueListenable: h.upNextQueue,
                builder: (_, queue, _) => IconButton(
                  tooltip: 'Queue',
                  icon: Badge(
                    isLabelVisible: queue.isNotEmpty,
                    backgroundColor: context.accent.fill,
                    textColor: context.accent.onFill,
                    label: Text('${queue.length}'),
                    child: const Icon(Icons.queue_music_rounded, size: 26),
                  ),
                  onPressed: onOpenQueue ??
                      () => Navigator.of(context).push(
                          MaterialPageRoute<void>(builder: (_) => const QueueScreen())),
                ),
              ),
              IconButton(
                tooltip: 'Open original on YouTube',
                icon: const Icon(Icons.open_in_new_rounded, size: 24),
                onPressed: () {
                  if (t != null && t.isPlayable) showYoutubeLink(context, t);
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class AutoQueueGear extends StatelessWidget {
  const AutoQueueGear({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AutoQueueMode>(
      valueListenable: AutoQueueSettings.instance.mode,
      builder: (context, mode, _) {
        final on = mode == AutoQueueMode.sameArtist;
        return IconButton(
          tooltip: 'Auto queue settings',
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
          icon: Icon(
            Icons.settings_rounded,
            size: 22,
            color: on ? context.accent.text : AppColors.textSecondary,
          ),
          onPressed: () {
            HapticFeedback.selectionClick();
            showAutoQueueSheet(context);
          },
        );
      },
    );
  }
}

class AutoQueueRefresh extends StatelessWidget {
  const AutoQueueRefresh({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Pick another song',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      icon: const Icon(Icons.refresh_rounded, size: 22, color: AppColors.textSecondary),
      onPressed: () async {
        HapticFeedback.selectionClick();
        final messenger = ScaffoldMessenger.of(context);
        final found = await XtifyAudioHandler.instance.refreshAutoNext();
        if (found) return;
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          const SnackBar(content: Text('No other song found right now')),
        );
      },
    );
  }
}

class AutoQueueNotice extends StatelessWidget {
  const AutoQueueNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AutoQueueSettings.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([s.mode, s.focus, s.note]),
      builder: (context, _) {
        final focus = s.focus.value;
        final note = s.note.value;
        final text = note ??
            (focus == null || focus.needsCheck
                ? 'Auto queue: same artist only'
                : 'Auto queue: only songs by ${focus.name}');
        return AnimatedSize(
          duration: AppMotion.fast,
          curve: AppMotion.curve,
          alignment: Alignment.topLeft,
          child: s.mode.value != AutoQueueMode.sameArtist
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 4),
                  child: Row(
                    children: [
                      Icon(
                        note == null ? Icons.person_rounded : Icons.info_outline_rounded,
                        size: 14,
                        color: AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

Future<void> showAutoQueueSheet(BuildContext context) {
  return showGlassSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const SafeArea(child: _AutoQueueSheet()),
  );
}

class _AutoQueueSheet extends StatelessWidget {
  const _AutoQueueSheet();

  @override
  Widget build(BuildContext context) {
    final s = AutoQueueSettings.instance;
    final h = XtifyAudioHandler.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([s.mode, s.focus]),
      builder: (context, _) {
        final mode = s.mode.value;
        final focus = s.focus.value;
        final artist = mode == AutoQueueMode.sameArtist && focus != null && !focus.needsCheck
            ? focus.name
            : null;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 4, AppSpacing.screen, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Auto queue',
                style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              const Text(
                'What plays when your queue and playlist run out.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5),
              ),
              const SizedBox(height: 16),
              _ModeTile(
                title: 'Similar songs',
                subtitle: 'What YouTube Music suggests after this song',
                selected: mode == AutoQueueMode.similar,
                onTap: () => h.setAutoQueueMode(AutoQueueMode.similar),
              ),
              const SizedBox(height: 10),
              _ModeTile(
                title: 'Same artist',
                subtitle: artist == null ? 'Only songs by one artist' : 'Only songs by $artist',
                selected: mode == AutoQueueMode.sameArtist,
                onTap: () => h.setAutoQueueMode(AutoQueueMode.sameArtist),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ModeTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  const _ModeTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final mark = context.accent.text;
    return Semantics(
      selected: selected ? true : null,
      child: Pressable(
        haptic: true,
        scale: 0.98,
        debounce: const Duration(milliseconds: 250),
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.scaled(context, AppMotion.fast),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.card.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(context.rounded(AppRadius.card)),
            border: Border.all(
              color: selected ? mark : AppColors.hairline,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AnimatedSwitcher(
                duration: AppMotion.scaled(context, AppMotion.fast),
                child: Icon(
                  selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                  key: ValueKey(selected),
                  size: 22,
                  color: selected ? mark : AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
