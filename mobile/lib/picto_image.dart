import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

/// Images des pictogrammes gardées sur la tablette.
///
/// Les histoires d'exemple ont leurs images dans l'appli. Pour une histoire
/// ajoutée par photo, les images sont téléchargées une fois (pendant que
/// l'enseignant prépare l'histoire), puis l'enfant peut lire sans connexion.
class PictoCache {
  PictoCache._();
  static final instance = PictoCache._();

  final _pending = <String, Future<File?>>{};
  Directory? _dir;

  Future<Directory> _folder() async {
    final docs = await getApplicationDocumentsDirectory();
    return _dir ??= await Directory('${docs.path}/pictos').create(recursive: true);
  }

  /// Le fichier de l'image, téléchargé si besoin ; null sans connexion.
  Future<File?> file(Pictogram p) {
    if (kIsWeb) return Future.value(null);
    final name = p.assetPath.split('/').last;
    return _pending.putIfAbsent(name, () async {
      final file = File('${(await _folder()).path}/$name');
      if (await file.exists()) return file;
      try {
        final client = HttpClient();
        final response = await (await client.getUrl(Uri.parse(p.imageUrl))).close();
        if (response.statusCode != 200) {
          _pending.remove(name);
          return null;
        }
        final bytes = await consolidateHttpClientResponseBytes(response);
        await file.writeAsBytes(bytes);
        return file;
      } catch (_) {
        _pending.remove(name); // on réessaiera avec une connexion
        return null;
      }
    });
  }

  /// Télécharge d'avance toutes les images d'une histoire (choisies et proposées).
  Future<void> prefetch(Story story) async {
    final seen = <String>{};
    for (final s in story.sentences) {
      for (final t in s.tokens) {
        for (final p in [if (t.pictogram != null) t.pictogram!, ...t.candidates]) {
          if (seen.add(p.assetPath)) await file(p);
        }
      }
    }
  }
}

/// Image d'un pictogramme : d'abord celle fournie avec l'appli, sinon celle
/// gardée sur la tablette, sinon celle du site (aperçu web).
class PictoImage extends StatelessWidget {
  const PictoImage(this.pictogram, {super.key, required this.size});
  final Pictogram pictogram;
  final double size;

  @override
  Widget build(BuildContext context) {
    final label = pictogram.keywords.isEmpty ? 'pictogramme' : pictogram.keywords.first;
    final image = _image();
    // Les pictogrammes sont dessinés pour un fond blanc : en mode sombre, on
    // les pose sur une pastille blanche pour garder leurs contours visibles.
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      image: true,
      label: label,
      child: dark
          ? DecoratedBox(
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size / 8)),
              child: image,
            )
          : image,
    );
  }

  Widget _image() {
    return Image.asset(
        pictogram.assetPath,
        width: size,
        height: size,
        errorBuilder: (_, _, _) => kIsWeb
            ? Image.network(
                pictogram.imageUrl,
                width: size,
                height: size,
                errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
              )
            : FutureBuilder<File?>(
                future: PictoCache.instance.file(pictogram),
                builder: (_, snap) => snap.data == null
                    ? SizedBox(width: size, height: size)
                    : Image.file(snap.data!, width: size, height: size),
              ),
    );
  }
}

/// Mention obligatoire de la licence ARASAAC (CC BY-NC-SA).
const arasaacCredit =
    'Les symboles pictographiques utilisés sont la propriété du Gouvernement '
    "d'Aragon et ont été créés par Sergio Palao pour ARASAAC (https://arasaac.org), "
    'qui les distribue sous licence Creative Commons BY-NC-SA.';

/// Banques de secours, utilisées seulement quand ARASAAC n'a pas d'image.
const otherBanksCredit =
    "Quand ARASAAC n'a pas d'image pour un mot, PictoStory en cherche une via "
    'Global Symbols (https://globalsymbols.com) dans ces banques : '
    'Mulberry Symbols, Mulberry Additional Symbols et Mulberry Plus Collection '
    '(CC BY-SA 4.0), Sclera Symbols (CC BY-NC 4.0), Jellow (CC BY-NC-SA 4.0), '
    'Tawasol (CC BY-SA 4.0), AAC Image Library (CC BY-NC-SA 4.0).';
