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
from .nlp import FIRST_PERSON_PRONOUNS, clause_subject, THIRD_PERSON_PRONOUNS, _is_impersonal, _morph, dialogue_tokens

log = logging.getLogger(__name__)

DEFAULT_OLLAMA_MODEL = "qwen2.5:7b"
CONTEXT_SENTENCES = 3  # phrases précédentes montrées au LLM (« Léo met ses bottes… » trois phrases avant « Léo les retire »)

SYSTEM_PROMPT = (
    "Tu aides un enfant à comprendre une histoire. On te montre un extrait où un mot "
    "est entouré de [[ ]], puis plusieurs façons de réécrire la dernière phrase en "
    "remplaçant ce mot. Choisis le numéro de la phrase qui a du sens et qui dit la même "
    "chose que l'histoire. Réponds uniquement en JSON."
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
    phrase: str | None = None  # groupe qui remplace le pronom : « le ballon », « Tom »


GENERIC = Option(label="personne ou rien en particulier (sens général)")

VOWELS = "aàâeéèêëiîïoôuùûyh"


def definite(noun: str, gender: str | None, number: str | None) -> str:
    """« ballon » → « le ballon », « eau » → « l'eau », « bottes » → « les bottes »."""
    if number == "Plur":
        return f"les {noun}"
    if noun[:1].lower() in VOWELS:
        return f"l'{noun}"
    return f"{'la' if gender == 'Fem' else 'le'} {noun}"


def _character_phrase(c: Character) -> str:
    if any(w[:1].isupper() for w in c.name.split()):
        return c.name
    words = c.name.split()
    if words and words[0].lower() in {"le", "la", "les", "l'", "un", "une", "des"}:
        return c.name
    return definite(c.name, c.gender, c.number)


def substitute(doc: Doc, pronoun, phrase: str) -> str:
    """Réécrit la phrase du pronom en le remplaçant par `phrase`.

    « Il est tout neuf. » → « Le ballon est tout neuf. »
    « Papa le gonfle. » → « Papa gonfle le vélo. »
    « Il lui met une carotte. » → « Il met au bonhomme une carotte. »
    """
    sent = pronoun.sent
    word = pronoun.text.lower()
    is_object = word in {"le", "la", "l'", "les", "lui", "leur"} and pronoun.dep_ != "nsubj"
    verb = None
    if is_object:
        verb = next((t for t in doc[pronoun.i + 1 : sent.end] if t.pos_ in {"VERB", "AUX"}), None)
        if verb is None and pronoun.i + 1 < sent.end:
            verb = doc[pronoun.i + 1]
    inserted = phrase
    if word in {"lui", "leur"}:
        inserted = "au " + phrase[3:] if phrase.startswith("le ") else "aux " + phrase[4:] if phrase.startswith("les ") else f"à {phrase}"
    parts: list[str] = []
    for tok in sent:
        if tok.i == pronoun.i:
            if not is_object:
                text = phrase[:1].upper() + phrase[1:] if tok.i == sent.start else phrase
                parts.append(text + tok.whitespace_)
            continue
        text = tok.text
        if tok.i == pronoun.i - 1 and text.lower() in {"qu'", "qu’"} and not is_object:
            text = text[:2] + "e"  # « qu'elles sont » → « que les étoiles sont »
            parts.append(text + " ")
            continue
        parts.append(text + (tok.whitespace_ or ("" if tok.text.endswith("'") else "")))
        if verb is not None and tok.i == verb.i:
            if not tok.whitespace_:
                parts[-1] += " "
            parts.append(inserted + tok.whitespace_)
            parts[-2] = parts[-2].rstrip() + " "
    return " ".join("".join(parts).split())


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
    for cid in seen:
        if cid == subject:
            continue  # « Sami l'aide » : « l' » ne peut pas être Sami
        c = by_id[cid]
        if first_person or (
            (gender is None or c.gender is None or c.gender == gender)
            and (number is None or c.number is None or c.number == number)
        ):
            options.append(Option(label=f"{c.name} (personnage)", character_id=cid, phrase=_character_phrase(c)))

    if not first_person:
        sents = list(doc.sents)
        idx = next(i for i, s in enumerate(sents) if s.start <= pronoun.i < s.end)
        window_start = sents[max(0, idx - CONTEXT_SENTENCES)].start
        lemmas = set()
        for tok in doc[window_start : pronoun.i]:
            if tok.pos_ == "NOUN" and tok.i not in token_to_char and _compatible(tok, gender, number):
                lemma = tok.lemma_.lower()
                if lemma not in lemmas:
                    lemmas.add(lemma)
                    phrase = definite(tok.text.lower(), _morph(tok, "Gender"), _morph(tok, "Number"))
                    options.append(Option(label=f"« {tok.text} »", referent=lemma, phrase=phrase))

    options.append(GENERIC)
    return options


def _choice_line(doc: Doc, pronoun, option: Option) -> str:
    if option.phrase is None:
        return f"[[{pronoun.text}]] ne désigne personne ni rien en particulier (sens général)"
    return substitute(doc, pronoun, option.phrase)


def build_prompt(doc: Doc, pronoun, options: list[Option]) -> str:
    sents = list(doc.sents)
    idx = next(i for i, s in enumerate(sents) if s.start <= pronoun.i < s.end)
    start = sents[max(0, idx - CONTEXT_SENTENCES)].start
    end = sents[idx].end
    words = []
    for tok in doc[start:end]:
        text = f"[[{tok.text}]]" if tok.i == pronoun.i else tok.text
        words.append(text + tok.whitespace_)
    extract = " ".join("".join(words).split())
    choices = "\n".join(f"{n}. {_choice_line(doc, pronoun, o)}" for n, o in enumerate(options, start=1))
    return (
        f"Extrait :\n{extract}\n\n"
        f"À qui ou à quoi renvoie [[{pronoun.text}]] ? Quelle phrase dit la même chose que l'histoire ?\n"
        f"{choices}\n\n"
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

        choice = llm.choose(build_prompt(doc, tok, options), len(options))
        if choice is None:
            continue
        picked = options[choice - 1]
        if picked is GENERIC and tok.i in references:
            continue  # « sens général » ne remplace pas un personnage trouvé par les règles
        references.pop(tok.i, None)
        if picked.character_id:
            references[tok.i] = picked.character_id
        elif picked.referent:
            referents[tok.i] = picked.referent

    return references, referents
