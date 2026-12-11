# App tablette (Flutter, Android)

Deux écrans pour chaque histoire :

- **Vérifier** (enseignant) : tout le texte est affiché, chaque pronom est souligné avec ce qu'il désigne et chaque mot porte son pictogramme ARASAAC. Les pronoms et pictogrammes dont l'application n'est pas sûre sont surlignés en orange. Pour un pictogramme, l'appui montre les autres images possibles. Un appui sur un pronom ouvre les choix (les personnages et les noms proposés par le pipeline, puis tous les personnages de l'histoire) ; un second appui enregistre le choix sur la tablette.
- **Lire** (enfant) : une phrase à la fois, en grand, avec le pictogramme au-dessus des mots et une couleur fixe par personnage. Un pronom ou un pictogramme douteux que l'enseignant n'a pas encore vérifié n'est pas montré : mieux vaut rien qu'une erreur.

Les histoires d'exemple (`assets/histoires/`) viennent du corpus public (`corpus/`), annotées par le pipeline Python sans LLM avec `tools/preparer_histoires_tablette.py`, qui télécharge aussi leurs pictogrammes dans `assets/pictos/` (licence CC BY-NC-SA, voir `assets/pictos/LICENCE.md`). Elles ont le format de `Story.to_dict()` (voir `backend/src/pictostory/models.py`), avec en plus un champ `title`.

**Nouvelle histoire** : l'enseignant prend les pages en photo ; l'appli lit le texte sans connexion (ML Kit), l'enseignant le relit et le corrige. Puis **Analyser** : le moteur Python du dossier `backend/` tourne dans l'appli (Chaquopy, Python 3.10, spaCy), sans connexion pour ARASAAC grâce à l'index `backend/src/pictostory/data/arasaac_fr.json.gz` (refait avec `tools/construire_index_arasaac.py`). Vient ensuite l'écran **Personnages** ; avec la liste de l'enseignant, l'analyse est refaite. Les images sont téléchargées une fois, puis gardées sur la tablette.

Pas encore fait : le modèle de langue (qwen2.5:3b) sur la tablette ; l'analyse y tourne avec les règles seules, comme pour les histoires d'exemple.

## Lancer

```
flutter pub get
flutter test
flutter run            # tablette Android branchée en USB, ou émulateur
flutter run -d chrome  # aperçu dans le navigateur (rien n'y est enregistré, pas de photo ni d'analyse)
flutter build apk --release --target-platform android-arm64   # appli à installer (≈ 195 Mo)
```

Pour compiler l'appli Android, il faut Python 3.10 sur l'ordinateur (`python3.10`, ou `py -3.10` sous Windows) : Chaquopy s'en sert pour préparer le moteur.
