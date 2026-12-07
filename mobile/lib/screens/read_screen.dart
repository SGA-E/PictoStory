import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';
import '../words.dart';

/// Écran de l'enfant : une phrase à la fois, un pictogramme au-dessus des mots,
/// et chaque personnage toujours de la même couleur, qu'il soit nommé ou repris
/// par un pronom. Un pronom que l'enseignant n'a pas encore vérifié n'est relié
/// à personne : mieux vaut rien qu'une erreur.
class ReadScreen extends StatefulWidget {
  const ReadScreen({super.key, required this.story});
  final Story story;

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  int _index = 0;

  Story get story => widget.story;

  @override
  Widget build(BuildContext context) {
    final sentences = story.readingSentences;
    final tokens = [for (final r in sentences[_index]) story.tokenAt(r)];
    final last = _index == sentences.length - 1;
    return Scaffold(
      appBar: AppBar(title: Text(story.title)),
      body: SafeArea(
        child: Column(
          children: [
            LinearProgressIndicator(value: (_index + 1) / sentences.length),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    runSpacing: 24,
                    children: [
                      for (var j = 0; j < tokens.length; j++)
                        Padding(
                          padding: EdgeInsets.only(
                            right: spaceAfter(tokens[j], j + 1 < tokens.length ? tokens[j + 1] : null) ? 14 : 2,
                          ),
                          child: _Word(story: story, token: tokens[j]),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
              child: Row(
                children: [
                  _NavButton(
                    icon: Icons.arrow_back,
                    label: 'Avant',
                    onPressed: _index == 0 ? null : () => setState(() => _index--),
                  ),
                  const Spacer(),
                  _NavButton(
                    icon: last ? Icons.check : Icons.arrow_forward,
                    label: last ? 'Fini' : 'Après',
                    onPressed: last ? () => Navigator.pop(context) : () => setState(() => _index++),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.icon, required this.label, this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size(160, 64),
          textStyle: const TextStyle(fontSize: 22),
        ),
        onPressed: onPressed,
        icon: Icon(icon, size: 28),
        label: Text(label),
      );
}

const _pictoSize = 72.0;

class _Word extends StatelessWidget {
  const _Word({required this.story, required this.token});
  final Story story;
  final Token token;

  @override
  Widget build(BuildContext context) {
    // Un pronom non vérifié n'est relié à rien pour l'enfant.
    final id = token.needsCheck ? null : token.characterId;
    final character = story.character(id);
    final color = character == null ? null : characterColor(story.characterIndex(character.id));
    final isPunct = token.pos == 'PUNCT';

    Widget top;
    if (character != null) {
      top = _CharacterBadge(name: character.name, color: color!);
    } else if (token.pictogram != null && !isPunct) {
      top = Image.network(
        token.pictogram!.imageUrl,
        width: _pictoSize,
        height: _pictoSize,
        errorBuilder: (_, _, _) => const SizedBox(width: _pictoSize, height: _pictoSize),
      );
    } else {
      top = const SizedBox(height: _pictoSize);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        top,
        const SizedBox(height: 6),
        Container(
          decoration: color == null
              ? null
              : BoxDecoration(border: Border(bottom: BorderSide(color: color, width: 4))),
          child: Text(
            token.text,
            style: TextStyle(
              fontSize: 40,
              color: color,
              fontWeight: color == null ? FontWeight.w400 : FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

/// À la place du pictogramme : une pastille au nom du personnage.
class _CharacterBadge extends StatelessWidget {
  const _CharacterBadge({required this.name, required this.color});
  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        height: _pictoSize,
        constraints: const BoxConstraints(minWidth: _pictoSize),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(16)),
        child: Align(
          widthFactor: 1,
          child: Text(name, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700)),
        ),
      );
}
