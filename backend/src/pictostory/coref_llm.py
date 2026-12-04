"""Résolution des reprises difficiles par un LLM local (Ollama).

Les règles de `nlp.py` gèrent les cas simples. Quand plusieurs référents sont
possibles (« Et quelle herbe ! Elle est savoureuse » : la chèvre ou l'herbe ?),
on pose la question au LLM avec une liste fermée de choix numérotés : il ne
peut pas inventer de réponse, seulement choisir.

Le LLM tourne sur l'ordinateur de l'enseignant avec Ollama
(https://ollama.com). Exemple : `ollama pull qwen2.5:7b`.
Sans Ollama, le pipeline garde simplement le résultat des règles.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Protocol

import json
import logging

import httpx
from spacy.tokens import Doc

from .models import Character
from .ontology import characters_categories, noun_categories, possible, requirement
from .nlp import FIRST_PERSON_PRONOUNS, clause_subject, THIRD_PERSON_PRONOUNS, _is_impersonal, _morph, dialogue_tokens

log = logging.getLogger(__name__)

DEFAULT_OLLAMA_MODEL = "qwen2.5:7b"
CONTEXT_SENTENCES = 2  # phrases précédentes montrées au LLM, au minimum
NOUN_WINDOW = 4  # phrases précédentes où l'on cherche des noms (« Sacha pose un bateau… » quatre phrases avant « le perdre »)
SUBJECT_CLITICS = {"je", "j'", "tu", "il", "elle", "on", "nous", "vous", "ils", "elles", "se", "s'"}

SYSTEM_PROMPT = (
    "Tu aides un enfant à comprendre une histoire. On te montre un extrait où un mot "
    "est entouré de [[ ]]. Tu dois dire à qui ou à quoi ce mot renvoie, en choisissant "
    "un numéro dans la liste. Réponds uniquement en JSON."
)


class ChoiceLLM(Protocol):
    def choose(self, prompt: str, n_choices: int) -> int | None:
        """Renvoie le numéro choisi (1 à n_choices), ou None si pas de réponse."""
        ...


class OllamaLLM:
    """Client Ollama.

    `cpu_only=True` force le calcul sur le processeur : utile quand la carte
    graphique est trop ancienne pour Ollama (erreur CUDA, réponses HTTP 500).
    Les échecs sont comptés dans `errors` et signalés dans le journal, pour ne
    pas croire à tort que le LLM a été utilisé.
    """

    def __init__(
        self,
        model: str = DEFAULT_OLLAMA_MODEL,
        url: str = "http://localhost:11434",
        timeout: float = 120.0,
        cpu_only: bool = False,
    ):
        self.model = model
        self.url = url.rstrip("/")
        self.client = httpx.Client(timeout=timeout)
        self.cpu_only = cpu_only
        self.calls = 0
        self.errors: list[str] = []

    def choose(self, prompt: str, n_choices: int) -> int | None:
        schema = {
            "type": "object",
            "properties": {"choix": {"type": "integer", "minimum": 1, "maximum": n_choices}},
            "required": ["choix"],
        }
        options = {"temperature": 0}
        if self.cpu_only:
            options["num_gpu"] = 0
        self.calls += 1
        try:
            response = self.client.post(
                f"{self.url}/api/chat",
                json={
                    "model": self.model,
                    "messages": [
                        {"role": "system", "content": SYSTEM_PROMPT},
                        {"role": "user", "content": prompt},
                    ],
                    "format": schema,
                    "stream": False,
                    "options": options,
                },
            )
            response.raise_for_status()
            value = json.loads(response.json()["message"]["content"]).get("choix")
        except httpx.HTTPStatusError as exc:
            detail = exc.response.text[:300]
            self._fail(f"HTTP {exc.response.status_code} : {detail}")
            return None
        except (httpx.HTTPError, ValueError, KeyError) as exc:
            self._fail(f"{type(exc).__name__} : {exc}")
            return None
        return value if isinstance(value, int) and 1 <= value <= n_choices else None


    def _fail(self, message: str) -> None:
        self.errors.append(message)
        if len(self.errors) == 1:
            hint = ""
            if "CUDA" in message or "llama-server" in message:
                hint = " Essayez le mode processeur (--llm-cpu) ou mettez à jour le pilote de la carte graphique."
            log.warning("Ollama ne répond pas correctement, les règles sont gardées. %s%s", message, hint)

    def summary(self) -> str:
        ok = self.calls - len(self.errors)
        return f"LLM {self.model} : {ok}/{self.calls} réponses utilisables"


@dataclass
class Option:
    label: str
    character_id: str | None = None
    referent: str | None = None  # lemme d'un nom qui n'est pas un personnage
    sentence: int | None = None  # phrase où le nom apparaît (pour montrer assez de contexte)
    categories: frozenset[str] | None = None  # catégories de l'ontologie (None : inconnues)


GENERIC = Option(label="personne ou rien en particulier (sens général)")


def _compatible(tok, gender: str | None, number: str | None) -> bool:
    g, n = _morph(tok, "Gender"), _morph(tok, "Number")
    return (gender is None or g is None or g == gender) and (number is None or n is None or n == number)


def build_options(
    doc: Doc,
    pronoun,
    characters: list[Character],
    seen: list[str],
    token_to_char: dict[int, str],
    references: dict[int, str] | None = None,
) -> list[Option]:
    """Personnages déjà cités et noms compatibles des phrases proches, puis « sens général »."""
    by_id = {c.id: c for c in characters}
    first_person = pronoun.text.lower() in FIRST_PERSON_PRONOUNS
    gender, number = (None, None) if first_person else (_morph(pronoun, "Gender"), _morph(pronoun, "Number"))
    options: list[Option] = []

    subject = clause_subject(pronoun, references or token_to_char)
    required = requirement(pronoun)  # l'ontologie retire les choix impossibles
    kinds = characters_categories(doc, characters, token_to_char) if required else {}
    for cid in seen:
        if cid == subject:
            continue  # « Sami l'aide » : « l' » ne peut pas être Sami
        if required and not possible(kinds.get(cid), required):
            continue  # « Il est tout neuf » : pas Tom
        c = by_id[cid]
        if first_person or (
            (gender is None or c.gender is None or c.gender == gender)
            and (number is None or c.number is None or c.number == number)
        ):
            options.append(Option(label=f"{c.name} (personnage)", character_id=cid, categories=frozenset({"PERSONNE"})))

    if not first_person:
        sents = list(doc.sents)
        idx = next(i for i, s in enumerate(sents) if s.start <= pronoun.i < s.end)
        lemmas = set()
        for n in range(max(0, idx - NOUN_WINDOW), idx + 1):
            for text, lemma, tok in _nouns(doc[sents[n].start : min(sents[n].end, pronoun.i)], token_to_char):
                if lemma in lemmas or not _compatible(tok, gender, number):
                    continue
                if not possible(noun_categories(tok, lemma), required):
                    continue  # « il fond » : pas le soleil
                lemmas.add(lemma)
                options.append(
                    Option(label=f"« {text} »", referent=lemma, sentence=n, categories=noun_categories(tok, lemma))
                )

    options.append(GENERIC)
    return options


def _nouns(span, token_to_char):
    """Noms d'un passage, avec les noms composés recollés (« cerf-volant »).

    Ignore les verbes que spaCy prend pour des noms juste après un pronom sujet
    (« Il miaule », « Il s'approche ») et les signes de ponctuation.
    """
    doc = span.doc
    skip: set[int] = set()
    for tok in span:
        if tok.i in skip or tok.pos_ != "NOUN" or tok.i in token_to_char or not tok.text[:1].isalpha():
            continue
        prev = doc[tok.i - 1] if tok.i > 0 else None
        has_det = any(c.dep_ in {"det", "nummod"} for c in tok.children)
        if prev is not None and prev.lower_ in SUBJECT_CLITICS and not has_det:
            continue
        text, lemma = tok.text, tok.lemma_.lower()
        if tok.i + 2 < len(doc) and doc[tok.i + 1].text == "-" and doc[tok.i + 2].text[:1].isalpha():
            text = f"{tok.text}-{doc[tok.i + 2].text}"
            lemma = text.lower()
            skip.add(tok.i + 2)
        yield text, lemma, tok


ANIMATE = {"PERSONNE", "ANIMAL"}


def kind_of(option: Option) -> set[str]:
    """« vivant », « chose », ou les deux quand on ne sait pas (nom inconnu, ou à plusieurs sens)."""
    if option.character_id:
        return {"vivant"}
    cats = option.categories
    if not cats:
        return {"vivant", "chose"}
    # Un nom reste toujours une « chose » possible, sauf un nom de personne
    # (« garçon ») : WOLF se trompe parfois (« cerf-volant » rangé parmi les animaux).
    out = {"chose"} if cats - {"PERSONNE", "ABSTRAIT"} else set()
    if cats & ANIMATE:
        out.add("vivant")
    return out or {"vivant", "chose"}


def _extract(doc: Doc, pronoun, options: list[Option]) -> str:
    sents = list(doc.sents)
    idx = next(i for i, s in enumerate(sents) if s.start <= pronoun.i < s.end)
    first = min([idx - CONTEXT_SENTENCES] + [o.sentence for o in options if o.sentence is not None])
    start = sents[max(0, first)].start
    words = []
    for tok in doc[start : sents[idx].end]:
        text = f"[[{tok.text}]]" if tok.i == pronoun.i else tok.text
        words.append(text + tok.whitespace_)
    return " ".join("".join(words).split())


def build_kind_prompt(doc: Doc, pronoun, options: list[Option]) -> str:
    """Première question, très simple : un être vivant ou une chose ?"""
    return (
        f"Extrait :\n{_extract(doc, pronoun, options)}\n\n"
        f"Dans la dernière phrase, [[{pronoun.text}]] remplace :\n"
        "1. une personne ou un animal\n"
        "2. une chose (un objet, un aliment, une plante, un lieu…)\n\n"
        'Réponds en JSON : {"choix": <numéro>}'
    )


def build_prompt(doc: Doc, pronoun, options: list[Option]) -> str:
    extract = _extract(doc, pronoun, options)
    choices = "\n".join(f"{n}. {o.label}" for n, o in enumerate(options, start=1))
    return (
        f"Extrait :\n{extract}\n\n"
        f"À qui ou à quoi renvoie [[{pronoun.text}]] ?\n{choices}\n\n"
        'Réponds en JSON : {"choix": <numéro>}'
    )


def refine_with_llm(
    doc: Doc,
    characters: list[Character],
    token_to_char: dict[int, str],
    references: dict[int, str],
    llm: ChoiceLLM,
) -> tuple[dict[int, str], dict[int, str]]:
    """Repose au LLM les pronoms qui ont plusieurs référents possibles.

    Renvoie (personnage par token, référent non-personnage par token).
    Si le LLM ne répond pas, le résultat des règles est gardé.
    """
    references = dict(references)
    referents: dict[int, str] = {}
    in_dialogue = dialogue_tokens(doc)
    seen: list[str] = []

    for tok in doc:
        if tok.i in token_to_char:
            cid = token_to_char[tok.i]
            if cid in seen:
                seen.remove(cid)
            seen.insert(0, cid)
            continue
        word = tok.text.lower()
        third = tok.pos_ == "PRON" and word in THIRD_PERSON_PRONOUNS and not _is_impersonal(tok)
        first = word in FIRST_PERSON_PRONOUNS and tok.i in in_dialogue and tok.i not in references
        if not (third or first):
            continue  # « on » n'est pas soumis au LLM : il reste générique

        options = build_options(doc, tok, characters, seen, token_to_char, references)
        if len(options) <= 2 and tok.i in references:
            continue  # un seul référent possible : les règles suffisent
        if len(options) == 2 and requirement(tok) is not None:
            picked = options[0]  # l'ontologie n'a laissé qu'un choix : pas besoin du LLM
        else:
            picked = _ask_in_two_steps(doc, tok, options, llm)
        if picked is None:
            continue
        if picked is GENERIC and tok.i in references:
            continue  # « sens général » ne remplace pas un personnage trouvé par les règles
        references.pop(tok.i, None)
        if picked.character_id:
            references[tok.i] = picked.character_id
        elif picked.referent:
            referents[tok.i] = picked.referent

    return references, referents


def _ask_in_two_steps(doc: Doc, tok, options: list[Option], llm: ChoiceLLM) -> Option | None:
    """Un petit modèle se trompe moins avec deux questions simples qu'avec une longue liste.

    1. Le pronom remplace-t-il un être vivant ou une chose ? (seulement si les deux sont proposés)
    2. Lequel, parmi ceux de ce genre ? (sans le choix « sens général »)
    """
    real = [o for o in options if o is not GENERIC]
    if not real:
        return None
    if tok.text.lower() not in THIRD_PERSON_PRONOUNS:  # « je » d'un dialogue : une seule question
        choice = llm.choose(build_prompt(doc, tok, options), len(options))
        return options[choice - 1] if choice else None
    kinds = [kind_of(o) for o in real]
    if any("vivant" in k for k in kinds) and any("chose" in k for k in kinds):
        answer = llm.choose(build_kind_prompt(doc, tok, real), 2)
        if answer is None:
            return None
        wanted = "vivant" if answer == 1 else "chose"
        kept = [o for o, k in zip(real, kinds) if wanted in k]
        real = kept or real
    if len(real) == 1:
        return real[0]
    choice = llm.choose(build_prompt(doc, tok, real), len(real))
    return real[choice - 1] if choice else None
