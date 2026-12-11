import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pictostory/screens/read_screen.dart';
import 'package:pictostory/screens/story_list_screen.dart';
import 'package:pictostory/screens/verify_screen.dart';
import 'package:pictostory/settings.dart';
import 'package:pictostory/story_repository.dart';

/// Une seule histoire d'exemple, lue depuis le dossier assets.
class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final bytes = key == 'assets/histoires/index.json'
        ? Uint8List.fromList('[{"id": "02_tom_ballon", "title": "Le ballon de Tom"}]'.codeUnits)
        : File(key).readAsBytesSync();
    return ByteData.sublistView(bytes);
  }
}

void main() {
  testWidgets('histoire prête : toucher la carte ouvre la lecture, « Modifier » la vérification', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final repo = StoryRepository(bundle: _Bundle(), saveDir: () async => null);
    final entry = (await tester.runAsync(repo.list))!.single;
    final story = (await tester.runAsync(() => repo.load(entry)))!;
    for (final ref in story.toCheck) {
      final token = story.tokenAt(ref);
      if (token.pictoNeedsCheck) story.validatePictogram(ref, token.pictogram);
      if (token.needsCheck) story.validateReference(ref, token.characterId ?? token.referent);
    }
    story.charactersConfirmed = true;

    await tester.pumpWidget(MaterialApp(
      home: StoryListScreen(list: StoryList.ready, repository: repo, settings: Settings(file: () async => null)),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();

    expect(find.text('Lire'), findsNothing);
    await tester.tap(find.text('Le ballon de Tom'));
    await tester.pumpAndSettle();
    expect(find.byType(ReadScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modifier'));
    await tester.pumpAndSettle();
    expect(find.byType(VerifyScreen), findsOneWidget);
  });
}
