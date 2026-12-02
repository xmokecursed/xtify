import 'package:flutter/material.dart';

import '../services/app_settings.dart';
import '../services/taste_service.dart';
import '../theme/app_theme.dart';
import '../widgets/layout.dart';
import '../widgets/player_sheet.dart';

// What Xtify has learned about the person's taste, as plain lists with the
// points behind them, and the songs and artists they said they are not
// interested in. Nothing here is hidden from the person who owns it.
class TasteScreen extends StatefulWidget {
  const TasteScreen({super.key});

  @override
  State<TasteScreen> createState() => _TasteScreenState();
}

class _TasteScreenState extends State<TasteScreen> {
  static const double _pageWidth = 760;
  static const int _shown = 15;

  final TasteService _taste = TasteService.instance;

  void _allow(HiddenLine line) {
    _taste.unhide(line.key);
    setState(() {});
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${line.label} can be suggested again.'),
        duration: const Duration(seconds: 4),
      ));
  }

  Widget _note(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.screen, 0, AppSpacing.screen, 14),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _lines(List<TasteLine> lines, String empty) {
    if (lines.isEmpty) return EmptyHint(text: empty);
    return Column(
      children: [
        for (final l in lines)
          _Row(
            key: ValueKey<String>(l.key),
            title: l.title,
            subtitle: l.subtitle,
            trailing: _Points(l.points),
          ),
      ],
    );
  }

  Widget _hidden(List<HiddenLine> items) {
    if (items.isEmpty) {
      return const EmptyHint(
        text: 'Nothing here. "Not interested" on a suggestion lands here.',
      );
    }
    return Column(
      children: [
        for (final h in items)
          _Row(
            key: ValueKey<String>('hidden-${h.key}'),
            title: h.label,
            subtitle: h.artist ? 'Artist' : 'Song',
            trailing: TextButton(
              onPressed: () => _allow(h),
              child: const Text('Allow again'),
            ),
          ),
      ],
    );
  }

  Widget _page() {
    final learning = AppSettings.instance.learnTaste.value;
    final artists = _taste.topArtists(_shown);
    final songs = _taste.topSongs(_shown);
    final less = _taste.lessOften(10);
    final hidden = _taste.hiddenItems();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _pageWidth),
        child: ListView(
          padding: const EdgeInsets.only(top: 4, bottom: 140),
          children: [
            _note(
              'Xtify learns from what you play, skip, like, download and add to '
              'playlists. More points means it comes up more often, fewer points '
              'means less often. Old plays count less and less as time passes.\n\n'
              'This stays on this device, saved encrypted. To find similar songs, '
              'Xtify only asks YouTube Music about a few songs you like, the same '
              'way it does when you play a song.',
            ),
            if (_taste.locked)
              _note(
                'A newer version of Xtify saved the taste data on this device. '
                'This version leaves it exactly as it is, shows nothing from it '
                'and learns nothing until you update.',
              )
            else if (!learning)
              _note(
                'Learning is off, so plays and skips are not counted right now. '
                'Turn it on in Settings under Taste and recommendations.',
              ),
            const SectionHeader(
              title: 'Artists you like most',
              subtitle: 'From the music you play and keep',
            ),
            _lines(artists, 'Nothing yet. Play some music and it shows up here.'),
            const SizedBox(height: AppSpacing.section),
            const SectionHeader(
              title: 'Songs you like most',
              subtitle: 'Liked, downloaded or played often',
            ),
            _lines(songs, 'Nothing yet. Play some music and it shows up here.'),
            const SizedBox(height: AppSpacing.section),
            const SectionHeader(
              title: 'Played less often',
              subtitle: 'Skipped more than listened to. This fades on its own.',
            ),
            _lines(less, 'Nothing here. Xtify has not seen much that you skip.'),
            const SizedBox(height: AppSpacing.section),
            const SectionHeader(
              title: 'Not interested',
              subtitle: 'Never suggested and never added to the auto queue',
            ),
            _hidden(hidden),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your taste')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          ListenableBuilder(
            listenable: Listenable.merge([_taste.revision, AppSettings.instance.learnTaste]),
            builder: (context, _) => _page(),
          ),
          const PlayerSheet(),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget trailing;

  const _Row({
    super.key,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screen, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
  }
}

class _Points extends StatelessWidget {
  final int points;

  const _Points(this.points);

  @override
  Widget build(BuildContext context) {
    final up = points >= 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.border,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          up ? '+$points' : '$points',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: up ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
