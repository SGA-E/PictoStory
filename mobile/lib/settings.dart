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

  /// Mode sombre : fond foncé, texte clair.
  bool get darkMode => _darkMode;
  bool _darkMode = false;
  set darkMode(bool value) => _set(() => _darkMode = value, value != _darkMode);

  /// Tous les textes de l'appli en gras.
  bool get boldText => _boldText;
  bool _boldText = false;
  set boldText(bool value) => _set(() => _boldText = value, value != _boldText);

  /// Crans de la taille du texte (1 = taille normale).
  static const textScales = [0.85, 1.0, 1.15, 1.3, 1.5, 1.75];
  static const _normalStep = 1;

  /// Cran choisi, de 0 (plus petit) à textScales.length - 1 (plus grand).
  int get textScaleStep => _textScaleStep;
  int _textScaleStep = _normalStep;
  set textScaleStep(int value) {
    final step = value.clamp(0, textScales.length - 1);
    _set(() => _textScaleStep = step, step != _textScaleStep);
  }

  double get textScale => textScales[_textScaleStep];

  void _set(void Function() change, bool changed) {
    if (!changed) return;
    change();
    notifyListeners();
    _save().ignore();
  }

  Future<void> load() async {
    try {
      final file = await _file();
      if (file == null || !await file.exists()) return;
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      _allWordsInCards = json['tous_les_mots_en_cartes'] as bool? ?? false;
      _darkMode = json['mode_sombre'] as bool? ?? false;
      _boldText = json['texte_en_gras'] as bool? ?? false;
      _textScaleStep = (json['cran_taille_texte'] as int? ?? _normalStep).clamp(0, textScales.length - 1);
      notifyListeners();
    } catch (_) {
      // Fichier abîmé : on garde les réglages par défaut.
    }
  }

  Future<void> _save() async {
    final file = await _file();
    if (file == null) return;
    await file.writeAsString(
      jsonEncode({
        'tous_les_mots_en_cartes': _allWordsInCards,
        'mode_sombre': _darkMode,
        'texte_en_gras': _boldText,
        'cran_taille_texte': _textScaleStep,
      }),
    );
  }

  static Future<File?> _defaultFile() async {
    if (kIsWeb) return null;
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/reglages.json');
  }
}
