"""Expressions de plusieurs mots qui ont leur propre pictogramme.

« Il a peur » ne se dessine pas avec « avoir » (posséder) puis « peur » :
ARASAAC a un pictogramme « avoir peur ». De même « poser une question »,
« prendre une douche ». Et un verbe pronominal (« il s'appelle ») a parfois
un pictogramme différent du verbe seul (« appeler » = crier).

Rien n'est écrit à la main : on demande simplement à la banque d'images si
l'expression formée par le verbe et son complément existe telle quelle.
"""

from __future__ import annotations

from dataclasses import dataclass, field

from spacy.tokens import Doc, Token

from .models import Pictogram
from .pictograms import PictogramProvider, search_phrase

REFLEXIVE = {"se", "s'", "s’"}


@dataclass
class Locutions:
    # Mot qui porte le pictogramme de l'expression → ses pictogrammes.
    pictos: dict[int, list[Pictogram]] = field(default_factory=dict)
    # Mots dont le sens est déjà dans le pictogramme de l'expression.
    absorbed: set[int] = field(default_factory=set)


def _verb_noun_pairs(doc: Doc) -> list[tuple[Token, Token]]:
    """Couples (verbe, nom complément) : « pose … question », « a peur »."""
    pairs = []
    for tok in doc:
        if tok.pos_ not in {"VERB", "AUX"}:
            continue
        for child in tok.children:
            if child.dep_ == "obj" and child.pos_ == "NOUN":
                pairs.append((tok, child))
        # « L'agneau a peur » : spaCy fait parfois de « peur » la tête et de « a » un auxiliaire.
        if tok.dep_.startswith("aux") and tok.head.pos_ == "NOUN":
            pairs.append((tok, tok.head))
    return pairs


def _phrases(verb: Token, noun: Token) -> list[str]:
    lemma = verb.lemma_.lower()
    noun_lemma = noun.lemma_.lower()
    det = next((c.text.lower() for c in noun.children if c.dep_ == "det"), None)
    phrases = [f"{lemma} {noun_lemma}"]
    if det:
        phrases.append(f"{lemma} {det} {noun_lemma}")
    return phrases


def _reflexive_form(verb: Token) -> str | None:
    if not any(c.text.lower() in REFLEXIVE and c.dep_.startswith(("expl", "obj")) for c in verb.children):
        return None
    lemma = verb.lemma_.lower()
    return ("s'" if lemma[:1] in "aeiouyéèêh" else "se ") + lemma


def _same(a: str, b: str) -> bool:
    return a.strip().lower().replace("’", "'") == b.strip().lower().replace("’", "'")


def find_locutions(doc: Doc, provider: PictogramProvider) -> Locutions:
    found = Locutions()
    for verb, noun in _verb_noun_pairs(doc):
        if verb.i in found.absorbed or noun.i in found.pictos:
            continue
        for phrase in _phrases(verb, noun):
            # ARASAAC seulement : ses images de « lire » et « histoire » valent
            # mieux qu'une image d'expression dans un autre style.
            pictos = [p for p in search_phrase(provider, phrase) if p.source == "arasaac"]
            if pictos:
                # Le pictogramme va sur le nom (« peur », « question ») : c'est le
                # mot qui porte le sens ; le verbe n'a plus d'image à lui.
                found.pictos[noun.i] = pictos
                found.absorbed.add(verb.i)
                break
    for verb in doc:
        if verb.pos_ != "VERB" or verb.i in found.absorbed or verb.i in found.pictos:
            continue
        form = _reflexive_form(verb)
        if form:
            # Seulement si c'est le sens principal de l'image : « s'arrêter »
            # n'est qu'un mot-clé secondaire d'un pictogramme « skier ».
            pictos = [
                p for p in search_phrase(provider, form)
                if p.source == "arasaac" and p.keywords and _same(p.keywords[0], form)
            ]
            if pictos:
                found.pictos[verb.i] = pictos
    return found
