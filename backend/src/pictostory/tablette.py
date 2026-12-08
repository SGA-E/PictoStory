"""Point d'entrée du moteur dans l'appli Android (appelé depuis MainActivity.kt).

L'appli envoie le texte relu par l'enseignant et sa liste de personnages ;
on renvoie l'histoire annotée en JSON, au même format que les histoires
d'exemple (Story.to_dict()). ARASAAC est cherché dans l'index fourni avec
l'appli, sans connexion. Global Symbols (pour les mots qu'ARASAAC n'a pas)
demande une connexion ; ses réponses sont gardées dans le dossier de l'appli.
"""

from __future__ import annotations

import json
from pathlib import Path

from .annotate import annotate_story
from .pictograms import ChainedProvider, GlobalSymbolsProvider, OfflineArasaacProvider

_providers: dict[str, ChainedProvider] = {}


def _provider(app_dir: str) -> ChainedProvider:
    if app_dir not in _providers:
        cache = Path(app_dir) / "cache_pictos"
        _providers[app_dir] = ChainedProvider(
            [OfflineArasaacProvider(), GlobalSymbolsProvider(cache_dir=cache / "globalsymbols")]
        )
    return _providers[app_dir]


def analyser(texte: str, personnages, app_dir: str) -> str:
    """Texte → histoire annotée (JSON). `personnages` : « Flamme (il): dragon »..."""
    story = annotate_story(texte, _provider(app_dir), known_characters=[str(p) for p in personnages or []])
    return json.dumps(story.to_dict(), ensure_ascii=False)
