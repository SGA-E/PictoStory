// Histoire annotée, telle que la produit le pipeline Python (Story.to_dict()).
//
// Les noms des champs JSON sont ceux de backend/src/pictostory/models.py.

import 'words.dart';

class Pictogram {
  Pictogram({
    required this.id,
    required this.keywords,
    this.source = 'arasaac',
    this.url = '',
    this.credit = '',
    this.categories = const [],
  });

  final int id;
  final List<String> keywords;

  /// « arasaac », ou « globalsymbols » pour une banque de secours.
  final String source;

  /// Adresse de l'image pour les banques autres qu'ARASAAC.
  final String url;

  /// Banque d'origine (« Mulberry Symbols »...), vide pour ARASAAC.
  final String credit;

  /// Thèmes ARASAAC (« animal », « sport »...), gardés tels quels.
  final List<String> categories;

  bool get isArasaac => source == 'arasaac';

  String get imageUrl =>
      isArasaac ? 'https://static.arasaac.org/pictograms/$id/${id}_500.png' : url;

  /// Image fournie avec l'appli (même nom que dans tools/preparer_histoires_tablette.py).
  String get assetPath => isArasaac ? 'assets/pictos/$id.png' : 'assets/pictos/${source}_$id.png';

  factory Pictogram.fromJson(Map<String, dynamic> json) => Pictogram(
        id: json['id'] as int,
        keywords: List<String>.from(json['keywords'] ?? const []),
        source: json['source'] as String? ?? 'arasaac',
        url: json['url'] as String? ?? '',
        credit: json['credit'] as String? ?? '',
        categories: List<String>.from(json['categories'] ?? const []),
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'keywords': keywords, 'source': source, 'url': url, 'credit': credit, 'categories': categories};
}

class Character {
  Character({required this.id, required this.name, this.gender, this.number, this.aliases = const []});

  final String id;
  String name;

  /// « Masc » (on dit « il »), « Fem » (« elle ») ou null.
  String? gender;
  String? number;

  /// Autres noms qui le désignent dans l'histoire (« dragon », « grand-mère »).
  List<String> aliases;

  factory Character.fromJson(Map<String, dynamic> json) => Character(
        id: json['id'] as String,
        name: json['name'] as String,
        gender: json['gender'] as String?,
        number: json['number'] as String?,
        aliases: List<String>.from(json['aliases'] ?? const []),
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'gender': gender, 'number': number, 'aliases': aliases};

  /// Le personnage tel que le moteur le comprend : « Flamme (il): dragon ».
  String get spec {
    final pronoun = switch (gender) { 'Masc' => ' (il)', 'Fem' => ' (elle)', _ => '' };
    return '$name$pronoun${aliases.isEmpty ? '' : ': ${aliases.join(', ')}'}';
  }
}

class Token {
  Token({
    required this.text,
    required this.lemma,
    required this.pos,
    this.pictogram,
    this.candidates = const [],
    this.confidence = 0,
    this.toValidate = false,
    this.characterId,
    this.referent,
    this.referenceSure,
    this.referenceOptions = const [],
    this.referenceAgreement = false,
  });

  final String text;
  final String lemma;
  final String pos;
  Pictogram? pictogram;
  final List<Pictogram> candidates;
  double confidence;
  /// Le pictogramme choisi est douteux : l'enseignant doit le vérifier.
  bool toValidate;

  /// Personnage désigné par ce mot (nom ou pronom).
  String? characterId;

  /// Pour un pronom qui désigne une chose : le nom (« herbe »).
  String? referent;

  /// null : ce n'est pas un pronom à relier. true : sûr ou déjà vérifié.
  /// false : l'enseignant doit vérifier.
  bool? referenceSure;
  final List<String> referenceOptions;
  final bool referenceAgreement;

  bool get isPronoun => referenceSure != null;
  bool get needsCheck => referenceSure == false;

  /// Pictogramme douteux, avec d'autres choix possibles.
  bool get pictoNeedsCheck => toValidate && candidates.isNotEmpty;

  /// Pictogramme à montrer à l'enfant : aucun tant qu'il est douteux.
  Pictogram? get shownPictogram => toValidate ? null : pictogram;

  factory Token.fromJson(Map<String, dynamic> json) => Token(
        text: json['text'] as String,
        lemma: json['lemma'] as String? ?? '',
        pos: json['pos'] as String? ?? '',
        pictogram: json['pictogram'] == null
            ? null
            : Pictogram.fromJson(json['pictogram'] as Map<String, dynamic>),
        candidates: [
          for (final c in (json['candidates'] as List? ?? const []))
            Pictogram.fromJson(c as Map<String, dynamic>)
        ],
        confidence: (json['confidence'] as num? ?? 0).toDouble(),
        toValidate: json['to_validate'] as bool? ?? false,
        characterId: json['character_id'] as String?,
        referent: json['referent'] as String?,
        referenceSure: json['reference_sure'] as bool?,
        referenceOptions: List<String>.from(json['reference_options'] ?? const []),
        referenceAgreement: json['reference_agreement'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'text': text,
        'lemma': lemma,
        'pos': pos,
        'pictogram': pictogram?.toJson(),
        'candidates': [for (final c in candidates) c.toJson()],
        'confidence': confidence,
        'to_validate': toValidate,
        'character_id': characterId,
        'referent': referent,
        'reference_sure': referenceSure,
        'reference_options': referenceOptions,
        'reference_agreement': referenceAgreement,
      };
}

class Sentence {
  Sentence({required this.text, required this.tokens});

  final String text;
  final List<Token> tokens;

  factory Sentence.fromJson(Map<String, dynamic> json) => Sentence(
        text: json['text'] as String,
        tokens: [for (final t in json['tokens'] as List) Token.fromJson(t as Map<String, dynamic>)],
      );

  Map<String, dynamic> toJson() => {'text': text, 'tokens': [for (final t in tokens) t.toJson()]};
}

/// Position d'un pronom dans l'histoire.
class TokenRef {
  const TokenRef(this.sentence, this.token);
  final int sentence;
  final int token;

  @override
  bool operator ==(Object other) =>
      other is TokenRef && other.sentence == sentence && other.token == token;

  @override
  int get hashCode => Object.hash(sentence, token);
}

/// Un personnage tel que l'enseignant le décrit sur l'écran « Personnages ».
class CharacterDraft {
  CharacterDraft({this.id, this.name = '', this.gender, this.aliases = const []});

  /// null pour un personnage ajouté par l'enseignant.
  final String? id;
  String name;
  String? gender;
  List<String> aliases;

  factory CharacterDraft.of(Character c) =>
      CharacterDraft(id: c.id, name: c.name, gender: c.gender, aliases: [...c.aliases]);
}

/// Identifiant d'un personnage : même règle que _slug côté Python.
String characterSlug(String name) => name
    .toLowerCase()
    .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '-')
    .replaceAll(RegExp(r'^-+|-+$'), '');

/// Genre d'un pronom sujet ou complément, quand il le dit (« lui » ne le dit pas).
const _pronounGender = {'il': 'Masc', 'ils': 'Masc', 'le': 'Masc', 'elle': 'Fem', 'elles': 'Fem', 'la': 'Fem'};

class Story {
  Story({
    required this.title,
    required this.sentences,
    required this.characters,
    this.charactersConfirmed = false,
  });

  final String title;
  final List<Sentence> sentences;
  final List<Character> characters;

  /// L'enseignant a vérifié la liste des personnages.
  bool charactersConfirmed;

  factory Story.fromJson(Map<String, dynamic> json, {String title = ''}) => Story(
        title: json['title'] as String? ?? title,
        sentences: [
          for (final s in json['sentences'] as List) Sentence.fromJson(s as Map<String, dynamic>)
        ],
        characters: [
          for (final c in json['characters'] as List) Character.fromJson(c as Map<String, dynamic>)
        ],
        charactersConfirmed: json['characters_confirmed'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'title': title,
        'sentences': [for (final s in sentences) s.toJson()],
        'characters': [for (final c in characters) c.toJson()],
        if (charactersConfirmed) 'characters_confirmed': true,
      };

  /// Le texte de l'histoire, pour l'analyser à nouveau.
  String get sourceText => sentences.map((s) => s.text.trim()).where((t) => t.isNotEmpty).join(' ');

  Token tokenAt(TokenRef ref) => sentences[ref.sentence].tokens[ref.token];

  Character? character(String? id) {
    for (final c in characters) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Rang du personnage, pour lui donner toujours la même couleur.
  int characterIndex(String id) => characters.indexWhere((c) => c.id == id);

  Iterable<TokenRef> get pronouns sync* {
    for (var i = 0; i < sentences.length; i++) {
      for (var j = 0; j < sentences[i].tokens.length; j++) {
        if (sentences[i].tokens[j].isPronoun) yield TokenRef(i, j);
      }
    }
  }

  /// Les phrases à afficher. Le découpage de spaCy coupe parfois une phrase en
  /// deux (« Hugo et Sami » / « jouent au parc. ») : on recoupe ici après
  /// chaque point, point d'exclamation ou d'interrogation.
  List<List<TokenRef>> get readingSentences {
    final result = <List<TokenRef>>[];
    var current = <TokenRef>[];
    var pending = false;
    for (var i = 0; i < sentences.length; i++) {
      final tokens = sentences[i].tokens;
      for (var j = 0; j < tokens.length; j++) {
        current.add(TokenRef(i, j));
        final next = j + 1 < tokens.length
            ? tokens[j + 1]
            : (i + 1 < sentences.length && sentences[i + 1].tokens.isNotEmpty ? sentences[i + 1].tokens.first : null);
        pending = _endsSentence(tokens[j]) || (pending && _isClosing(tokens[j]));
        if (pending && (next == null || !_isClosing(next))) {
          result.add(current);
          current = [];
          pending = false;
        }
      }
    }
    if (current.isNotEmpty) result.add(current);
    return result;
  }

  static bool _endsSentence(Token t) =>
      t.pos == 'PUNCT' && const {'.', '!', '?', '…', '...', '?!', '!!'}.contains(t.text);

  static bool _isClosing(Token t) => t.pos == 'PUNCT' && const {'»', '"', ')', '!', '?'}.contains(t.text);

  /// Texte d'une phrase affichée, pour la rappeler à l'enseignant.
  String textOf(List<TokenRef> refs) {
    final buffer = StringBuffer();
    for (var k = 0; k < refs.length; k++) {
      final tok = tokenAt(refs[k]);
      buffer.write(tok.text);
      if (k + 1 < refs.length && spaceAfter(tok, tokenAt(refs[k + 1]))) buffer.write(' ');
    }
    return buffer.toString();
  }

  List<TokenRef> get pronounsToCheck => [for (final r in pronouns) if (tokenAt(r).needsCheck) r];

  /// Mots dont le pictogramme est douteux.
  List<TokenRef> get pictosToCheck => [
        for (final refs in readingSentences)
          for (final r in refs)
            if (tokenAt(r).pictoNeedsCheck) r
      ];

  /// Tout ce que l'enseignant doit vérifier, dans l'ordre du texte.
  List<TokenRef> get toCheck => [
        for (final refs in readingSentences)
          for (final r in refs)
            if (tokenAt(r).needsCheck || tokenAt(r).pictoNeedsCheck) r
      ];

  /// L'enseignant choisit le pictogramme d'un mot, ou aucun (null).
  void validatePictogram(TokenRef ref, Pictogram? choice) {
    final token = tokenAt(ref);
    token.pictogram = choice;
    token.toValidate = false;
    token.confidence = 1;
  }

  /// Ce que désigne un pronom, en clair : le nom du personnage ou la chose.
  String? referenceLabel(Token token) {
    if (token.characterId != null) return character(token.characterId)?.name ?? token.characterId;
    return token.referent;
  }

  /// Libellé d'un choix proposé à l'enseignant (id de personnage ou nom de chose).
  String optionLabel(String option) => character(option)?.name ?? option;

  /// L'enseignant choisit ce que désigne un pronom : un personnage, une chose,
  /// ou rien (null). Même règle que Story.validate_reference côté Python.
  void validateReference(TokenRef ref, String? choice) {
    final token = tokenAt(ref);
    final isCharacter = choice != null && character(choice) != null;
    token.characterId = isCharacter ? choice : null;
    token.referent = choice != null && !isCharacter ? choice : null;
    token.referenceSure = true;
  }

  /// L'enseignant a corrigé la liste des personnages.
  ///
  /// - un personnage retiré n'est plus relié à rien ; ses pronoms sont à vérifier ;
  /// - un prénom ajouté est relié partout où il apparaît dans le texte, comme
  ///   ses autres noms (« le dragon ») ;
  /// - un pronom qui ne s'accorde pas avec le personnage (« elle » pour un
  ///   dragon dont on dit « il ») est à vérifier.
  void applyCharacters(List<CharacterDraft> drafts) {
    final kept = <String>{};
    final updated = <Character>[];
    for (final d in drafts) {
      final name = d.name.trim();
      if (name.isEmpty) continue;
      final aliases = [for (final a in d.aliases) if (_bareNoun(a).isNotEmpty) _bareNoun(a)];
      Character? c = d.id == null ? null : character(d.id);
      if (c == null) {
        var id = characterSlug(name);
        if (id.isEmpty) continue;
        while (kept.contains(id) || (character(id) != null && !drafts.any((o) => o.id == id))) {
          id = '$id-2';
        }
        c = Character(id: id, name: name, number: 'Sing');
      }
      c
        ..name = name
        ..gender = d.gender
        ..aliases = aliases;
      kept.add(c.id);
      updated.add(c);
    }

    final nameWords = <String, String>{};
    final aliasWords = <String, String>{};
    for (final c in updated) {
      for (final w in c.name.split(RegExp(r'\s+'))) {
        if (w.isNotEmpty) nameWords[w.toLowerCase()] = c.id;
      }
      for (final a in c.aliases) {
        aliasWords[a] = c.id;
      }
    }

    for (final s in sentences) {
      for (final t in s.tokens) {
        if (t.characterId != null && !kept.contains(t.characterId)) {
          t.characterId = null;
          if (t.isPronoun) t.referenceSure = false;
        }
        if (t.isPronoun) continue;
        final low = t.text.toLowerCase();
        final isName = t.text.isNotEmpty && t.text[0] != t.text[0].toLowerCase() && nameWords.containsKey(low);
        final isAlias = t.pos == 'NOUN' && (aliasWords.containsKey(low) || aliasWords.containsKey(t.lemma.toLowerCase()));
        if (isName) {
          t.characterId = nameWords[low];
        } else if (isAlias && t.characterId == null) {
          t.characterId = aliasWords[low] ?? aliasWords[t.lemma.toLowerCase()];
        }
      }
    }

    characters
      ..clear()
      ..addAll(updated);

    for (final r in pronouns) {
      final t = tokenAt(r);
      final c = character(t.characterId);
      final g = _pronounGender[t.text.toLowerCase()];
      if (c != null && c.gender != null && g != null && g != c.gender) t.referenceSure = false;
    }
    charactersConfirmed = true;
  }

  /// « un dragon » → « dragon », « la grand-mère » → « grand-mère ».
  static String _bareNoun(String text) {
    final t = text.trim().toLowerCase();
    for (final det in const ['un ', 'une ', 'le ', 'la ', 'les ', 'des ', "l'", 'l’']) {
      if (t.startsWith(det)) return t.substring(det.length).trim();
    }
    return t;
  }
}
