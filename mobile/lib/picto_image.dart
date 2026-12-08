import 'package:material_ui/material_ui.dart';

import 'models.dart';

/// Image d'un pictogramme ARASAAC : d'abord celle fournie avec l'appli
/// (hors connexion), sinon celle du site d'ARASAAC.
class PictoImage extends StatelessWidget {
  const PictoImage(this.pictogram, {super.key, required this.size});
  final Pictogram pictogram;
  final double size;

  @override
  Widget build(BuildContext context) {
    final label = pictogram.keywords.isEmpty ? 'pictogramme' : pictogram.keywords.first;
    return Semantics(
      image: true,
      label: label,
      child: Image.asset(
        'assets/pictos/${pictogram.id}.png',
        width: size,
        height: size,
        errorBuilder: (_, _, _) => Image.network(
          pictogram.imageUrl,
          width: size,
          height: size,
          errorBuilder: (_, _, _) => SizedBox(width: size, height: size),
        ),
      ),
    );
  }
}

/// Mention obligatoire de la licence ARASAAC (CC BY-NC-SA).
const arasaacCredit =
    'Les symboles pictographiques utilisés sont la propriété du Gouvernement '
    "d'Aragon et ont été créés par Sergio Palao pour ARASAAC (https://arasaac.org), "
    'qui les distribue sous licence Creative Commons BY-NC-SA.';
