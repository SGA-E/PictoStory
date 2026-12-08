"""Évaluation du choix des pictogrammes sur un corpus annoté à la main.

Le corpus contient `pictos_reference.json` : pour chaque histoire, les mots
qui ont plusieurs pictogrammes possibles et les pictogrammes acceptables
(« arasaac:2269 »), choisis en regardant les images. Une liste vide veut dire
qu'aucun pictogramme proposé ne convient (mot mal analysé, verbe support
comme « a peur », nom de personnage...).

Lancement : `python -m pictostory.evaluate_pictos corpus [--llm qwen2.5:3b --llm-cpu]`
"""

from __future__ import annotations

import argparse
import json
import logging
from pathlib import Path

from .annotate import annotate_story
from .pictograms import PictogramProvider, default_provider
from .wsd import BaselineDisambiguator, LLMDisambiguator


def evaluate_corpus(corpus: Path, provider: PictogramProvider, disambiguator) -> list[dict]:
    reference = json.loads((corpus / "pictos_reference.json").read_text(encoding="utf-8"))
    results = []
    for story_id, rows in reference.items():
        text = (corpus / f"{story_id}.txt").read_text(encoding="utf-8")
        story = annotate_story(text, provider, disambiguator=disambiguator)
        for row in rows:
            token = story.sentences[row["phrase"]].tokens[row["mot"]]
            if token.text != row["texte"]:
                raise ValueError(f"{story_id} : « {row['texte']} » attendu, « {token.text} » trouvé")
            got = f"{token.pictogram.source}:{token.pictogram.id}" if token.pictogram else None
            results.append(
                {
                    "histoire": story_id,
                    "texte": row["texte"],
                    "bons": row["bons"],
                    "obtenu": got,
                    # Liste vide : aucune image ne convient, donc n'en montrer aucune est juste.
                    "correct": got in row["bons"] or (not row["bons"] and got is None),
                    "sur": not token.to_validate,
                }
            )
    return results


def summary(results: list[dict]) -> str:
    with_answer = [r for r in results if r["bons"]]
    correct = sum(r["correct"] for r in with_answer)
    without = [r for r in results if not r["bons"]]
    without_shown = [r for r in without if r["obtenu"] is not None]
    sure = [r for r in results if r["sur"]]
    sure_wrong = [r for r in sure if not r["correct"]]
    lines = [
        f"Bon pictogramme choisi : {correct}/{len(with_answer)} ({100 * correct // max(1, len(with_answer))} %)",
        f"À vérifier par l'enseignant : {len(results) - len(sure)}/{len(results)}",
        f"Erreurs parmi les pictogrammes « sûrs » : {len(sure_wrong)}/{len(sure)}",
        (
            f"Mots sans bon pictogramme : {len(without)}, dont {len(without) - len(without_shown)} laissés sans image"
            f" et {sum(not r['sur'] for r in without_shown)} montrés à vérifier"
        ),
    ]
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description="Évaluer le choix des pictogrammes.")
    parser.add_argument("corpus", type=Path)
    parser.add_argument("--llm", metavar="MODELE", help="modèle Ollama, ex. qwen2.5:3b")
    parser.add_argument("--llm-cpu", action="store_true", help="forcer Ollama à calculer sur le processeur")
    parser.add_argument("--details", action="store_true", help="afficher chaque erreur")
    args = parser.parse_args()
    logging.basicConfig(level=logging.WARNING, format="%(message)s")

    if args.llm:
        from .coref_llm import OllamaLLM

        llm = OllamaLLM(args.llm, cpu_only=args.llm_cpu)
        disambiguator = LLMDisambiguator(llm)
    else:
        llm, disambiguator = None, BaselineDisambiguator()
    results = evaluate_corpus(args.corpus, default_provider(), disambiguator)
    if args.details:
        for r in results:
            if not r["correct"] and r["bons"]:
                print(f"✗ {r['histoire']} « {r['texte']} » : {r['obtenu']} au lieu de {', '.join(r['bons'])}")
    print(summary(results))
    if llm is not None:
        print(llm.summary())


if __name__ == "__main__":
    main()
