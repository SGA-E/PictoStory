"""Ontologie : ce qu'est chaque nom, et ce que chaque verbe ou adjectif accepte.

Elle sert à retirer les choix impossibles avant de relier un pronom :
dans « Le soleil revient et il fond », « fondre » demande quelque chose qui peut
fondre ; le soleil et Paul sont retirés, il reste le bonhomme de neige.

- `data/noms.tsv` : catégories de ~43 000 noms, construites automatiquement depuis
  WOLF (voir tools/build_noms.py).
- `data/contraintes.tsv` : pour chaque verbe ou adjectif courant, les catégories
  acceptées comme sujet (S), complément d'objet direct (O) ou nom qualifié (N).
  Générées une fois, à l'avance, par un grand modèle de langue.

L'ontologie ne retire un choix que si on est sûr : un nom inconnu, ou un verbe
sans contrainte, laisse tous les choix possibles.
"""

from __future__ import annotations

from functools import lru_cache
from importlib import resources

from spacy.tokens import Token

from .models import Character

CATEGORIES = {
    "PERSONNE", "ANIMAL", "VEGETAL", "ALIMENT", "BOISSON", "LIQUIDE", "FONDANT", "OBJET",
    "LIEU", "ASTRE", "FEU", "CORPS", "MATIERE", "METEO", "ABSTRAIT",
}
GROUPS = {
    "ANIME": {"PERSONNE", "ANIMAL"},
    "VIVANT": {"PERSONNE", "ANIMAL", "VEGETAL"},
    "CONCRET": CATEGORIES - {"ABSTRAIT"},
    "INANIME": CATEGORIES - {"PERSONNE", "ANIMAL", "ABSTRAIT"},
    "TOUT": set(CATEGORIES),
}
ROLES = {"S", "O", "N"}


def expand(spec: str) -> frozenset[str]:
    """« ANIME|ALIMENT » → {PERSONNE, ANIMAL, ALIMENT}."""
    out: set[str] = set()
    for part in spec.split("|"):
        part = part.strip().upper()
        if part in GROUPS:
            out |= GROUPS[part]
        elif part in CATEGORIES:
            out.add(part)
        else:
            raise ValueError(f"catégorie inconnue : {part}")
    return frozenset(out)


def _read(name: str):
    text = resources.files("pictostory").joinpath("data", name).read_text(encoding="utf-8")
    for line in text.splitlines():
        if line.strip() and not line.startswith("#"):
            yield line.split("\t")


@lru_cache(maxsize=1)
def nouns() -> dict[str, frozenset[str]]:
    return {word: frozenset(spec.split("|")) for word, spec in _read("noms.tsv")}


@lru_cache(maxsize=1)
def constraints() -> dict[tuple[str, str], frozenset[str]]:
    table = {}
    for fields in _read("contraintes.tsv"):
        lemma, role, spec = fields[:3]
        if role not in ROLES:
            raise ValueError(f"rôle inconnu pour {lemma} : {role}")
        table[(lemma, role)] = expand(spec)
    return table


def noun_categories(tok: Token, lemma: str | None = None) -> frozenset[str] | None:
    """Catégories d'un nom du texte, ou None s'il est inconnu.

    Essaie d'abord le nom composé (« bonhomme de neige »), puis le lemme.
    """
    table = nouns()
    if lemma and lemma in table:
        return table[lemma]  # nom composé recollé : « cerf-volant »
    doc = tok.doc
    if tok.i + 2 < len(doc) and doc[tok.i + 1].lower_ in {"de", "d'"}:
        compound = f"{tok.lemma_.lower()} {doc[tok.i + 1].lower_} {doc[tok.i + 2].lemma_.lower()}".replace("d' ", "d'")
        if compound in table:
            return table[compound]
    return table.get(tok.lemma_.lower()) or table.get(tok.lower_)


def character_categories(character: Character, mentions: list[Token]) -> frozenset[str]:
    """Un personnage est une personne, et un animal si l'un de ses noms le dit (« le renard »).

    On ne garde pas les autres catégories de ses noms : WOLF range parfois « maman »
    parmi les végétaux, ce qui laisserait croire qu'on peut la manger. Et un
    personnage d'histoire peut parler et penser, même si c'est une théière.
    """
    table = nouns()
    found: set[str] = set()
    for alias in character.aliases:
        found |= table.get(alias.lower(), frozenset())
    for tok in mentions:
        if tok.pos_ == "NOUN":
            found |= noun_categories(tok) or frozenset()
    name = character.name.lower()
    words = name.split()
    if words and words[0] in {"le", "la", "les", "l'"}:
        name = " ".join(words[1:])
    if not any(w[:1].isupper() for w in character.name.split()):
        found |= table.get(name, frozenset())
    return frozenset({"PERSONNE"} | (found & {"ANIMAL"}))


def characters_categories(doc, characters: list[Character], token_to_char: dict[int, str]) -> dict[str, frozenset[str]]:
    mentions: dict[str, list[Token]] = {c.id: [] for c in characters}
    for i, cid in token_to_char.items():
        mentions.setdefault(cid, []).append(doc[i])
    return {c.id: character_categories(c, mentions[c.id]) for c in characters}


def _first_verb_after(tok: Token) -> Token | None:
    for t in tok.doc[tok.i + 1 : tok.sent.end]:
        if t.pos_ in {"VERB", "AUX"}:
            return t
        if t.pos_ not in {"PRON", "ADV", "PART"} and t.lower_ not in {"ne", "n'", "y", "en"}:
            return None
    return None


def requirement(pronoun: Token) -> frozenset[str] | None:
    """Ce que le contexte du pronom exige de ce qu'il désigne, ou None si rien de sûr."""
    table = constraints()
    word = pronoun.lower_
    if word in {"le", "la", "l'", "les"}:
        verb = _first_verb_after(pronoun)
        return table.get((verb.lemma_.lower(), "O")) if verb is not None else None
    # spaCy étiquette parfois « il » comme explétif (« et il fond ») : on le traite en sujet.
    if word not in {"il", "elle", "ils", "elles"} or not (pronoun.dep_.startswith("nsubj") or pronoun.dep_ == "expl:subj"):
        return None
    if pronoun.dep_ == "nsubj:pass":
        return None
    head = pronoun.head
    if head.pos_ == "ADJ":
        return table.get((head.lemma_.lower(), "N"))
    if head.pos_ in {"VERB", "AUX"}:
        lemma = head.lemma_.lower()
        obj = next((c for c in head.children if c.dep_ == "obj" and c.pos_ == "NOUN"), None)
        if obj is not None and (f"{lemma} {obj.lemma_.lower()}", "S") in table:
            return table[(f"{lemma} {obj.lemma_.lower()}", "S")]  # « avoir peur »
        return table.get((lemma, "S"))
    return None


def possible(categories: frozenset[str] | None, required: frozenset[str] | None) -> bool:
    """Faux seulement si on est sûr que c'est impossible."""
    if categories is None or required is None:
        return True
    return bool(categories & required)
