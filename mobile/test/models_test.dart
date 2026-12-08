import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pictostory/models.dart';

Story loadSample(String id) => Story.fromJson(
      jsonDecode(File('assets/histoires/$id.json').readAsStringSync()) as Map<String, dynamic>,
    );

void main() {
  test('lit une histoire produite par le pipeline Python', () {
    final story = loadSample('07_deux_garcons');
    expect(story.title, 'Hugo et Sami au parc');
    expect(story.characters.map((c) => c.name), ['Hugo', 'Sami']);
    expect(story.pronouns, isNotEmpty);
    expect(story.pronounsToCheck, isNotEmpty);
  });

  test('le JSON ressort identique', () {
    final raw = jsonDecode(File('assets/histoires/11_soeurs.json').readAsStringSync());
    final story = Story.fromJson(raw as Map<String, dynamic>);
    expect(jsonDecode(jsonEncode(story.toJson())), raw);
  });

  test("le choix de l'enseignant : personnage, chose ou rien", () {
    final story = loadSample('07_deux_garcons');
    final ref = story.pronounsToCheck.first;
    final before = story.pronounsToCheck.length;

    story.validateReference(ref, 'sami');
    var tok = story.tokenAt(ref);
    expect(tok.characterId, 'sami');
    expect(tok.referent, isNull);
    expect(tok.referenceSure, isTrue);
    expect(story.pronounsToCheck.length, before - 1);
    expect(story.referenceLabel(tok), 'Sami');

    story.validateReference(ref, 'balançoire');
    tok = story.tokenAt(ref);
    expect(tok.characterId, isNull);
    expect(tok.referent, 'balançoire');

    story.validateReference(ref, null);
    expect(tok.characterId, isNull);
    expect(tok.referent, isNull);
    expect(tok.referenceSure, isTrue);
  });

  test('les phrases coupées par spaCy sont recollées pour l\'affichage', () {
    final garcons = loadSample('07_deux_garcons');
    expect(garcons.readingSentences.map(garcons.textOf).toList(), [
      'Hugo et Sami jouent au parc.',
      'Hugo tombe de la balançoire.',
      "Sami l'aide à se relever.",
      'Il pleure un peu, puis il sourit.',
    ]);
    final gateau = loadSample('17_gateau_dialogue');
    expect(gateau.readingSentences.map(gateau.textOf).toList(), [
      'Emma entre dans la cuisine.',
      'Maman prépare un gâteau.',
      "Emma lui demande : - Je peux t'aider ?",
      'Maman lui sourit et elle lui donne une cuillère.',
    ]);
  });

  test("un pictogramme douteux n'est montré à l'enfant qu'une fois vérifié", () {
    final story = loadSample('02_tom_ballon');
    final ref = story.pictosToCheck.first;
    final token = story.tokenAt(ref);
    expect(token.shownPictogram, isNull);
    final other = token.candidates.last;
    story.validatePictogram(ref, other);
    expect(token.shownPictogram?.id, other.id);
    expect(story.pictosToCheck, isNot(contains(ref)));
    story.validatePictogram(ref, null);
    expect(token.shownPictogram, isNull);
    expect(token.toValidate, isFalse);
  });

  test("une image d'une autre banque a son propre fichier et sa banque", () {
    final story = loadSample('02_tom_ballon');
    final milieu = story.sentences.expand((s) => s.tokens).firstWhere((t) => t.text == 'milieu');
    final picto = milieu.pictogram!;
    expect(picto.isArasaac, isFalse);
    expect(picto.credit, 'Mulberry Symbols');
    expect(picto.assetPath, 'assets/pictos/globalsymbols_${picto.id}.png');
    expect(File(picto.assetPath).existsSync(), isTrue);
    expect(milieu.pictoNeedsCheck, isTrue);
    expect(Pictogram(id: 7, keywords: const []).assetPath, 'assets/pictos/7.png');
  });
}
