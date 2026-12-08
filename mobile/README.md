# App tablette (Flutter, Android)

Deux écrans pour chaque histoire :

- **Vérifier** (enseignant) : tout le texte est affiché, chaque pronom est souligné avec ce qu'il désigne. Les pronoms dont l'application n'est pas sûre sont surlignés en orange. Un appui sur un pronom ouvre les choix (les personnages et les noms proposés par le pipeline, puis tous les personnages de l'histoire) ; un second appui enregistre le choix sur la tablette.
- **Lire** (enfant) : une phrase à la fois, en grand, avec le pictogramme au-dessus des mots et une couleur fixe par personnage. Un pronom que l'enseignant n'a pas encore vérifié n'est relié à personne : mieux vaut rien qu'une erreur.

Les histoires d'exemple (`assets/histoires/`) viennent du corpus public (`corpus/`), annotées par le pipeline Python sans LLM. Elles ont le format de `Story.to_dict()` (voir `backend/src/pictostory/models.py`), avec en plus un champ `title`.

Pas encore fait : lancer le pipeline sur la tablette (OCR, spaCy, modèle de langue), importer une photo d'histoire, et garder les pictogrammes hors connexion.

## Lancer

```
flutter pub get
flutter test
flutter run            # tablette Android branchée en USB, ou émulateur
flutter run -d chrome  # aperçu dans le navigateur (rien n'y est enregistré)
```
