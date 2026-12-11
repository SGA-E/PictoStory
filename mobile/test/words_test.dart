import 'package:flutter_test/flutter_test.dart';
import 'package:pictostory/models.dart';
import 'package:pictostory/words.dart';

Token t(String text, [String pos = 'NOUN']) => Token(text: text, lemma: text, pos: pos);

void main() {
  test('une carte par mot, ponctuation collée au mot voisin', () {
    final cards = wordCards([
      t('«', 'PUNCT'), t('Viens'), t('ici', 'ADV'), t('!', 'PUNCT'), t('»', 'PUNCT'),
      t('dit'), t('Tom', 'PROPN'), t('.', 'PUNCT'),
    ]);
    expect(cards.map((c) => c.text), ['« Viens', 'ici ! »', 'dit', 'Tom.']);
    expect(cards.every((c) => c.word != null), isTrue);
  });
}
