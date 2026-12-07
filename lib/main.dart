import 'dart:async';

import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:audio_service/audio_service.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:xtify_app/bloc/search_bloc.dart';
import 'package:xtify_app/desktop/app_nav.dart';
import 'package:xtify_app/desktop/desktop_keys.dart';
import 'package:xtify_app/desktop/desktop_scope.dart';
import 'package:xtify_app/desktop/desktop_shell.dart';
import 'package:xtify_app/desktop/window_chrome.dart';
import 'package:xtify_app/screens/home_screen.dart';
import 'package:xtify_app/screens/search_screen.dart';
import 'package:xtify_app/screens/library_screen.dart';
import 'package:xtify_app/services/app_settings.dart';
import 'package:xtify_app/services/audio_service.dart';
import 'package:xtify_app/services/yt_dlp_update_service.dart';
import 'package:xtify_app/services/audio_url_resolver.dart';
import 'package:xtify_app/services/auto_queue_settings.dart';
import 'package:xtify_app/services/connectivity_service.dart';
import 'package:xtify_app/services/cookie_service.dart';
import 'package:xtify_app/services/cookie_refresh_service.dart';
import 'package:xtify_app/services/history_service.dart';
import 'package:xtify_app/services/now_playing.dart';
import 'package:xtify_app/services/artist_mix_service.dart';
import 'package:xtify_app/services/playlist_import_service.dart';
import 'package:xtify_app/services/playlist_service.dart';
import 'package:xtify_app/services/recommendation_service.dart';
import 'package:xtify_app/services/debug_log.dart';
import 'package:xtify_app/services/discord_presence_service.dart';
import 'package:xtify_app/services/download_service.dart';
import 'package:xtify_app/services/feed_service.dart';
import 'package:xtify_app/services/search_history_service.dart';
import 'package:xtify_app/services/taste_service.dart';
import 'package:xtify_app/services/update_service.dart' show UpdateService;
import 'package:xtify_app/services/vault.dart';
import 'package:xtify_app/theme/app_theme.dart';
import 'package:xtify_app/widgets/glass.dart';
import 'package:xtify_app/widgets/player_sheet.dart';
import 'package:xtify_app/widgets/signin_banner.dart';
import 'package:xtify_app/widgets/storage_banner.dart';
import 'package:xtify_app/widgets/update_banner.dart';

Future<void> main() async {
  if (!isDesktopPlatform) return _start();
  return runZoned(
    _start,
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) {
        parent.print(zone, line);
        XtifyAudioHandler.noteEngineLog(line);
      },
    ),
  );
}

Future<void> _step(String what, FutureOr<void> Function() run) async {
  debugPrint('startup: $what');
  try {
    await run();
  } catch (e, stack) {
    debugPrint('startup: $what failed, going on without it: $e\n$stack');
  }
}

bool _edgeToEdge = false;

void _syncSystemBars() {
  if (isDesktopPlatform) return;
  if (AppSettings.instance.look.value == AppLook.glass) {
    _edgeToEdge = true;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ));
  } else if (_edgeToEdge) {
    _edgeToEdge = false;
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
  }
}

void _redrawAfterFirstFrame() {
  final binding = WidgetsBinding.instance;
  binding.waitUntilFirstFrameRasterized.then((_) {
    for (final delay in const [40, 250, 900]) {
      Future<void>.delayed(
        Duration(milliseconds: delay),
        binding.scheduleForcedFrame,
      );
    }
  });
}

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();
  DebugLog.install();
  await _step('secure storage', Vault.instance.init);
  await DebugLog.startSaving();
  PaintingBinding.instance.imageCache.maximumSize = 120;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 60 << 20;
  debugPrint('startup: audio engine');
  JustAudioMediaKit.title = 'Xtify';
  JustAudioMediaKit.ensureInitialized(linux: false);
  
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  
  debugPrint('startup: audio service');
  try {
    await _setupAudioService();
  } catch (e) {
    debugPrint('Setup error: $e');
    rethrow;
  }
  await _step('now playing marker', NowPlaying.instance.start);
  await _step('cookies', CookieService.instance.init);
  await _step('connectivity', ConnectivityService.instance.init);
  await _step('audio source settings', AudioUrlResolver.loadPreferred);
  await _step('queue settings', AutoQueueSettings.instance.init);
  await _step('settings', AppSettings.instance.init);
  await _step('history', HistoryService.instance.init);
  await _step('artist mixes', ArtistMixService.instance.init);
  await _step('playlists', PlaylistService.instance.init);
  await _step('playlist import', PlaylistImportService.instance.init);
  await _step('downloads', DownloadService.instance.init);
  await _step('taste profile', TasteService.instance.init);
  await _step('recommendations', RecommendationService.instance.init);
  await _step('search history', SearchHistoryService.instance.init);
  await _step('feed', FeedService.instance.init);
  await _step('restoring the last track', XtifyAudioHandler.instance.restoreLast);
  if (isDesktopPlatform) {
    await _step('restoring the volume', XtifyAudioHandler.instance.restoreVolume);
  }
  debugPrint('startup: interface');
  if (isDesktopPlatform) await WindowChrome.instance.init();
  if (kReleaseMode) ErrorWidget.builder = (details) => const _FailedPart();
  _syncSystemBars();
  AppSettings.instance.look.addListener(_syncSystemBars);
  runApp(const XtifyApp());
  if (isDesktopPlatform && AppSettings.instance.look.value == AppLook.glass) {
    _redrawAfterFirstFrame();
  }
  debugPrint('startup: ready');
  UpdateService.instance.start();
  if (isDesktopPlatform) DiscordPresenceService.instance.watch();
  if (!isDesktopPlatform) {
    AudioUrlResolver.ensureInitialized()
        .then((_) => AudioUrlResolver.ensureModern())
        .catchError((e) {
      debugPrint('Extractor init error (will retry on first use): $e');
    });
  }
  if (ConnectivityService.instance.online.value) {
    FeedService.instance.refreshAll();
  }
  var wasOnline = ConnectivityService.instance.online.value;
  ConnectivityService.instance.online.addListener(() {
    final now = ConnectivityService.instance.online.value;
    if (now && !wasOnline) FeedService.instance.refreshAll();
    wasOnline = now;
  });
  if (!isDesktopPlatform) {
    Future.delayed(const Duration(minutes: 3), YtDlpUpdateService.checkAndUpdate);
  }
  Future.delayed(const Duration(minutes: 1), () => CookieRefreshService.instance.refreshIfOlderThan(const Duration(hours: 12)));
}

class XtifyScrollBehavior extends MaterialScrollBehavior {
  const XtifyScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };
}

class XtifyApp extends StatelessWidget {
  const XtifyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => SearchBloc(),
      child: ListenableBuilder(
        listenable: Listenable.merge([
          AppSettings.instance.accent,
          AppSettings.instance.look,
        ]),
        builder: (context, _) => MaterialApp(
          navigatorKey: AppNav.instance.rootKey,
          title: 'Xtify',
          theme: buildAppTheme(
            accent: AppSettings.instance.accent.value,
            look: AppSettings.instance.look.value,
          ),
          themeMode: ThemeMode.dark,
          scrollBehavior: const XtifyScrollBehavior(),
          builder: (context, child) {
            final content = child ?? const SizedBox.shrink();
            if (!isDesktopPlatform) return content;
            final size = MediaQuery.sizeOf(context);
            final wide =
                size.width >= kWideMinWidth && size.height >= kWideMinHeight;
            final hidden = size.width < 200 || size.height < 200;
            return Offstage(
              offstage: hidden,
              child: WindowFrame(titleBar: !wide, child: content),
            );
          },
          home: const XtifyHome(),
          debugShowCheckedModeBanner: false,
        ),
      ),
    );
  }
}

class _FailedPart extends StatelessWidget {
  const _FailedPart();

  @override
  Widget build(BuildContext context) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: Color(0xFF1C1C1E),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'Something went wrong here.\nGo back, or open Xtify again.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFD0D0D6),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class XtifyHome extends StatefulWidget {
  const XtifyHome({super.key});

  @override
  State<XtifyHome> createState() => _XtifyHomeState();
}

class _XtifyHomeState extends State<XtifyHome> {
  bool? _wide;

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return const _MobileHome();
    return LayoutBuilder(
      builder: (context, constraints) {
        final visible =
            constraints.maxWidth >= 200 && constraints.maxHeight >= 200;
        if (visible || _wide == null) {
          _wide = constraints.maxWidth >= kWideMinWidth &&
              constraints.maxHeight >= kWideMinHeight;
        }
        final wide = _wide!;
        return DesktopScope(
          wide: wide,
          child: DesktopKeyboard(
            child: wide ? const DesktopShell() : const _MobileHome(),
          ),
        );
      },
    );
  }
}

class _MobileHome extends StatefulWidget {
  const _MobileHome();

  @override
  State<_MobileHome> createState() => _MobileHomeState();
}

class _MobileHomeState extends State<_MobileHome>
    with SingleTickerProviderStateMixin {
  int _selectedIndex = AppNav.instance.tab.value;
  final ValueNotifier<bool> _playerOpen = ValueNotifier<bool>(false);
  late final AnimationController _fadeCtl = AnimationController(
    vsync: this,
    duration: AppMotion.medium,
    value: 1,
  );
  late final Animation<double> _fade =
      CurvedAnimation(parent: _fadeCtl, curve: AppMotion.curve);
  late final Animation<double> _settle = Tween<double>(begin: 0.985, end: 1)
      .animate(CurvedAnimation(parent: _fadeCtl, curve: AppMotion.spring));

  @override
  void initState() {
    super.initState();
    AppNav.instance.tab.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    AppNav.instance.tab.removeListener(_onTabChanged);
    _playerOpen.dispose();
    _fadeCtl.dispose();
    super.dispose();
  }

  static const List<Widget> _widgetOptions = <Widget>[
    HomeScreen(),
    SearchScreen(),
    LibraryScreen(),
  ];

  static const List<DockDestination> _destinations = [
    DockDestination(
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: 'Home',
    ),
    DockDestination(
      icon: Icons.search_rounded,
      selectedIcon: Icons.search_rounded,
      label: 'Search',
    ),
    DockDestination(
      icon: Icons.library_music_outlined,
      selectedIcon: Icons.library_music_rounded,
      label: 'Library',
    ),
  ];

  void _onTabChanged() {
    final index = AppNav.instance.tab.value;
    if (!mounted || index == _selectedIndex) return;
    if (!MediaQuery.disableAnimationsOf(context)) _fadeCtl.forward(from: 0.35);
    setState(() {
      _selectedIndex = index;
    });
  }

  void _onItemTapped(int index) {
    AppNav.instance.tab.value = index;
  }

  bool _trackPlayer(DraggableScrollableNotification n) {
    _playerOpen.value = n.extent > n.minExtent + kPlayerSettle;
    return false;
  }

  void _onBack(bool didPop, Object? result) {
    if (didPop || _playerOpen.value) return;
    AppNav.instance.tab.value = AppNav.homeTab;
  }

  Widget _glassHome(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 80;
    return PopScope(
      canPop: _selectedIndex == AppNav.homeTab,
      onPopInvokedWithResult: _onBack,
      child: Scaffold(
        body: Stack(
          children: [
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    const SignInAgainBanner(),
                    const UpdateBanner(),
                    const StorageBanner(),
                    Expanded(
                      child: FadeTransition(
                        opacity: _fade,
                        child: ScaleTransition(
                          scale: _settle,
                          child: IndexedStack(
                            index: _selectedIndex,
                            children: _widgetOptions,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _FloatingBars(
                index: _selectedIndex,
                hidden: keyboardOpen,
                onSelected: _onItemTapped,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.glass) return _glassHome(context);
    return ValueListenableBuilder<bool>(
      valueListenable: _playerOpen,
      builder: (context, open, child) => PopScope(
        canPop: !open && _selectedIndex == AppNav.homeTab,
        onPopInvokedWithResult: _onBack,
        child: child!,
      ),
      child: Scaffold(
        body: Stack(
          children: [
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  const SignInAgainBanner(),
                  const UpdateBanner(),
                  const StorageBanner(),
                  Expanded(
                    child: FadeTransition(
                      opacity: _fade,
                      child: IndexedStack(
                        index: _selectedIndex,
                        children: _widgetOptions,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            NotificationListener<DraggableScrollableNotification>(
              onNotification: _trackPlayer,
              child: PlayerSheet(),
            ),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: context.rack
                    ? RackColors.line
                    : (context.studio
                        ? StudioColors.separator
                        : AppColors.hairline),
              ),
            ),
          ),
          child: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: _onItemTapped,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.search_rounded),
                selectedIcon: Icon(Icons.search_rounded, weight: 700),
                label: 'Search',
              ),
              NavigationDestination(
                icon: Icon(Icons.library_music_outlined),
                selectedIcon: Icon(Icons.library_music_rounded),
                label: 'Library',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingBars extends StatelessWidget {
  final int index;
  final bool hidden;
  final ValueChanged<int> onSelected;

  const _FloatingBars({
    required this.index,
    required this.hidden,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return AnimatedSlide(
      offset: hidden ? const Offset(0, 1.2) : Offset.zero,
      duration: AppMotion.scaled(context, AppMotion.medium),
      curve: AppMotion.curve,
      child: Stack(
        children: [
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xF2000000)],
                    stops: [0, 0.62],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 36, 16, (inset > 10 ? inset : 10) + 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const MiniPlayer(),
                GlassDock(
                  destinations: _MobileHomeState._destinations,
                  index: index,
                  onSelected: onSelected,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _setupAudioService() async {
  await AudioService.init(
    builder: () => XtifyAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.xmokecursed.xtify.app.channel',
      androidNotificationChannelName: 'Xtify Music',
      androidNotificationOngoing: true,
      androidNotificationIcon: 'mipmap/ic_launcher',
    ),
  );
}
