"""Prépare les histoires d'exemple de l'appli tablette, avec leurs pictogrammes.

Pour chaque histoire : annotation par le pipeline (pictogrammes ARASAAC, ou
d'une banque de secours via Global Symbols quand ARASAAC n'a rien ; pronoms reliés), écriture du JSON dans mobile/assets/histoires/, puis
téléchargement des images (pictogramme choisi et autres choix proposés à
l'enseignant) dans mobile/assets/pictos/, pour que l'appli marche sans connexion.

Usage (avec internet, depuis la racine du dépôt) :
    python tools/preparer_histoires_tablette.py corpus/07_deux_garcons.txt:"Hugo et Sami au parc" ...
    python tools/preparer_histoires_tablette.py --llm qwen2.5:3b --llm-cpu corpus/...

Les images SVG (certaines banques de secours) sont converties en PNG avec cairosvg.
Licences des pictogrammes : voir mobile/assets/pictos/LICENCE.md.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import httpx

from pictostory.annotate import annotate_story
from pictostory.pictograms import default_provider

ROOT = Path(__file__).resolve().parent.parent
STORIES = ROOT / "mobile" / "assets" / "histoires"
PICTOS = ROOT / "mobile" / "assets" / "pictos"
MAX_CANDIDATES = 6  # choix montrés à l'enseignant pour un mot douteux
IMAGE_URL = "https://static.arasaac.org/pictograms/{id}/{id}_300.png"


def asset_name(picto: dict) -> str:
    """Nom du fichier dans l'appli : « 2269.png » pour ARASAAC, « globalsymbols_12712.png » sinon."""
    if picto["source"] == "arasaac":
        return f"{picto['id']}.png"
    return f"{picto['source']}_{picto['id']}.png"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("histoires", nargs="+", help='fichier.txt:"Titre"')
    parser.add_argument("--llm", metavar="MODELE", help="modèle Ollama pour les pronoms difficiles")
    parser.add_argument("--llm-cpu", action="store_true")
    args = parser.parse_args()

    llm = None
    if args.llm:
        from pictostory.coref_llm import OllamaLLM

        llm = OllamaLLM(args.llm, cpu_only=args.llm_cpu)

    STORIES.mkdir(parents=True, exist_ok=True)
    PICTOS.mkdir(parents=True, exist_ok=True)
    index_path = STORIES / "index.json"
    index = json.loads(index_path.read_text(encoding="utf-8")) if index_path.exists() else []
    provider = default_provider()
    client = httpx.Client(timeout=20)
    needed: dict[str, dict] = {}  # nom du fichier → pictogramme

    for spec in args.histoires:
        path, _, title = spec.partition(":")
        path = Path(path)
        story = annotate_story(path.read_text(encoding="utf-8"), provider, llm=llm)
        data = story.to_dict()
        data["title"] = title or path.stem
        for sentence in data["sentences"]:
            for token in sentence["tokens"]:
                if token["character_id"]:
                    # Un personnage a sa pastille de couleur : pas de pictogramme.
                    token["pictogram"], token["candidates"], token["to_validate"] = None, [], False
                    continue
                token["candidates"] = token["candidates"][:MAX_CANDIDATES]
                for picto in [token["pictogram"], *token["candidates"]]:
                    if picto:
                        needed[asset_name(picto)] = picto
        story_id = path.stem
        (STORIES / f"{story_id}.json").write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
        index = [e for e in index if e["id"] != story_id] + [{"id": story_id, "title": data["title"]}]
        print(f"{story_id} : {data['title']}")

    index_path.write_text(json.dumps(index, ensure_ascii=False, indent=1), encoding="utf-8")

    for name, picto in sorted(needed.items()):
        target = PICTOS / name
        if target.exists():
            continue
        url = IMAGE_URL.format(id=picto["id"]) if picto["source"] == "arasaac" else picto["url"]
        response = client.get(url)
        if response.status_code == 404 and picto["source"] == "arasaac":
            # Quelques pictogrammes n'existent qu'en 500 px.
            response = client.get(url.replace("_300.png", "_500.png"))
        response.raise_for_status()
        content = response.content
        if url.lower().endswith(".svg"):
            import cairosvg

            content = cairosvg.svg2png(bytestring=content, output_width=300, output_height=300)
        target.write_bytes(content)
    print(f"{len(needed)} pictogrammes dans {PICTOS.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
