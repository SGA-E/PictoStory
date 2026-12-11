import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../picto_image.dart';
import '../theme.dart';
import '../words.dart';

/// Écran de l'enfant : une phrase à la fois, un pictogramme au-dessus des mots,
/// et chaque personnage toujours de la même couleur, qu'il soit nommé ou repris
/// par un pronom. Un pronom que l'enseignant n'a pas encore vérifié n'est relié
/// à personne : mieux vaut rien qu'une erreur.
class ReadScreen extends StatefulWidget {
  const ReadScreen({super.key, required this.story, this.allWordsInCards = false});
  final Story story;

  /// Réglage : tous les mots en cartes, ou seulement ceux qui ont un pictogramme.
  final bool allWordsInCards;

  @override
  State<ReadScreen> createState() => _ReadScreenState();
}

class _ReadScreenState extends State<ReadScreen> {
  int _index = 0;
  bool _whole = false;

  Story get story => widget.story;

  @override
  Widget build(BuildContext context) {
    final sentences = story.readingSentences;
    final tokens = [for (final r in sentences[_index]) story.tokenAt(r)];
    final last = _index == sentences.length - 1;
    final cards = wordCards(tokens);
    // Toutes les cartes d'une phrase ont la même largeur : celle du mot le plus long.
    final cardWidth = _widestCard(context, story, cards, widget.allWordsInCards);
    return Scaffold(
      appBar: AppBar(
        title: Text(story.title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: () => setState(() => _whole = !_whole),
              icon: Icon(_whole ? Icons.view_carousel : Icons.article),
              label: Text(_whole ? 'Phrase par phrase' : 'Texte entier'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: _whole ? _wholeText(sentences) : Column(
          children: [
            LinearProgressIndicator(value: (_index + 1) / sentences.length),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 16,
                    children: [
                      for (final card in cards) _Word(story: story, card: card, width: cardWidth, allInCards: widget.allWordsInCards),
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

extension on _ReadScreenState {
  /// Tout le texte d'un coup : une rangée de cartes par phrase, toutes de la
  /// même largeur (celle du mot le plus long de l'histoire).
  Widget _wholeText(List<List<TokenRef>> sentences) {
    final all = [
      for (final refs in sentences) wordCards([for (final r in refs) story.tokenAt(r)]),
    ];
    final width = _widestCard(context, story, [for (final cards in all) ...cards], widget.allWordsInCards);
    return ListView.separated(
      padding: const EdgeInsets.all(32),
      itemCount: all.length,
      // Un espace bien plus grand entre deux phrases qu'entre deux lignes d'une même phrase.
      separatorBuilder: (_, _) => const SizedBox(height: 56),
      itemBuilder: (context, i) => Wrap(
        spacing: 12,
        runSpacing: 16,
        children: [for (final card in all[i]) _Word(story: story, card: card, width: width, allInCards: widget.allWordsInCards)],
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
const _minCardWidth = 120.0;
const _cardPadding = 12.0;
const _wordStyle = TextStyle(fontSize: 36, height: 1.2, fontWeight: FontWeight.w700);

/// Le personnage d'une carte, si l'enfant doit le voir (un pronom non vérifié
/// n'est relié à personne).
Character? _characterOf(Story story, WordCard card) {
  final token = card.word;
  return story.character(token == null || token.needsCheck ? null : token.characterId);
}

/// Seuls les mots qui ont un pictogramme (ou un personnage) sont en carte.
bool _hasCard(Story story, WordCard card, bool allInCards) =>
    allInCards || _characterOf(story, card) != null || card.word?.shownPictogram != null;

/// Largeur commune des cartes : celle du mot en carte le plus long.
double _widestCard(BuildContext context, Story story, List<WordCard> cards, bool allInCards) {
  // La taille du texte choisie dans les réglages agrandit aussi les cartes.
  final scaler = MediaQuery.textScalerOf(context);
  return cards
      .where((c) => _hasCard(story, c, allInCards))
      .fold<double>(_minCardWidth, (w, c) => w > _cardWidthFor(c.text, scaler) ? w : _cardWidthFor(c.text, scaler));
}

double _cardWidthFor(String text, TextScaler scaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: _wordStyle),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
  )..layout();
  return painter.width + 2 * _cardPadding + 6;
}

/// Chaque mot dans une carte de même hauteur : pictogramme (ou espace vide)
/// en haut, mot en bas. La ponctuation va dans la carte du mot voisin.
class _Word extends StatelessWidget {
  const _Word({required this.story, required this.card, required this.width, required this.allInCards});
  final Story story;
  final WordCard card;
  final double width;
  final bool allInCards;

  @override
  Widget build(BuildContext context) {
    final token = card.word;
    final character = _characterOf(story, card);
    final color = character == null ? null : characterColor(story.characterIndex(character.id));
    final scheme = Theme.of(context).colorScheme;

    if (!_hasCard(story, card, allInCards)) {
      // Mot sans pictogramme : texte seul, aligné sur le mot des cartes.
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 12 + _pictoSize + 8, 4, 8),
        child: Text(card.text, maxLines: 1, style: _wordStyle.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w400)),
      );
    }

    Widget? top;
    if (character != null) {
      top = _CharacterBadge(name: character.name, color: color!);
    } else if (token?.shownPictogram != null) {
      top = PictoImage(token!.shownPictogram!, size: _pictoSize);
    }
    final word = Text(
      card.text,
      maxLines: 1,
      style: _wordStyle.copyWith(
        color: color ?? scheme.onSurface,
        fontWeight: color == null ? FontWeight.w400 : FontWeight.w700,
      ),
    );

    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(_cardPadding, 12, _cardPadding, 8),
      decoration: BoxDecoration(
        color: color == null ? scheme.surfaceContainerLowest : Color.alphaBlend(color.withValues(alpha: 0.15), scheme.surfaceContainerLowest),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color ?? scheme.outlineVariant, width: color == null ? 1.5 : 3),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 4, offset: Offset(0, 2))],
      ),
      child: top == null
          // Carte sans pictogramme : même hauteur que les autres, mot au centre.
          ? Stack(
              alignment: Alignment.center,
              children: [
                Visibility(
                  visible: false,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [const SizedBox(height: _pictoSize + 8), word],
                  ),
                ),
                word,
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: _pictoSize, child: Align(widthFactor: 1, child: top)),
                const SizedBox(height: 8),
                word,
              ],
            ),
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
