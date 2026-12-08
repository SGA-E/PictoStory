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
    expect(story.toCheck, isNotEmpty);
  });

  test('le JSON ressort identique', () {
    final raw = jsonDecode(File('assets/histoires/11_soeurs.json').readAsStringSync());
    final story = Story.fromJson(raw as Map<String, dynamic>);
    expect(jsonDecode(jsonEncode(story.toJson())), raw);
  });

  test("le choix de l'enseignant : personnage, chose ou rien", () {
    final story = loadSample('07_deux_garcons');
    final ref = story.toCheck.first;
    final before = story.toCheck.length;

    story.validateReference(ref, 'sami');
    var tok = story.tokenAt(ref);
    expect(tok.characterId, 'sami');
    expect(tok.referent, isNull);
    expect(tok.referenceSure, isTrue);
    expect(story.toCheck.length, before - 1);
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
}
