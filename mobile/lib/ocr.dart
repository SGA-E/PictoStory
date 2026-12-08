// Lecture du texte d'une photo, sur la tablette et sans connexion.
//
// On utilise la reconnaissance de texte de ML Kit (Google), dont le modèle
// pour l'alphabet latin est fourni avec l'appli. Le texte lu doit toujours
// être relu par l'enseignant : une photo floue ou penchée donne des erreurs.

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Lit le texte d'une image. Remplaçable dans les tests.
abstract class TextReader {
  Future<String> read(String imagePath);
}

class MlKitTextReader implements TextReader {
  TextRecognizer? _recognizer;

  /// ML Kit ne fonctionne que sur Android et iOS (pas dans l'aperçu web).
  static bool get isSupported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<String> read(String imagePath) async {
    final recognizer = _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
    final result = await recognizer.processImage(InputImage.fromFilePath(imagePath));
    // Un bloc de ML Kit correspond à peu près à un paragraphe de la page.
    return cleanText([
      for (final block in result.blocks) [for (final line in block.lines) line.text].join('\n'),
    ].join('\n\n'));
  }

  Future<void> close() async => _recognizer?.close();
}

/// Recolle les lignes d'un même paragraphe et les mots coupés en fin de ligne.
///
/// « Le renar-\ndeau dort » → « Le renardeau dort ». Les paragraphes (séparés
/// par une ligne vide) sont gardés. Même règle que clean_text côté Python.
String cleanText(String raw) {
  final paragraphs = raw.trim().split(RegExp(r'\n\s*\n'));
  final cleaned = <String>[];
  for (var para in paragraphs) {
    para = para.replaceAllMapped(RegExp(r'(\p{L})-\n(\p{L})', unicode: true), (m) => '${m[1]}${m[2]}');
    para = para.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');
    if (para.isNotEmpty) cleaned.add(para);
  }
  return cleaned.join('\n\n');
}
