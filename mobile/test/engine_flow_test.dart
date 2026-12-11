import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pictostory/engine.dart';
import 'package:pictostory/models.dart';
import 'package:pictostory/screens/home_screen.dart';
import 'package:pictostory/settings.dart';
import 'package:pictostory/screens/verify_screen.dart';
import 'package:pictostory/story_repository.dart';

/// Faux moteur : rend l'histoire d'exemple « Le poisson Bulle ».
class FakeEngine implements StoryEngine {
  final calls = <(String, List<String>)>[];
  @override
  Future<Story> analyse(String text, List<String> characters, {required String title}) async {
    calls.add((text, characters));
    final raw = File('assets/histoires/08_poisson.json').readAsStringSync();
    return Story.fromJson(jsonDecode(raw) as Map<String, dynamic>, title: title);
  }
}

class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'assets/histoires/index.json') return ByteData.sublistView(Uint8List.fromList('[]'.codeUnits));
    throw FlutterError('absent : $key');
  }
}

void main() {
  test('la liste de personnages est envoyée au moteur', () {
    final c = Character(id: 'flamme', name: 'Flamme', gender: 'Masc', aliases: ['dragon']);
    expect(c.spec, 'Flamme (il): dragon');
    expect(Character(id: 'n', name: 'Nina').spec, 'Nina');
  });

  testWidgets('texte ajouté → analyse → personnages → nouvelle analyse → vérification', (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Rien n'est écrit sur le disque : l'histoire reste en mémoire.
    final repo = StoryRepository(bundle: _Bundle(), saveDir: () async => null);
    final engine = FakeEngine();
    await tester.runAsync(() => repo.addText('Le poisson', 'Inès a un poisson rouge.'));

    await tester.pumpWidget(MaterialApp(home: HomeScreen(repository: repo, engine: engine, settings: Settings(file: () async => null))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    // Accueil : le texte ajouté est dans « Textes à vérifier ».
    expect(find.text('1 texte'), findsOneWidget);
    await tester.tap(find.text('Textes à vérifier'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Analyser'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    expect(engine.calls.single.$1, 'Inès a un poisson rouge.');
    expect(engine.calls.single.$2, isEmpty);

    // Écran Personnages : l'enseignant dit « elle » pour Inès.
    expect(find.textContaining('Personnages :'), findsOneWidget);
    await tester.tap(find.text('elle').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('C’est bon'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();

    expect(engine.calls.length, 2);
    expect(engine.calls.last.$2, contains('Inès (elle)'));
    expect(find.byType(VerifyScreen), findsOneWidget);
  });
}
