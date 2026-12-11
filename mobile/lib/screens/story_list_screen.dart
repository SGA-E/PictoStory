import 'package:material_ui/material_ui.dart';

import '../engine.dart';
import '../models.dart';
import '../ocr.dart';
import '../picto_image.dart';
import '../settings.dart';
import '../story_repository.dart';
import '../theme.dart';
import 'characters_screen.dart';
import 'import_screen.dart';
import 'read_screen.dart';
import 'verify_screen.dart' show VerifyScreen, remainingLabel;

/// Les deux listes de l'accueil.
enum StoryList {
  /// Textes à analyser ou dont il reste des pronoms ou pictogrammes à vérifier.
  toCheck('Textes à vérifier'),

  /// Textes entièrement vérifiés, prêts pour l'enfant.
  ready('Textes prêts pour la lecture');

  const StoryList(this.title);
  final String title;

  bool contains(Story? story) => switch (this) {
    StoryList.toCheck => story == null || story.toCheck.isNotEmpty,
    StoryList.ready => story != null && story.toCheck.isEmpty,
  };
}

class StoryListScreen extends StatefulWidget {
  const StoryListScreen({
    super.key,
    required this.list,
    required this.repository,
    required this.settings,
    this.reader,
    this.photos,
    this.engine,
  });
  final StoryList list;
  final StoryRepository repository;
  final Settings settings;

  /// Moteur d'analyse ; par défaut celui de l'appli Android, absent ailleurs.
  final StoryEngine? engine;

  /// Lecture des photos et appareil photo, remplaçables dans les tests.
  final TextReader? reader;
  final PhotoSource? photos;

  @override
  State<StoryListScreen> createState() => _StoryListScreenState();
}

class _StoryListScreenState extends State<StoryListScreen> {
  late Future<List<(StoryEntry, Story?)>> _stories = _load();

  Future<List<(StoryEntry, Story?)>> _load() async {
    final entries = await widget.repository.list();
    return [
      for (final e in entries)
        if (e.pending) (e, null) else (e, await widget.repository.load(e)),
    ].where((s) => widget.list.contains(s.$2)).toList();
  }

  Future<void> _openImport() async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ImportScreen(
          reader: widget.reader ?? MlKitTextReader(),
          photos: widget.photos ?? ImagePickerSource(),
          onSave: widget.repository.addText,
        ),
      ),
    );
    if (added == true) _refresh();
  }

  void _showText(StoryEntry entry) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(entry.title),
      content: SingleChildScrollView(child: Text(entry.text ?? '', style: const TextStyle(fontSize: 18))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer'))],
    ),
  );

  StoryEngine? get _engine => widget.engine ?? (TabletEngine.isSupported ? TabletEngine() : null);

  /// Analyse un texte en montrant une attente ; null si l'analyse a échoué.
  Future<Story?> _analyse(String text, List<String> characters, String title) async {
    final engine = _engine;
    if (engine == null) return null;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Expanded(
              child: Text(
                'Analyse du texte… La première fois, cela peut prendre une minute.',
                style: TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
      ),
    );
    try {
      final story = await engine.analyse(text, characters, title: title);
      // Les images se téléchargent pendant que l'enseignant vérifie.
      PictoCache.instance.prefetch(story).ignore();
      return story;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('L’analyse a échoué : $e')));
      }
      return null;
    } finally {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
    }
  }

  /// Première analyse d'une histoire ajoutée par photo, puis la vérification
  /// (qui commence par la liste des personnages).
  Future<void> _analyseNew(StoryEntry entry) async {
    final story = await _analyse(entry.text!, const [], entry.title);
    if (story == null || !mounted) return;
    await widget.repository.save(entry, story);
    await _openVerify(entry, story);
  }

  Widget _pendingCard(StoryEntry entry) {
    final canAnalyse = _engine != null;
    return _StoryCard(
      title: entry.title,
      subtitle: Text(
        canAnalyse
            ? 'Texte relu, à analyser (pronoms, pictogrammes).'
            : 'Texte relu. L’analyse se fait dans l’appli Android.',
        style: const TextStyle(fontSize: 16),
      ),
      buttons: [
        OutlinedButton.icon(
          onPressed: () => _showText(entry),
          icon: const Icon(Icons.article),
          label: const Text('Texte'),
        ),
        if (canAnalyse)
          FilledButton.icon(
            onPressed: () => _analyseNew(entry),
            icon: const Icon(Icons.auto_fix_high),
            label: const Text('Analyser'),
          ),
      ],
    );
  }

  void _refresh() => setState(() => _stories = _load());

  Future<void> _openRead(Story story) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReadScreen(story: story, allWordsInCards: widget.settings.allWordsInCards),
      ),
    );
  }

  Future<void> _openVerify(StoryEntry entry, Story story) async {
    // D'abord la liste des personnages, une fois par histoire.
    if (!story.charactersConfirmed) {
      final done = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => CharactersScreen(story: story, onSaved: () => widget.repository.save(entry, story)),
        ),
      );
      if (done != true || !mounted) return _refresh();
      // Avec la liste de l'enseignant (« Flamme (il): dragon »), le moteur
      // relie mieux les pronoms : on refait l'analyse.
      final again = await _analyse(story.sourceText, [for (final c in story.characters) c.spec], story.title);
      if (!mounted) return;
      if (again != null) {
        again.charactersConfirmed = true;
        await widget.repository.save(entry, again);
        story = again;
      }
      if (!mounted) return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => VerifyScreen(
          story: story,
          onChanged: () => widget.repository.save(entry, story),
          onRead: () => Navigator.pushReplacement(
            ctx,
            MaterialPageRoute(
              builder: (_) => ReadScreen(story: story, allWordsInCards: widget.settings.allWordsInCards),
            ),
          ),
        ),
      ),
    );
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.list.title)),
      body: FutureBuilder(
        future: _stories,
        builder: (context, snapshot) {
          if (snapshot.hasError) return Center(child: Text('Erreur : ${snapshot.error}'));
          final stories = snapshot.data;
          if (stories == null) return const Center(child: CircularProgressIndicator());
          if (stories.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  widget.list == StoryList.toCheck
                      ? 'Aucun texte à vérifier. Ajoute une histoire avec « Nouvelle histoire ».'
                      : 'Aucun texte prêt. Les textes arrivent ici une fois entièrement vérifiés.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: stories.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final (entry, analysed) = stories[i];
              if (analysed == null) return _pendingCard(entry);
              final story = analysed;
              final remaining = story.toCheck.length;
              final label = remainingLabel(story.pronounsToCheck.length, story.pictosToCheck.length);
              return _StoryCard(
                title: entry.title,
                subtitle: Text(
                  remaining == 0 ? 'Prête : touchez l’histoire pour la lire' : 'À vérifier : $label',
                  style: TextStyle(color: remaining == 0 ? Colors.green : checkColor, fontSize: 16),
                ),
                buttons: widget.list == StoryList.toCheck
                    ? [
                        FilledButton.icon(
                          onPressed: () => _openVerify(entry, story),
                          icon: const Icon(Icons.fact_check),
                          label: const Text('Vérifier'),
                        ),
                      ]
                    : [
                        OutlinedButton.icon(
                          onPressed: () => _openVerify(entry, story),
                          icon: const Icon(Icons.edit),
                          label: const Text('Modifier'),
                        ),
                      ],
                // Histoire prête : toucher la carte ouvre la lecture.
                onTap: widget.list == StoryList.ready ? () => _openRead(story) : null,
              );
            },
          );
        },
      ),
      floatingActionButton: widget.list != StoryList.toCheck
          ? null
          : FloatingActionButton.extended(
              onPressed: _openImport,
              icon: const Icon(Icons.add_a_photo),
              label: const Text('Nouvelle histoire'),
            ),
    );
  }
}

/// Une histoire de la liste : boutons à droite sur tablette, dessous sur téléphone.
class _StoryCard extends StatelessWidget {
  const _StoryCard({required this.title, required this.subtitle, required this.buttons, this.onTap});
  final String title;
  final Widget subtitle;
  final List<Widget> buttons;

  /// Toute la carte est un grand bouton (lecture), sous les boutons de droite.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontSize: 20)),
        const SizedBox(height: 4),
        subtitle,
      ],
    );
    final actions = Wrap(spacing: 8, runSpacing: 8, children: buttons);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: LayoutBuilder(
            builder: (_, box) => box.maxWidth < 600
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [text, const SizedBox(height: 12), actions],
                  )
                : Row(
                    children: [
                      Expanded(child: text),
                      const SizedBox(width: 16),
                      actions,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
