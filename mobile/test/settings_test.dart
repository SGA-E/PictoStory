import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pictostory/settings.dart';

void main() {
  test('le réglage des cartes est gardé sur la tablette', () async {
    final dir = await Directory.systemTemp.createTemp('reglages');
    final file = File('${dir.path}/reglages.json');
    final first = Settings(file: () async => file);
    expect(first.allWordsInCards, isFalse);
    first.allWordsInCards = true;
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final again = Settings(file: () async => file);
    await again.load();
    expect(again.allWordsInCards, isTrue);
    await dir.delete(recursive: true);
  });
}
