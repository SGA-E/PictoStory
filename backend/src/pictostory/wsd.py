"""Désambiguïsation lexicale : choisir le bon pictogramme selon le contexte.

`BaselineDisambiguator` prend le premier pictogramme proposé par la banque
(ARASAAC les classe déjà du plus courant au plus rare). `LLMDisambiguator`
pose au modèle local une question fermée : « dans cette phrase, quel
pictogramme correspond au sens du mot ? », avec les pictogrammes décrits par
leurs mots-clés et leurs thèmes. Il ne voit pas les images.
"""

from __future__ import annotations

from typing import Protocol

from .models import Pictogram

# En dessous de ce seuil, le mot est marqué « à valider » par l'enseignant.
CONFIDENCE_THRESHOLD = 0.7

# Au-delà, les pictogrammes ne sont pas montrés au modèle (l'enseignant les voit).
MAX_LLM_CANDIDATES = 8


class Disambiguator(Protocol):
    def choose(
        self, lemma: str, sentence: str, candidates: list[Pictogram], word: str | None = None
    ) -> tuple[Pictogram | None, float]:
        """Renvoie le pictogramme choisi et un score de confiance entre 0 et 1.

        `word` est le mot tel qu'il est écrit dans la phrase (« lance »).
        """
        ...


class BaselineDisambiguator:
    """Sans IA : prend le premier candidat et signale l'ambiguïté."""

    def choose(self, lemma, sentence, candidates, word=None):
        if not candidates:
            return None, 0.0
        if len(candidates) == 1:
            return candidates[0], 1.0
        # Plusieurs sens possibles : on ne sait pas trancher sans contexte.
        return candidates[0], 1.0 / len(candidates)


def describe(picto: Pictogram) -> str:
    """« ballon, montgolfière (aerial transport) » : ce que le modèle sait d'un pictogramme."""
    keywords: list[str] = []
    for k in picto.keywords:
        k = k.strip()
        if k and k.lower() not in (x.lower() for x in keywords):
            keywords.append(k)
    themes = [c for c in picto.categories if not c.startswith("core vocabulary") and c not in ("verb", "usual verbs")]
    text = ", ".join(keywords[:4]) or "?"
    return f"{text} ({', '.join(themes[:3])})" if themes else text


def _sense_key(picto: Pictogram) -> tuple[frozenset[str], frozenset[str]]:
    """Mêmes mots-clés (dans n'importe quel ordre, accents mis à part) et mêmes thèmes = même sens."""
    import unicodedata

    def plain(text: str) -> str:
        text = unicodedata.normalize("NFD", text.strip().lower())
        return "".join(c for c in text if unicodedata.category(c) != "Mn")

    return frozenset(plain(k) for k in picto.keywords if k.strip()), frozenset(picto.categories)


def group_candidates(candidates: list[Pictogram]) -> list[list[Pictogram]]:
    """Regroupe les pictogrammes de même sens : le modèle n'a pas à choisir entre eux."""
    groups: dict[tuple, list[Pictogram]] = {}
    for picto in candidates[:MAX_LLM_CANDIDATES]:
        groups.setdefault(_sense_key(picto), []).append(picto)
    return list(groups.values())


def build_wsd_prompt(sentence: str, word: str, groups: list[list[Pictogram]]) -> str:
    marked = " ".join(sentence.split())
    if word and word in marked:
        marked = marked.replace(word, f"[[{word}]]", 1)
    options = [describe(g[0]) for g in groups] + ["aucun ne convient"]
    choices = "\n".join(f"{n}. {o}" for n, o in enumerate(options, start=1))
    return (
        f"Phrase :\n{marked}\n\n"
        f"Quel pictogramme montre le sens de [[{word}]] dans cette phrase ?\n{choices}\n\n"
        'Réponds en JSON : {"choix": <numéro>}'
    )


class LLMDisambiguator:
    """Le modèle local choisit parmi les sens possibles.

    Confiance : 1 si un seul sens est possible ; 0,9 si le modèle choisit le
    même sens qu'ARASAAC en premier (deux avis d'accord) ; 0,5 sinon (à
    vérifier) ; 0 si le modèle dit qu'aucun ne convient.
    """

    def __init__(self, llm):
        self.llm = llm
        self.calls = 0

    def choose(self, lemma, sentence, candidates, word=None):
        if not candidates:
            return None, 0.0
        groups = group_candidates(candidates)
        if len(groups) == 1 and len(candidates) <= MAX_LLM_CANDIDATES:
            return candidates[0], 1.0
        self.calls += 1
        answer = self.llm.choose(build_wsd_prompt(sentence, word or lemma, groups), len(groups) + 1)
        if answer is None:
            return candidates[0], 1.0 / len(candidates)
        if answer == len(groups) + 1:
            return candidates[0], 0.0
        chosen = groups[answer - 1]
        agree = candidates[0] in chosen
        return chosen[0], 0.9 if agree else 0.5
