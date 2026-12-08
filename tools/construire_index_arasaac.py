"""Construit l'index hors connexion des pictogrammes ARASAAC en français.

Télécharge la liste complète (https://api.arasaac.org/v1/pictograms/all/fr)
et n'en garde que ce que le moteur utilise : identifiant, mots-clés avec leur
type, thèmes. Le résultat (backend/src/pictostory/data/arasaac_fr.json.gz,
environ 1 Mo) part avec l'appli : la tablette trouve les pictogrammes sans
connexion. Licence des données : ARASAAC, CC BY-NC-SA.

Usage (avec internet, depuis la racine du dépôt) :
    python tools/construire_index_arasaac.py
"""

from __future__ import annotations

import gzip
import json
from pathlib import Path

import httpx

OUT = Path(__file__).resolve().parent.parent / "backend" / "src" / "pictostory" / "data" / "arasaac_fr.json.gz"


def main() -> None:
    items = httpx.get("https://api.arasaac.org/v1/pictograms/all/fr", timeout=120).json()
    index = [
        {
            "_id": it["_id"],
            "keywords": [{"keyword": k["keyword"], "type": k.get("type")} for k in it.get("keywords", []) if k.get("keyword")],
            "categories": it.get("categories") or [],
        }
        for it in sorted(items, key=lambda it: it["_id"])
        if it.get("keywords")
    ]
    with gzip.open(OUT, "wt", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, separators=(",", ":"))
    print(f"{len(index)} pictogrammes → {OUT} ({OUT.stat().st_size // 1024} Ko)")


if __name__ == "__main__":
    main()
