import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';

/// Avant de vérifier une histoire, l'enseignant dit qui en sont les personnages.
///
/// La liste est préremplie avec les prénoms trouvés par l'appli : il suffit de
/// la corriger. Pour chacun : on dit « il » ou « elle », et ce qu'il est
/// (« un dragon », « la grand-mère »), ce qui aide à relier les pronoms.
class CharactersScreen extends StatefulWidget {
  const CharactersScreen({super.key, required this.story, required this.onSaved});

  final Story story;
  final Future<void> Function() onSaved;

  @override
  State<CharactersScreen> createState() => _CharactersScreenState();
}

class _CharactersScreenState extends State<CharactersScreen> {
  late final List<CharacterDraft> _drafts = [for (final c in widget.story.characters) CharacterDraft.of(c)];

  void _add() => setState(() => _drafts.add(CharacterDraft()));

  Future<void> _save() async {
    widget.story.applyCharacters(_drafts);
    await widget.onSaved();
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Personnages : ${widget.story.title}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 96),
        children: [
          const Text(
            "Qui sont les personnages de cette histoire ? Voici ceux que l'appli a trouvés. "
            'Corrigez la liste si besoin, puis appuyez sur « C’est bon ».',
            style: TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < _drafts.length; i++)
            _CharacterCard(
              key: ObjectKey(_drafts[i]),
              draft: _drafts[i],
              color: characterColor(i),
              onRemove: () => setState(() => _drafts.removeAt(i)),
              onChanged: () => setState(() {}),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _add,
              icon: const Icon(Icons.person_add),
              label: const Text('Ajouter un personnage'),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _save,
        icon: const Icon(Icons.check),
        label: const Text('C’est bon'),
      ),
    );
  }
}

class _CharacterCard extends StatefulWidget {
  const _CharacterCard({
    super.key,
    required this.draft,
    required this.color,
    required this.onRemove,
    required this.onChanged,
  });

  final CharacterDraft draft;
  final Color color;
  final VoidCallback onRemove;
  final VoidCallback onChanged;

  @override
  State<_CharacterCard> createState() => _CharacterCardState();
}

class _CharacterCardState extends State<_CharacterCard> {
  late final _name = TextEditingController(text: widget.draft.name);
  late final _what = TextEditingController(text: widget.draft.aliases.join(', '));

  @override
  void dispose() {
    _name.dispose();
    _what.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: widget.color, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    autofocus: d.name.isEmpty,
                    style: const TextStyle(fontSize: 20),
                    decoration: const InputDecoration(labelText: 'Prénom ou nom', hintText: 'Flamme, Mamie Rose…'),
                    onChanged: (v) => d.name = v,
                  ),
                ),
                IconButton(
                  tooltip: 'Ce n’est pas un personnage',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: widget.onRemove,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('On dit :', style: TextStyle(fontSize: 16)),
                SegmentedButton<String?>(
                  segments: const [
                    ButtonSegment(value: 'Masc', label: Text('il')),
                    ButtonSegment(value: 'Fem', label: Text('elle')),
                    ButtonSegment(value: null, label: Text('je ne sais pas')),
                  ],
                  selected: {d.gender},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) {
                    d.gender = v.first;
                    widget.onChanged();
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _what,
              decoration: const InputDecoration(
                labelText: 'C’est… (facultatif)',
                hintText: 'un dragon, la grand-mère',
              ),
              onChanged: (v) => d.aliases = [for (final a in v.split(',')) if (a.trim().isNotEmpty) a.trim()],
            ),
          ],
        ),
      ),
    );
  }
}
