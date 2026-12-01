# Corpus d'évaluation des reprises

20 courtes histoires originales, écrites pour PictoStory (aucun texte tiré d'un manuel), avec 67 reprises annotées à la main. Elles servent à mesurer la fiabilité avant toute publication.

Chaque histoire a deux fichiers : `nom.txt` (le texte) et `nom.json` (personnages et réponses attendues, format décrit dans `backend/src/pictostory/evaluate.py`).

Cas couverts :

- pronoms sujets et compléments (il, elle, le, la, l', les, lui, leur) ;
- pronoms qui renvoient à une chose (« Elle est délicieuse » → la tarte) ;
- deux personnages de même genre (Hugo et Sami, Jade et Chloé) ;
- « je » dans un dialogue ;
- « il » impersonnel (il pleut, il faut) et « on » générique ;
- personnages désignés par d'autres noms (Bruno l'ours, Mamie Rose la grand-mère).

Lancement depuis `backend/` :

```bash
python -m pictostory.evaluate ../corpus                          # règles seules
python -m pictostory.evaluate ../corpus --llm qwen2.5:3b --llm-cpu
```

Quelques cas restent discutables (« Il pleure un peu » après que Sami aide Hugo) : l'annotation suit la lecture la plus naturelle pour un enfant.
