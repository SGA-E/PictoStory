import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pictostory/models.dart';
import 'package:pictostory/screens/read_screen.dart';
import 'package:pictostory/screens/verify_screen.dart';

Story loadSample(String id) => Story.fromJson(
      jsonDecode(File('assets/histoires/$id.json').readAsStringSync()) as Map<String, dynamic>,
    );

void main() {
  testWidgets("l'enseignant corrige un pronom en deux appuis", (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final story = loadSample('07_deux_garcons');
    var saves = 0;
    final total = story.pronounsToCheck.length;
    final pictos = story.pictosToCheck.length;
    await tester.pumpWidget(MaterialApp(
      home: VerifyScreen(story: story, onChanged: () async => saves++),
    ));
    expect(find.textContaining('$total pronoms et $pictos pictogrammes'), findsOneWidget);

    // « Sami l'aide » : l' = Hugo, déjà proposé. Un appui confirme.
    await tester.tap(find.text("l'"));
    await tester.pumpAndSettle();
    expect(find.text('Que désigne « l\' » ?'), findsOneWidget);
    expect(find.text('proposé'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Hugo'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(story.pronounsToCheck.length, total - 1);
    expect(story.tokenAt(const TokenRef(3, 1)).characterId, 'hugo');

    // « Il pleure un peu » : la règle a proposé Sami, c'est Hugo qui pleure.
    await tester.tap(find.text('Il'));
    await tester.pumpAndSettle();
    expect(find.text('Que désigne « Il » ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Hugo'));
    await tester.pumpAndSettle();
    expect(story.tokenAt(const TokenRef(4, 0)).characterId, 'hugo');
    expect(story.pronounsToCheck.length, total - 2);

    // « Vérifier le suivant » va au premier mot douteux du texte : un pictogramme.
    await tester.tap(find.text('Vérifier le suivant'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Quel pictogramme pour'), findsOneWidget);
    await tester.tap(find.text('Aucun pictogramme pour ce mot'));
    await tester.pumpAndSettle();
    expect(story.pictosToCheck.length, pictos - 1);
    expect(saves, 3);
  });

  testWidgets("l'enfant ne voit pas de lien pour un pronom non vérifié", (tester) async {
    final story = loadSample('07_deux_garcons');
    final ref = story.pronounsToCheck.first;
    final name = story.referenceLabel(story.tokenAt(ref));
    // Aller à la phrase du pronom.
    await tester.pumpWidget(MaterialApp(home: ReadScreen(story: story)));
    final shown = story.readingSentences.indexWhere((r) => r.contains(ref));
    for (var i = 0; i < shown; i++) {
      await tester.tap(find.text('Après'));
      await tester.pump();
    }
    final badges = find.text(name!).evaluate().length;

    story.validateReference(ref, story.tokenAt(ref).characterId);
    await tester.pumpWidget(MaterialApp(home: ReadScreen(story: story, key: UniqueKey())));
    for (var i = 0; i < shown; i++) {
      await tester.tap(find.text('Après'));
      await tester.pump();
    }
    expect(find.text(name).evaluate().length, badges + 1);
  });
}
