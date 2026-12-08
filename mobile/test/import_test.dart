import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pictostory/ocr.dart';
import 'package:pictostory/screens/import_screen.dart';
import 'package:pictostory/story_repository.dart';

class FakeReader implements TextReader {
  FakeReader(this.pages);
  final Map<String, String> pages;
  @override
  Future<String> read(String imagePath) async => pages[imagePath] ?? '';
}

class FakePhotos implements PhotoSource {
  FakePhotos(this.paths);
  final List<String> paths;
  @override
  Future<List<String>> take() async => [paths.removeAt(0)];
  @override
  Future<List<String>> choose() async => [...paths..clear()];
}

void main() {
  test('les lignes et les mots coupés sont recollés', () {
    expect(
      cleanText('Le renar-\ndeau dort\nsous l’arbre.\n\nIl   rêve.'),
      'Le renardeau dort sous l’arbre.\n\nIl rêve.',
    );
    expect(cleanText('   '), '');
  });

  test('une histoire ajoutée est gardée sur la tablette', () async {
    final dir = await Directory.systemTemp.createTemp('pictostory');
    addTearDown(() => dir.delete(recursive: true));
    final bundle = _Bundle();
    final repo = StoryRepository(bundle: bundle, saveDir: () async => dir);
    final entry = await repo.addText('Le renard', 'Le renard dort.');
    expect(entry.pending, isTrue);

    final again = StoryRepository(bundle: bundle, saveDir: () async => dir);
    final list = await again.list();
    expect(list.last.title, 'Le renard');
    expect(list.last.text, 'Le renard dort.');
  });

  testWidgets("deux pages en photo, relues puis enregistrées", (tester) async {
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final reader = FakeReader({'p1.jpg': 'Le renard dort.', 'p2.jpg': 'Il se réveille.'});
    String? savedTitle, savedText;
    await tester.pumpWidget(MaterialApp(
      home: ImportScreen(
        reader: reader,
        photos: FakePhotos(['p1.jpg', 'p2.jpg']),
        onSave: (title, text) async {
          savedTitle = title;
          savedText = text;
        },
      ),
    ));

    await tester.tap(find.text('Prendre une page en photo'));
    await tester.pump();
    await tester.tap(find.text('Prendre une page en photo'));
    await tester.pump();
    final field = tester.widget<TextField>(find.byKey(const Key('texte')));
    expect(field.controller!.text, 'Le renard dort.\n\nIl se réveille.');

    // L'enseignant corrige une erreur de lecture et donne un titre.
    await tester.enterText(find.byKey(const Key('texte')), 'Le renard dort.\n\nIl se réveille enfin.');
    await tester.enterText(find.byType(TextField).first, 'Le renard');
    await tester.pump();
    await tester.tap(find.text('Enregistrer'));
    await tester.pump();
    expect(savedTitle, 'Le renard');
    expect(savedText, 'Le renard dort.\n\nIl se réveille enfin.');
  });
}

class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'assets/histoires/index.json') {
      return ByteData.sublistView(Uint8List.fromList('[]'.codeUnits));
    }
    throw FlutterError('absent : $key');
  }
}
