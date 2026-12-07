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
