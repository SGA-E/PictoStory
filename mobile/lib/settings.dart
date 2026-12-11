import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Réglages de l'appli, gardés sur la tablette dans reglages.json.
/// Dans le navigateur, ils restent en mémoire le temps de la visite.
class Settings extends ChangeNotifier {
  Settings({Future<File?> Function()? file}) : _file = file ?? _defaultFile;

  final Future<File?> Function() _file;

  /// Lecture : tous les mots en cartes, ou seulement ceux qui ont un
  /// pictogramme (les autres restent en texte simple).
  bool get allWordsInCards => _allWordsInCards;
  bool _allWordsInCards = false;

  set allWordsInCards(bool value) {
    if (value == _allWordsInCards) return;
    _allWordsInCards = value;
    notifyListeners();
    _save().ignore();
  }

  Future<void> load() async {
    try {
      final file = await _file();
      if (file == null || !await file.exists()) return;
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _allWordsInCards = json['tous_les_mots_en_cartes'] as bool? ?? false;
      notifyListeners();
    } catch (_) {
      // Fichier abîmé : on garde les réglages par défaut.
    }
  }

  Future<void> _save() async {
    final file = await _file();
    if (file == null) return;
    await file.writeAsString(jsonEncode({'tous_les_mots_en_cartes': _allWordsInCards}));
  }

  static Future<File?> _defaultFile() async {
    if (kIsWeb) return null;
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/reglages.json');
  }
}
