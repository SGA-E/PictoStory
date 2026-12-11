import 'package:material_ui/material_ui.dart';

import '../engine.dart';
import '../ocr.dart';
import '../picto_image.dart';
import '../settings.dart';
import '../story_repository.dart';
import '../theme.dart';
import 'import_screen.dart' show PhotoSource;
import 'settings_screen.dart';
import 'story_list_screen.dart';

/// Accueil : trois grandes tuiles vers les textes à vérifier, les textes
/// prêts pour la lecture et les réglages.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repository,
    required this.settings,
    this.reader,
    this.photos,
    this.engine,
  });
  final StoryRepository repository;
  final Settings settings;
  final StoryEngine? engine;
  final TextReader? reader;
  final PhotoSource? photos;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<Map<StoryList, int>> _counts = _count();

  Future<Map<StoryList, int>> _count() async {
    final counts = {for (final l in StoryList.values) l: 0};
    for (final e in await widget.repository.list()) {
      final story = e.pending ? null : await widget.repository.load(e);
      for (final l in StoryList.values) {
        if (l.contains(story)) counts[l] = counts[l]! + 1;
      }
    }
    return counts;
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() => _counts = _count());
  }

  void _openList(StoryList list) => _open(
    StoryListScreen(
      list: list,
      repository: widget.repository,
      settings: widget.settings,
      engine: widget.engine,
      reader: widget.reader,
      photos: widget.photos,
    ),
  );

  String _countLabel(int? n) => switch (n) {
    null => '',
    0 => 'Aucun texte',
    1 => '1 texte',
    _ => '$n textes',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('PictoStory'),
        actions: [
          IconButton(
            tooltip: 'Crédits',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'PictoStory',
              children: const [Text(arasaacCredit), SizedBox(height: 12), Text(otherBanksCredit)],
            ),
          ),
        ],
      ),
      body: FutureBuilder(
        future: _counts,
        builder: (context, snapshot) {
          final counts = snapshot.data;
          final tiles = [
            _MenuTile(
              icon: Icons.fact_check,
              color: checkColor,
              title: StoryList.toCheck.title,
              subtitle: _countLabel(counts?[StoryList.toCheck]),
              onTap: () => _openList(StoryList.toCheck),
            ),
            _MenuTile(
              icon: Icons.menu_book,
              color: const Color(0xFF43A047),
              title: StoryList.ready.title,
              subtitle: _countLabel(counts?[StoryList.ready]),
              onTap: () => _openList(StoryList.ready),
            ),
            _MenuTile(
              icon: Icons.settings,
              color: const Color(0xFF546E7A),
              title: 'Réglages',
              subtitle: 'Affichage et lecture',
              onTap: () => _open(SettingsScreen(settings: widget.settings)),
            ),
          ];
          return LayoutBuilder(
            builder: (context, box) => Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: box.maxWidth >= 720
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          for (final t in tiles)
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: SizedBox(width: 260, height: 260, child: t),
                            ),
                        ],
                      )
                    : Column(
                        children: [
                          for (final t in tiles)
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: SizedBox(height: 160, width: 420, child: t),
                            ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: color.withValues(alpha: 0.15),
              child: Icon(icon, size: 40, color: color),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    ),
  );
}
