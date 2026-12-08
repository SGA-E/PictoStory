// Le moteur d'analyse (pronoms, pictogrammes) qui tourne sur la tablette.
//
// Il est écrit en Python (backend/src/pictostory) et embarqué dans l'appli
// Android avec Chaquopy ; MainActivity.kt le relie à ce canal.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'models.dart';

abstract class StoryEngine {
  /// Analyse un texte. `characters` : la liste de l'enseignant, au format
  /// du moteur (« Flamme (il): dragon »).
  Future<Story> analyse(String text, List<String> characters, {required String title});
}

class TabletEngine implements StoryEngine {
  static const _channel = MethodChannel('pictostory/moteur');

  /// Le moteur n'existe que dans l'appli Android (pas dans l'aperçu web).
  static bool get isSupported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<Story> analyse(String text, List<String> characters, {required String title}) async {
    final json = await _channel.invokeMethod<String>('analyser', {'texte': text, 'personnages': characters});
    return Story.fromJson(jsonDecode(json!) as Map<String, dynamic>, title: title);
  }
}
