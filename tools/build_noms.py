"""Construit backend/src/pictostory/data/noms.tsv : la ou les catégories de chaque nom français.

Source : WOLF (WordNet Libre du Français, B. Sagot et D. Fišer, licence CeCILL-C),
distribué avec Open Multilingual Wordnet 1.4, relié au WordNet anglais 3.0.
Chaque nom reçoit les catégories de ses sens courants : un sens est gardé s'il est
l'un des deux premiers sens d'au moins un de ses mots anglais (WordNet classe les
sens du plus fréquent au plus rare). « étoile » garde astre et personne (une
vedette), mais « ballon » perd le sens rare « personne ». L'ontologie ne doit
retirer que les choix impossibles, donc on reste large.

Usage (une seule fois, avec internet) :
    pip install nltk && python -m nltk.downloader wordnet omw-1.4
    python tools/build_noms.py ~/nltk_data/corpora/omw-1.4/fra/wn-data-fra.tab backend/src/pictostory/data/noms.tsv
"""

import collections
import sys

from nltk.corpus import wordnet as wn

# Catégorie → synsets WordNet dont elle regroupe tous les descendants.
CATEGORIES = {
    "PERSONNE": ["person.n.01"],
    "ANIMAL": ["animal.n.01"],
    "VEGETAL": ["plant.n.02", "flower.n.01", "seed.n.01"],
    "ALIMENT": ["food.n.01", "food.n.02", "edible_fruit.n.01", "vegetable.n.01", "baked_goods.n.01"],
    "BOISSON": ["beverage.n.01"],
    "LIQUIDE": ["liquid.n.01", "liquid.n.03", "body_of_water.n.01", "water.n.01", "water.n.06"],
    "FONDANT": ["snow.n.02", "ice.n.01", "snowman.n.01", "butter.n.01", "chocolate.n.02", "wax.n.01", "candle.n.01"],
    "OBJET": ["artifact.n.01"],
    "LIEU": ["location.n.01", "geological_formation.n.01", "land.n.04"],
    "ASTRE": ["celestial_body.n.01"],
    "FEU": ["fire.n.01", "fire.n.03", "flame.n.01"],
    "CORPS": ["body_part.n.01"],
    "MATIERE": ["substance.n.01", "material.n.01", "rock.n.01"],
    "METEO": ["weather.n.01", "atmospheric_phenomenon.n.01", "precipitation.n.03", "wind.n.01", "light.n.01"],
    "ABSTRAIT": ["abstraction.n.06", "psychological_feature.n.01", "event.n.01", "act.n.02"],
}


def main(tab_path: str, out_path: str) -> None:
    roots = {cat: {wn.synset(s) for s in names} for cat, names in CATEGORIES.items()}
    cache: dict = {}

    def categories(synset) -> set[str]:
        if synset not in cache:
            ancestors = {h for path in synset.hypernym_paths() for h in path}
            cache[synset] = {cat for cat, rs in roots.items() if ancestors & rs}
        return cache[synset]

    def is_common_sense(synset) -> bool:
        return any(synset in wn.synsets(lemma.name(), "n")[:2] for lemma in synset.lemmas())

    by_word: dict[str, set[str]] = collections.defaultdict(set)
    for line in open(tab_path, encoding="utf-8"):
        if line.startswith("#"):
            continue
        sid, kind, word = line.rstrip("\n").split("\t")
        if kind != "fra:lemma" or not sid.endswith("-n"):
            continue
        word = word.lower().replace("_", " ")
        if not word[:1].isalpha():
            continue
        synset = wn.synset_from_pos_and_offset("n", int(sid[:-2]))
        if is_common_sense(synset):
            by_word[word] |= categories(synset)

    with open(out_path, "w", encoding="utf-8") as out:
        out.write("# Catégories des noms. Source : WOLF (Sagot et Fišer, CeCILL-C) via OMW 1.4.\n")
        for word in sorted(by_word):
            if by_word[word]:
                out.write(f"{word}\t{'|'.join(sorted(by_word[word]))}\n")
    print(f"{sum(1 for w in by_word if by_word[w])} noms écrits dans {out_path}")


if __name__ == "__main__":
    main(*sys.argv[1:3])
