import 'models.dart';

/// Faut-il une espace entre ce mot et le suivant ?
bool spaceAfter(Token token, Token? next) {
  if (next == null) return false;
  if (token.text.endsWith("'") || token.text.endsWith('’')) return false;
  if (token.text == '-' && token.pos == 'PUNCT') return true;
  if (next.pos == 'PUNCT' && const {'.', ',', ')', '…', '...'}.contains(next.text)) return false;
  if (token.text == '(') return false;
  return true;
}

/// Une carte de lecture : un mot, avec la ponctuation qui l'entoure.
class WordCard {
  WordCard(this.word, this.text);
  final Token? word;
  final String text;
}

const _opening = {'«', '(', '"', '“', '—', '–', '-'};

/// Regroupe les jetons d'une phrase en cartes, une par mot. La ponctuation
/// ouvrante va avec le mot qui suit, le reste avec le mot qui précède.
List<WordCard> wordCards(List<Token> tokens) {
  final cards = <WordCard>[];
  var prefix = '';
  for (var j = 0; j < tokens.length; j++) {
    final t = tokens[j];
    if (t.pos != 'PUNCT') {
      cards.add(WordCard(t, prefix + t.text));
      prefix = '';
      continue;
    }
    if (_opening.contains(t.text) || cards.isEmpty) {
      prefix += t.text == '«' ? '«\u202F' : t.text;
      continue;
    }
    final last = cards.removeLast();
    final glue = const {'.', ',', ')', '…', '...', '"', '”'}.contains(t.text) ? '' : '\u202F';
    cards.add(WordCard(last.word, last.text + glue + t.text));
  }
  if (prefix.isNotEmpty) cards.add(WordCard(null, prefix.trim()));
  return cards;
}
