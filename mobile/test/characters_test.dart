import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pictostory/models.dart';
import 'package:pictostory/screens/characters_screen.dart';

Story loadSample(String id) => Story.fromJson(
      jsonDecode(File('assets/histoires/$id.json').readAsStringSync()) as Map<String, dynamic>,
    );

List<CharacterDraft> draftsOf(Story story) => [for (final c in story.characters) CharacterDraft.of(c)];

Token word(Story story, String text, {int nth = 0}) =>
    [for (final s in story.sentences) ...s.tokens.where((t) => t.text == text)][nth];

void main() {
  test('un prénom de la liste est relié partout où il apparaît', () {
    final story = loadSample('11_soeurs');
    expect(word(story, 'Chloé', nth: 1).characterId, isNull); // « Chloé la colorie »
    story.applyCharacters(draftsOf(story));
    expect(word(story, 'Chloé', nth: 1).characterId, 'chloé');
    expect(story.charactersConfirmed, isTrue);
  });

  test('un personnage retiré : ses pronoms sont à vérifier', () {
    final story = loadSample('12_loup_agneau');
    final il = word(story, 'Il');
    expect((il.characterId, il.referenceSure), ('loup', true));
    story.applyCharacters(draftsOf(story)..removeWhere((d) => d.id == 'loup'));
    expect(il.characterId, isNull);
    expect(il.needsCheck, isTrue);
    expect(word(story, 'loup').characterId, isNull);
  });

  test("« il » ou « elle » : un pronom qui ne s'accorde plus est à vérifier", () {
    final story = loadSample('12_loup_agneau');
    final drafts = draftsOf(story);
    drafts.firstWhere((d) => d.id == 'loup').gender = 'Fem';
    story.applyCharacters(drafts);
    expect(word(story, 'Il').needsCheck, isTrue);
  });

  test("un personnage ajouté, avec ce qu'il est", () {
    final story = loadSample('02_tom_ballon');
    story.applyCharacters([
      ...draftsOf(story),
      CharacterDraft(name: 'Rouge', gender: 'Masc', aliases: ['un ballon']),
    ]);
    final rouge = story.character('rouge')!;
    expect(rouge.aliases, ['ballon']);
    expect(word(story, 'ballon').characterId, 'rouge');
    final saved = Story.fromJson(jsonDecode(jsonEncode(story.toJson())) as Map<String, dynamic>);
    expect(saved.charactersConfirmed, isTrue);
    expect(saved.character('rouge')!.gender, 'Masc');
  });

  testWidgets("l'enseignant ajoute un personnage et dit « elle »", (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final story = loadSample('08_poisson');
    var saved = 0;
    await tester.pumpWidget(MaterialApp(
      home: CharactersScreen(story: story, onSaved: () async => saved++),
    ));
    expect(find.text('Prénom ou nom'), findsNWidgets(2));

    await tester.tap(find.text('Ajouter un personnage'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(4), 'Maman');
    await tester.tap(find.text('elle').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('C’est bon'));
    await tester.pumpAndSettle();

    expect(saved, 1);
    expect(story.character('maman')?.gender, 'Fem');
    expect(story.charactersConfirmed, isTrue);
  });
}
