# Ontologie

Elle sert à retirer les choix impossibles quand on relie un pronom : dans
« Le soleil revient et il fond », seul le bonhomme de neige peut fondre.

Deux fichiers, dans `backend/src/pictostory/data/` :

- `noms.tsv` : les catégories de ~42 000 noms français (personne, animal, aliment,
  objet, liquide, fondant…). Construit automatiquement par `tools/build_noms.py`
  depuis **WOLF** (WordNet Libre du Français, Benoît Sagot et Darja Fišer, INRIA),
  sous licence **CeCILL-C**, distribué par Open Multilingual Wordnet 1.4.
- `contraintes.tsv` : ce que chaque verbe ou adjectif courant accepte comme sujet,
  complément ou nom qualifié. Écrit une fois, à l'avance, par un grand modèle de
  langue, à partir des verbes et adjectifs les plus fréquents (fréquences :
  wordfreq). Une contrainte n'est écrite que si elle est sûre.

Le code est dans `backend/src/pictostory/ontology.py`.

Ce n'est pas encore le modèle OWL (Protégé) prévu dans `docs/architecture.md` :
c'est la partie utile tout de suite, sous une forme simple à lire sur la tablette.
