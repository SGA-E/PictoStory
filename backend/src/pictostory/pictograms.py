"""Accès aux pictogrammes.

`ArasaacProvider` interroge l'API publique d'ARASAAC (https://arasaac.org,
licence CC BY-NC-SA) et met les réponses en cache sur disque pour pouvoir
travailler ensuite sans connexion. Quand ARASAAC n'a rien pour un mot,
`GlobalSymbolsProvider` cherche dans d'autres banques libres via Global
Symbols (https://globalsymbols.com) : Mulberry, Sclera... `default_provider()`
enchaîne les deux. `InMemoryProvider` sert aux tests et aux pictogrammes
ajoutés à la main.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Protocol

import httpx

from .models import Pictogram

ARASAAC_API = "https://api.arasaac.org/v1"
GLOBAL_SYMBOLS_API = "https://globalsymbols.com/api/v1"


class PictogramProvider(Protocol):
    def search(self, lemma: str, pos: str | None = None) -> list[Pictogram]:
        """Renvoie les pictogrammes dont un mot-clé correspond au lemme.

        `pos` est la catégorie du mot selon spaCy (NOUN, VERB, ADJ...) ; elle
        sert à écarter les pictogrammes d'une autre catégorie.
        """
        ...

    # Facultatif : `search_phrase(phrase)` renvoie les pictogrammes dont un
    # mot-clé est exactement cette expression (« avoir peur »). Voir `search_phrase`.


def search_phrase(provider: PictogramProvider, phrase: str) -> list[Pictogram]:
    """Pictogrammes d'une expression entière, si la banque sait en chercher."""
    method = getattr(provider, "search_phrase", None)
    return method(phrase) if method else []


def _same_text(a: str, b: str) -> bool:
    return _normalize(a) == _normalize(b)


def _keyword_rank(picto: Pictogram, word: str) -> int:
    """Place du mot parmi les mots-clés : 0 si c'est le sens principal de l'image.

    « lire » : l'image « lire » passe devant « raconter, lire, dire ».
    """
    return next((i for i, k in enumerate(picto.keywords) if _same_text(k, word)), len(picto.keywords))


# Types de mots-clés d'ARASAAC : 1 nom propre, 2 nom commun, 3 verbe,
# 4 adjectif ou adverbe, 5 contenu social, 6 divers.
ARASAAC_TYPES = {"PROPN": {1, 2}, "NOUN": {2}, "VERB": {3}, "ADJ": {4}, "ADV": {4}}


def filter_by_pos(items: list[dict], lemma: str, pos: str | None) -> list[dict]:
    """Garde les pictogrammes dont le mot-clé égal au lemme a la bonne catégorie.

    « haut » adjectif : on garde « grand, élevé », pas le vêtement (« haut, top »).
    « neuf » adjectif : on écarte le chiffre 9. Si le filtre ne laisse rien, on
    garde la liste d'origine : mieux vaut un choix à vérifier que pas de choix.
    """
    wanted = ARASAAC_TYPES.get(pos or "")
    if not wanted:
        return items
    low = lemma.lower()
    kept = []
    for item in items:
        keywords = item.get("keywords", [])
        if pos != "NUM" and any(k.get("keyword", "").strip().isdigit() for k in keywords):
            continue
        types = {k.get("type") for k in keywords if k.get("keyword", "").lower() == low}
        if not types or types & wanted:
            kept.append(item)
    return kept or items


def lemma_variants(lemma: str, pos: str | None) -> list[str]:
    """Autres formes à essayer quand un mot n'a pas de pictogramme.

    Verbe : la forme pronominale (« enfuir » → « s'enfuir »).
    Nom ou adjectif : le masculin, car spaCy laisse parfois le féminin
    (« gentille » → « gentil », « dorée » → « doré »).
    """
    low = lemma.lower()
    if pos == "VERB":
        prefix = "s'" if low[:1] in "aeiouyéèêh" else "se "
        return [prefix + low]
    variants = []
    for end, repl in (("lle", "l"), ("nne", "n"), ("ée", "é"), ("euse", "eux"), ("ive", "if"), ("ère", "er"), ("e", "")):
        if low.endswith(end) and len(low) > len(end) + 2:
            variants.append(low[: -len(end)] + repl)
            break
    return variants


class InMemoryProvider:
    def __init__(self, index: dict[str, list[Pictogram]] | None = None):
        self.index = {k.lower(): v for k, v in (index or {}).items()}

    def search(self, lemma: str, pos: str | None = None) -> list[Pictogram]:
        return list(self.index.get(lemma.lower(), []))

    def search_phrase(self, phrase: str) -> list[Pictogram]:
        return list(self.index.get(phrase.lower(), [])) if " " in phrase or "'" in phrase else []


class ArasaacProvider:
    def __init__(self, lang: str = "fr", cache_dir: Path | None = None, timeout: float = 10.0):
        self.lang = lang
        self.cache_dir = cache_dir or Path.home() / ".cache" / "pictostory" / "arasaac"
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        self.client = httpx.Client(timeout=timeout)

    def _cache_path(self, lemma: str) -> Path:
        safe = "".join(c if c.isalnum() else "_" for c in lemma.lower())
        return self.cache_dir / f"{self.lang}_{safe}.json"

    def _fetch(self, lemma: str) -> list[dict]:
        path = self._cache_path(lemma)
        if path.exists():
            return json.loads(path.read_text(encoding="utf-8"))
        url = f"{ARASAAC_API}/pictograms/{self.lang}/bestsearch/{lemma}"
        try:
            response = self.client.get(url)
        except httpx.HTTPError:
            return []  # hors ligne : pas de picto, et rien en cache pour réessayer plus tard
        if response.status_code == 404:
            data = []  # aucun picto pour ce mot : on le retient
        elif response.status_code == 200:
            data = response.json()
        else:
            return []
        path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        return data

    def _search_one(self, lemma: str, pos: str | None) -> list[Pictogram]:
        pictos = [
            Pictogram(
                id=item["_id"],
                keywords=[k.get("keyword", "") for k in item.get("keywords", [])],
                categories=list(item.get("categories") or []),
            )
            for item in filter_by_pos(self._fetch(lemma), lemma, pos)
        ]
        return sorted(pictos, key=lambda p: _keyword_rank(p, lemma))

    def search_phrase(self, phrase: str) -> list[Pictogram]:
        """Pictogrammes dont un mot-clé est exactement l'expression (« avoir peur »).

        Ceux où l'expression vient en premier mot-clé passent devant : pour
        « avoir peur », « avoir peur, être effrayé » avant « peur de la guerre ».
        """
        found = []
        for item in self._fetch(phrase):
            keywords = [k.get("keyword", "") for k in item.get("keywords", [])]
            rank = next((i for i, k in enumerate(keywords) if _same_text(k, phrase)), None)
            if rank is not None:
                found.append((rank, Pictogram(id=item["_id"], keywords=keywords, categories=list(item.get("categories") or []))))
        return [p for _, p in sorted(found, key=lambda x: x[0])]

    def search(self, lemma: str, pos: str | None = None) -> list[Pictogram]:
        for form in [lemma, *lemma_variants(lemma, pos)]:
            found = self._search_one(form, pos)
            if found:
                return found
        return []


class OfflineArasaacProvider(ArasaacProvider):
    """ARASAAC sans connexion : cherche dans l'index fourni avec l'appli.

    L'index (data/arasaac_fr.json.gz, fait par tools/construire_index_arasaac.py)
    contient les mots-clés de tous les pictogrammes. On garde ceux dont un
    mot-clé est exactement le mot cherché : c'est presque toujours ce que
    renvoie la recherche du site d'ARASAAC.
    """

    def __init__(self, index_path: Path | None = None):
        import gzip
        from importlib import resources

        path = index_path or resources.files("pictostory") / "data" / "arasaac_fr.json.gz"
        with gzip.open(path, "rt", encoding="utf-8") as f:
            items = json.load(f)
        self._index: dict[str, list[dict]] = {}
        for item in items:
            for k in item.get("keywords", []):
                key = _normalize(k.get("keyword", ""))
                bucket = self._index.setdefault(key, [])
                if not bucket or bucket[-1] is not item:
                    bucket.append(item)

    def _fetch(self, lemma: str) -> list[dict]:
        return list(self._index.get(_normalize(lemma), []))


def _normalize(text: str) -> str:
    return " ".join(text.lower().replace("’", "'").split())


# Banques de Global Symbols retenues en secours, de la plus proche du style
# d'ARASAAC à la plus éloignée. ARASAAC (17) est déjà interrogé directement ;
# les Blissymbolics (16) sont des symboles abstraits, peu lisibles par un enfant.
GLOBAL_SYMBOLS_SETS = {
    13: "Mulberry Symbols",
    205: "Mulberry Additional Symbols",
    86: "Mulberry Plus Collection",
    81: "Sclera Symbols",
    14: "Jellow",
    15: "Tawasol",
    120: "AAC Image Library",
}
GLOBAL_SYMBOLS_POS = {"NOUN": "noun", "PROPN": "noun", "VERB": "verb", "ADJ": "adjective", "ADV": "adverb"}


class GlobalSymbolsProvider:
    """Banque de secours : d'autres jeux de pictogrammes libres, via Global Symbols.

    On ne garde qu'un pictogramme dont l'étiquette est exactement le mot
    cherché (« soir » oui, « soir du sabbat » non), et seulement dans les
    banques de GLOBAL_SYMBOLS_SETS.
    """

    def __init__(self, cache_dir: Path | None = None, timeout: float = 10.0):
        self.cache_dir = cache_dir or Path.home() / ".cache" / "pictostory" / "globalsymbols"
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        self.client = httpx.Client(timeout=timeout)

    def _fetch(self, query: str) -> list[dict]:
        safe = "".join(c if c.isalnum() else "_" for c in query.lower())
        path = self.cache_dir / f"fra_{safe}.json"
        if path.exists():
            return json.loads(path.read_text(encoding="utf-8"))
        params = {"query": query, "language": "fra", "language_iso_format": "639-3", "limit": 50}
        try:
            response = self.client.get(f"{GLOBAL_SYMBOLS_API}/labels/search", params=params)
        except httpx.HTTPError:
            return []
        if response.status_code != 200:
            return []
        data = response.json()
        path.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        return data

    def search_phrase(self, phrase: str) -> list[Pictogram]:
        return self._search_forms(phrase, {phrase.lower().replace("’", "'")}, None)

    def search(self, lemma: str, pos: str | None = None) -> list[Pictogram]:
        forms = {f.lower() for f in [lemma, *lemma_variants(lemma, pos)]}
        return self._search_forms(lemma, forms, pos)

    def _search_forms(self, lemma: str, forms: set[str], pos: str | None) -> list[Pictogram]:
        wanted_pos = GLOBAL_SYMBOLS_POS.get(pos or "")
        found: list[tuple[int, Pictogram]] = []
        seen = set()
        for label in self._fetch(lemma):
            picto = label.get("picto") or {}
            set_id = picto.get("symbolset_id")
            if set_id not in GLOBAL_SYMBOLS_SETS or picto.get("id") in seen:
                continue
            parts = [p.strip().lower() for p in (label.get("text") or "").split(",")]
            if not forms & set(parts):
                continue
            if wanted_pos and picto.get("part_of_speech") not in (wanted_pos, None, ""):
                continue
            seen.add(picto.get("id"))
            rank = list(GLOBAL_SYMBOLS_SETS).index(set_id)
            found.append(
                (
                    rank,
                    Pictogram(
                        id=picto["id"],
                        keywords=[p for p in parts if p],
                        source="globalsymbols",
                        url=picto.get("image_url", ""),
                        credit=GLOBAL_SYMBOLS_SETS[set_id],
                    ),
                )
            )
        return [p for _, p in sorted(found, key=lambda x: x[0])]


class ChainedProvider:
    """Interroge les banques dans l'ordre et s'arrête à la première qui trouve."""

    def __init__(self, providers: list[PictogramProvider]):
        self.providers = providers

    def search(self, lemma: str, pos: str | None = None) -> list[Pictogram]:
        for provider in self.providers:
            found = provider.search(lemma, pos)
            if found:
                return found
        return []

    def search_phrase(self, phrase: str) -> list[Pictogram]:
        for provider in self.providers:
            found = search_phrase(provider, phrase)
            if found:
                return found
        return []


def default_provider() -> ChainedProvider:
    """ARASAAC d'abord ; les autres banques seulement pour les mots qu'il n'a pas."""
    return ChainedProvider([ArasaacProvider(), GlobalSymbolsProvider()])
