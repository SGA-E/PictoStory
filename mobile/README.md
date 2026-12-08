# App tablette (Flutter, Android)

Deux écrans pour chaque histoire :

- **Vérifier** (enseignant) : tout le texte est affiché, chaque pronom est souligné avec ce qu'il désigne et chaque mot porte son pictogramme ARASAAC. Les pronoms et pictogrammes dont l'application n'est pas sûre sont surlignés en orange. Pour un pictogramme, l'appui montre les autres images possibles. Un appui sur un pronom ouvre les choix (les personnages et les noms proposés par le pipeline, puis tous les personnages de l'histoire) ; un second appui enregistre le choix sur la tablette.
- **Lire** (enfant) : une phrase à la fois, en grand, avec le pictogramme au-dessus des mots et une couleur fixe par personnage. Un pronom ou un pictogramme douteux que l'enseignant n'a pas encore vérifié n'est pas montré : mieux vaut rien qu'une erreur.

Les histoires d'exemple (`assets/histoires/`) viennent du corpus public (`corpus/`), annotées par le pipeline Python sans LLM avec `tools/preparer_histoires_tablette.py`, qui télécharge aussi leurs pictogrammes dans `assets/pictos/` (licence CC BY-NC-SA, voir `assets/pictos/LICENCE.md`). Elles ont le format de `Story.to_dict()` (voir `backend/src/pictostory/models.py`), avec en plus un champ `title`.

Pas encore fait : lancer le pipeline sur la tablette (OCR, spaCy, modèle de langue) et importer une photo d'histoire. Le choix du pictogramme se fait encore sans IA (le premier proposé par ARASAAC). Quand ARASAAC n'a rien, une image d'une autre banque libre (via Global Symbols) est proposée, toujours « à vérifier » et marquée « autre banque ».

## Lancer

```
flutter pub get
flutter test
flutter run            # tablette Android branchée en USB, ou émulateur
flutter run -d chrome  # aperçu dans le navigateur (rien n'y est enregistré)
```
