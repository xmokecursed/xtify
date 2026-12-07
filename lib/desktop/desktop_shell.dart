import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../bloc/search_bloc.dart';
import '../screens/home_screen.dart';
import '../screens/library_screen.dart';
import '../screens/search_screen.dart';
import '../services/audio_service.dart';
import '../services/playlist_service.dart';
import '../services/search_history_service.dart';
import '../theme/app_theme.dart';
import '../widgets/download_widgets.dart';
import '../widgets/glass.dart';
import '../widgets/layout.dart';
import '../widgets/pressable.dart';
import '../widgets/signin_banner.dart';
import '../widgets/storage_banner.dart';
import '../widgets/update_banner.dart';
import 'app_nav.dart';
import 'audio_stalled_strip.dart';
import 'desktop_keys.dart';
import 'desktop_player_bar.dart';
import 'desktop_scope.dart';
import 'now_playing_panel.dart';
import 'window_chrome.dart';

class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key});

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  final ValueNotifier<int> _plays = XtifyAudioHandler.instance.userPlays;

  @override
  void initState() {
    super.initState();
    _plays.addListener(_openNowPlaying);
  }

  @override
  void dispose() {
    _plays.removeListener(_openNowPlaying);
    super.dispose();
  }

  void _openNowPlaying() {
    AppNav.instance.nowPlayingOpen.value = true;
  }

  @override
  Widget build(BuildContext context) {
    if (context.glass) {
      return FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: const _GlassScaffold(),
      );
    }
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: const Scaffold(
        backgroundColor: Colors.black,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Region(order: 1, child: DesktopSidebar()),
            Expanded(
              child: Column(
                children: [
                  _Region(order: 2, child: DesktopTopBar()),
                  SignInAgainBanner(),
                  UpdateBanner(),
                  StorageBanner(),
                  Expanded(child: _Content()),
                  _Banners(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _Region(order: 5, child: DesktopPlayerBar()),
      ),
    );
  }
}

class _GlassScaffold extends StatelessWidget {
  const _GlassScaffold();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.black,
      extendBody: true,
      bottomNavigationBar: SizedBox(height: 116),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Region(order: 1, child: DesktopSidebar()),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Column(
                  children: [
                    _Region(order: 2, child: DesktopTopBar()),
                    SignInAgainBanner(),
                    UpdateBanner(),
                    StorageBanner(),
                    Expanded(child: _Content()),
                  ],
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _Region(order: 5, child: _PlayerDock()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerDock extends StatelessWidget {
  const _PlayerDock();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: const Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            0,
            AppSpacing.screen,
            AppSpacing.gutter,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [_Banners(), DesktopPlayerBar()],
          ),
        ),
      ),
    );
  }
}

class _Region extends StatelessWidget {
  final double order;
  final Widget child;

  const _Region({required this.order, required this.child});

  @override
  Widget build(BuildContext context) {
    return FocusTraversalOrder(
      order: NumericFocusOrder(order),
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: child,
      ),
    );
  }
}

class _Banners extends StatelessWidget {
  const _Banners();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: context.glass
          ? const EdgeInsets.only(bottom: 8)
          : const EdgeInsets.fromLTRB(8, 0, 16, 8),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [DownloadBanner(), AudioStalledStrip(), SignInStrip()],
      ),
    );
  }
}

class _Content extends StatelessWidget {
  const _Content();

  @override
  Widget build(BuildContext context) {
    final nav = AppNav.instance;
    final base = Theme.of(context);
    final studio = context.studio || context.glass;
    final surface = studio ? Colors.black : AppColors.surface;
    return Padding(
      padding: EdgeInsets.only(right: studio ? 0 : 8),
      child: Theme(
        data: base.copyWith(
          scaffoldBackgroundColor: surface,
          appBarTheme: base.appBarTheme.copyWith(backgroundColor: surface),
        ),
        child: SpaceTogglesPlayback(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(studio ? 0 : context.rounded(14)),
            child: Material(
              color: surface,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Region(
                      order: 3,
                      child: HeroControllerScope.none(
                        child: Navigator(
                          key: nav.contentKey,
                          observers: [nav.observer],
                          onGenerateRoute: (settings) => MaterialPageRoute<void>(
                            settings: settings,
                            builder: (_) => const _TabsPage(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: nav.nowPlayingOpen,
                    builder: (_, open, _) => open
                        ? const _Region(order: 4, child: NowPlayingPanel())
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabsPage extends StatelessWidget {
  const _TabsPage();

  static const List<Widget> _pages = <Widget>[
    HomeScreen(),
    SearchScreen(),
    LibraryScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: AppNav.instance.tab,
      builder: (context, tab, _) => IndexedStack(
        index: tab,
        children: [
          for (var i = 0; i < _pages.length; i++)
            ExcludeFocus(excluding: i != tab, child: _pages[i]),
        ],
      ),
    );
  }
}

const double _railWidth = 68;
const double _railItem = 52;
const double _railPitch = 58;

class DesktopSidebar extends StatelessWidget {
  const DesktopSidebar({super.key});

  @override
  Widget build(BuildContext context) {
    if (context.glass) return const _GlassRail();
    final nav = AppNav.instance;
    final labelled = context.studio && MediaQuery.sizeOf(context).width >= 1180;
    return SizedBox(
      width: labelled ? 208 : 76,
      child: Column(
        children: [
          WindowDragArea(
            child: SizedBox(
              width: double.infinity,
              height: 74,
              child: labelled
                  ? const _SidebarBrand()
                  : const Center(child: XtifyLogo(size: 40)),
            ),
          ),
          ValueListenableBuilder<int>(
            valueListenable: nav.tab,
            builder: (context, tab, _) => Column(
              children: [
                _NavItem(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home_rounded,
                  label: 'Home (Ctrl+1)',
                  text: labelled ? 'Home' : null,
                  selected: tab == AppNav.homeTab,
                  onTap: () => nav.goTab(AppNav.homeTab),
                ),
                _NavItem(
                  icon: Icons.search_rounded,
                  label: 'Search (Ctrl+K)',
                  text: labelled ? 'Search' : null,
                  selected: tab == AppNav.searchTab,
                  onTap: nav.focusSearch,
                ),
                _NavItem(
                  icon: Icons.library_music_outlined,
                  selectedIcon: Icons.library_music_rounded,
                  label: 'Library (Ctrl+3)',
                  text: labelled ? 'Library' : null,
                  selected: tab == AppNav.libraryTab,
                  onTap: () => nav.goTab(AppNav.libraryTab),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10, horizontal: 20),
            child: Divider(height: 1),
          ),
          _NavItem(
            icon: Icons.favorite_border_rounded,
            label: 'Favourites',
            text: labelled ? 'Favourites' : null,
            selected: false,
            onTap: () => nav.openPlaylist(PlaylistService.favouritesId),
          ),
          _NavItem(
            icon: Icons.download_done_rounded,
            label: 'Downloads',
            text: labelled ? 'Downloads' : null,
            selected: false,
            onTap: () => nav.openPlaylist(PlaylistService.downloadsId),
          ),
          const Spacer(),
          _NavItem(
            icon: Icons.keyboard_alt_outlined,
            label: 'Keyboard shortcuts (?)',
            text: labelled ? 'Shortcuts' : null,
            selected: false,
            onTap: () => showShortcutsHelp(context),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _GlassRail extends StatelessWidget {
  const _GlassRail();

  @override
  Widget build(BuildContext context) {
    final nav = AppNav.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.gutter,
        AppSpacing.gutter,
        0,
        AppSpacing.gutter,
      ),
      child: GlassSurface(
        width: _railWidth,
        radius: 28,
        blur: Glass.blurThick,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    const WindowDragArea(
                      child: SizedBox(
                        width: double.infinity,
                        height: 68,
                        child: Center(child: XtifyLogo(size: 36)),
                      ),
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: nav.tab,
                      builder: (context, tab, _) => _RailTabs(tab: tab),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8, horizontal: 20),
                      child: Divider(height: 1),
                    ),
                    _NavItem(
                      icon: Icons.favorite_border_rounded,
                      label: 'Favourites',
                      selected: false,
                      onTap: () => nav.openPlaylist(PlaylistService.favouritesId),
                    ),
                    _NavItem(
                      icon: Icons.download_done_rounded,
                      label: 'Downloads',
                      selected: false,
                      onTap: () => nav.openPlaylist(PlaylistService.downloadsId),
                    ),
                  ],
                ),
              ),
            ),
            _NavItem(
              icon: Icons.keyboard_alt_outlined,
              label: 'Keyboard shortcuts (?)',
              selected: false,
              onTap: () => showShortcutsHelp(context),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _RailTabs extends StatelessWidget {
  final int tab;

  const _RailTabs({required this.tab});

  @override
  Widget build(BuildContext context) {
    final nav = AppNav.instance;
    return SizedBox(
      width: _railWidth,
      height: _railPitch * 3,
      child: Stack(
        children: [
          AnimatedPositioned(
            duration: AppMotion.scaled(context, AppMotion.slow),
            curve: AppMotion.spring,
            left: (_railWidth - _railItem) / 2,
            top: (_railPitch - _railItem) / 2 + tab * _railPitch,
            width: _railItem,
            height: _railItem,
            child: const GlassLens(radius: 22),
          ),
          Positioned.fill(
            child: Column(
              children: [
                _NavItem(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home_rounded,
                  label: 'Home (Ctrl+1)',
                  selected: tab == AppNav.homeTab,
                  lensed: true,
                  onTap: () => nav.goTab(AppNav.homeTab),
                ),
                _NavItem(
                  icon: Icons.search_rounded,
                  label: 'Search (Ctrl+K)',
                  selected: tab == AppNav.searchTab,
                  lensed: true,
                  onTap: nav.focusSearch,
                ),
                _NavItem(
                  icon: Icons.library_music_outlined,
                  selectedIcon: Icons.library_music_rounded,
                  label: 'Library (Ctrl+3)',
                  selected: tab == AppNav.libraryTab,
                  lensed: true,
                  onTap: () => nav.goTab(AppNav.libraryTab),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarBrand extends StatelessWidget {
  const _SidebarBrand();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(left: 20),
      child: Row(
        children: [
          XtifyLogo(size: 30),
          SizedBox(width: 10),
          Text('Xtify', style: StudioText.title),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  final String? text;
  final bool selected;
  final bool lensed;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedIcon,
    this.text,
    this.lensed = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = context.accent;
    final caption = text;
    final glass = context.glass;
    final radius = glass ? 22.0 : (caption == null ? 12.0 : 8.0);
    final tint = selected ? accent.text : AppColors.textSecondary;
    final glyph = Icon(
      selected ? (selectedIcon ?? icon) : icon,
      size: glass ? 25 : (caption == null ? 26 : 22),
      color: tint,
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: caption == null ? 3 : 1,
        horizontal: caption == null ? 0 : 12,
      ),
      child: Semantics(
        selected: selected ? true : null,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          waitDuration: const Duration(milliseconds: 400),
          child: Pressable(
            label: label,
            scale: glass ? 0.9 : 0.94,
            focusRadius: context.rounded(radius),
            hoverTint: !selected,
            debounce: const Duration(milliseconds: 150),
            onTap: onTap,
            child: Container(
              width: caption == null ? 52 : double.infinity,
              height: caption == null ? 52 : 40,
              padding: caption == null
                  ? null
                  : const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: selected && !lensed
                    ? (context.rack
                        ? RackColors.panel
                        : (context.studio ? StudioColors.raised : accent.soft))
                    : null,
                borderRadius: BorderRadius.circular(context.rounded(radius)),
                border: context.rack && selected
                    ? Border.all(color: RackColors.edge)
                    : null,
              ),
              child: caption == null
                  ? glyph
                  : Row(
                      children: [
                        glyph,
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            caption,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  selected ? FontWeight.w600 : FontWeight.w500,
                              color: tint,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class DesktopTopBar extends StatelessWidget {
  const DesktopTopBar({super.key});

  @override
  Widget build(BuildContext context) {
    if (context.glass) return const _GlassTopBar();
    final nav = AppNav.instance;
    final controlsWidth =
        WindowChrome.instance.active.value ? WindowControls.width : 0.0;
    return Stack(
      children: [
        const Positioned.fill(child: WindowDragArea()),
        Padding(
          padding: EdgeInsets.fromLTRB(
            8,
            10,
            controlsWidth > 0 ? controlsWidth + 16 : 16,
            10,
          ),
          child: Row(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: nav.canGoBackNotifier,
                builder: (context, can, _) => IconButton(
                  tooltip: 'Back (Esc)',
                  onPressed: can ? nav.back : null,
                  icon: const Icon(Icons.chevron_left_rounded, size: 26),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.card,
                    disabledBackgroundColor: AppColors.card,
                    foregroundColor: Colors.white,
                    disabledForegroundColor: AppColors.textTertiary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Refresh home (F5)',
                onPressed: nav.refreshFeed,
                icon: const Icon(Icons.refresh_rounded, size: 22),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.card,
                  foregroundColor: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 560),
                    child: DesktopSearchField(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GlassTopBar extends StatelessWidget {
  const _GlassTopBar();

  @override
  Widget build(BuildContext context) {
    final nav = AppNav.instance;
    final controlsWidth =
        WindowChrome.instance.active.value ? WindowControls.width : 0.0;
    return Stack(
      children: [
        const Positioned.fill(child: WindowDragArea()),
        Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.screen,
            AppSpacing.gutter,
            controlsWidth > 0 ? controlsWidth + 16 : AppSpacing.screen,
            8,
          ),
          child: Row(
            children: [
              GlassSurface(
                height: 44,
                radius: 22,
                blur: 24,
                shadow: false,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ValueListenableBuilder<bool>(
                      valueListenable: nav.canGoBackNotifier,
                      builder: (context, can, _) => _BarButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Back (Esc)',
                        onPressed: can ? nav.back : null,
                      ),
                    ),
                    Container(width: 1, height: 18, color: AppColors.hairline),
                    _BarButton(
                      icon: Icons.refresh_rounded,
                      tooltip: 'Refresh home (F5)',
                      onPressed: nav.refreshFeed,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 520),
                    child: DesktopSearchField(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  const _BarButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Pressable(
        label: tooltip,
        scale: 0.9,
        focusRadius: 22,
        hoverTint: enabled,
        debounce: const Duration(milliseconds: 150),
        onTap: onPressed,
        child: SizedBox(
          width: 46,
          height: 44,
          child: Icon(
            icon,
            size: 22,
            color: enabled ? Colors.white : Glass.white(0.32),
          ),
        ),
      ),
    );
  }
}

class DesktopSearchField extends StatefulWidget {
  const DesktopSearchField({super.key});

  @override
  State<DesktopSearchField> createState() => _DesktopSearchFieldState();
}

class _DesktopSearchFieldState extends State<DesktopSearchField> {
  final AppNav _nav = AppNav.instance;

  @override
  void initState() {
    super.initState();
    _nav.searchController.addListener(_rebuild);
    _nav.searchFocus.addListener(_rebuild);
  }

  @override
  void dispose() {
    _nav.searchController.removeListener(_rebuild);
    _nav.searchFocus.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _changed(String value) {
    if (value.trim().isEmpty) {
      context.read<SearchBloc>().add(const ClearSearch());
      return;
    }
    if (_nav.tab.value != AppNav.searchTab || _nav.canGoBack) {
      _nav.goTab(AppNav.searchTab);
    }
  }

  void _submit(String value) {
    final query = value.trim();
    if (query.isEmpty) return;
    SearchHistoryService.instance.add(query);
    context.read<SearchBloc>().add(SearchTracks(query));
    _nav.goTab(AppNav.searchTab);
  }

  void _clear() {
    _nav.searchController.clear();
    context.read<SearchBloc>().add(const ClearSearch());
    _nav.searchFocus.requestFocus();
  }

  Widget _glassField(bool focused) {
    return Container(
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        border: focused ? Border.all(color: Colors.white54, width: 1.5) : null,
      ),
      child: GlassSurface(
        height: 44,
        radius: 22,
        blur: 24,
        shadow: false,
        tint: focused ? 0.16 : 0.06,
        child: TextField(
          controller: _nav.searchController,
          focusNode: _nav.searchFocus,
          textInputAction: TextInputAction.search,
          onChanged: _changed,
          onSubmitted: _submit,
          style: const TextStyle(color: Colors.white, fontSize: 15),
          decoration: InputDecoration(
            isDense: true,
            filled: false,
            hintText: 'Search songs, albums or artists  (Ctrl+K)',
            hintStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 14.5),
            prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
            prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 40),
            suffixIcon: _nav.searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: AppColors.textSecondary),
                    onPressed: _clear,
                  ),
            suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final focused = _nav.searchFocus.hasFocus;
    if (context.glass) return _glassField(focused);
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(context.rounded(24)),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextField(
      controller: _nav.searchController,
      focusNode: _nav.searchFocus,
      textInputAction: TextInputAction.search,
      onChanged: _changed,
      onSubmitted: _submit,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: focused ? AppColors.border : AppColors.card,
        hintText: 'Search songs, albums or artists  (Ctrl+K)',
        hintStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 14.5),
        prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
        prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 40),
        suffixIcon: _nav.searchController.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.close_rounded,
                    size: 18, color: AppColors.textSecondary),
                onPressed: _clear,
              ),
        suffixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 40),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: border(Colors.transparent, 1),
        enabledBorder: border(Colors.transparent, 1),
        focusedBorder: border(Colors.white54, 1.5),
      ),
    );
  }
}
