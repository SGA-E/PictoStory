"""Analyse du texte avec spaCy : personnages et reprises (anaphores).

La résolution des reprises est ici une version simple par règles :
un pronom (« il », « elle », « le », « les »...) renvoie au dernier
personnage cité de même genre et de même nombre. Elle sert de secours
hors ligne et de point de comparaison pour la version par LLM local.
"""

from __future__ import annotations

from collections import Counter
from dataclasses import dataclass, field
from functools import lru_cache

import spacy
from spacy.language import Language
from spacy.tokens import Doc

from .models import Character

DEFAULT_MODEL = "fr_core_news_md"

# Catégories de mots qui reçoivent un pictogramme.
CONTENT_POS = {"NOUN", "PROPN", "VERB", "ADJ"}

# Pronoms de 3e personne que l'on cherche à relier à un personnage.
THIRD_PERSON_PRONOUNS = {"il", "elle", "ils", "elles", "le", "la", "l'", "les", "lui", "leur"}

# Pronoms de 1re personne : dans un dialogue, ils désignent celui qui parle.
FIRST_PERSON_PRONOUNS = {"je", "j'", "me", "m'", "moi"}

# Verbes qui introduisent une parole : « elle dit à monsieur Seguin : »
SPEECH_VERBS = {"dire", "demander", "répondre", "crier", "écrier", "murmurer", "ajouter", "penser", "chuchoter", "hurler"}

DIALOGUE_DASHES = {"-", "–", "—", "«"}

# Verbes impersonnels : dans « il faut », « il pleut », « il y a », « il » ne désigne personne.
IMPERSONAL_VERBS = {"falloir", "pleuvoir", "neiger", "venter", "agir", "avoir"}


@dataclass
class KnownCharacter:
    """Personnage déclaré par l'enseignant ou tiré de l'ontologie.

    Syntaxe texte : « Blanquette: chèvre, coureuse » (nom, puis autres noms
    communs qui la désignent dans l'histoire). L'enseignant peut dire si l'on
    parle du personnage avec « il » ou « elle » : « Flamme (il): dragon ».
    Sinon, le genre vient du premier nom commun (« dragon » → il).
    """

    name: str
    aliases: list[str] = field(default_factory=list)
    gender: str | None = None  # "Masc", "Fem" ou None
    number: str | None = None

    @classmethod
    def parse(cls, spec: str) -> KnownCharacter:
        name, _, rest = spec.partition(":")
        aliases = [a.strip().lower() for a in rest.split(",") if a.strip()]
        name = name.strip()
        gender = number = None
        if name.endswith(")") and "(" in name:
            name, _, pronoun = name[:-1].rpartition("(")
            name = name.strip()
            gender, number = PRONOUN_GENDER.get(pronoun.strip().lower(), (None, None))
        return cls(name=name, aliases=aliases, gender=gender, number=number)

    def with_gender_from_aliases(self, nlp: Language) -> KnownCharacter:
        """« Flamme: dragon » sans « (il) » : le genre du mot « dragon »."""
        if self.gender is not None:
            return self
        for alias in self.aliases:
            gender = _morph(nlp(alias)[-1], "Gender")
            if gender:
                return KnownCharacter(self.name, self.aliases, gender, self.number)
        return self


PRONOUN_GENDER = {
    "il": ("Masc", "Sing"),
    "elle": ("Fem", "Sing"),
    "ils": ("Masc", "Plur"),
    "elles": ("Fem", "Plur"),
}


@lru_cache(maxsize=2)
def load_nlp(model: str = DEFAULT_MODEL) -> Language:
    return spacy.load(model)


def add_known_characters(nlp: Language, known: list[KnownCharacter]) -> None:
    """Ajoute les noms propres des personnages connus au repérage d'entités."""
    names = [k.name for k in known if any(w[:1].isupper() for w in k.name.split())]
    if not names:
        return
    if "entity_ruler" in nlp.pipe_names:
        ruler = nlp.get_pipe("entity_ruler")
    else:
        ruler = nlp.add_pipe("entity_ruler", before="ner")
    existing = {p["pattern"] for p in ruler.patterns}
    ruler.add_patterns([{"label": "PER", "pattern": n} for n in names if n not in existing])


CLITIC_FORMS = {"le", "la", "l'", "les"}


def fix_object_pronouns(doc: Doc, nlp: Language) -> list[int]:
    """Corrige « Lucas la boit » : spaCy y lit souvent un article + un nom (« la boit »).

    Test : on réanalyse « il boit… » puis « Lucas boit… ». Si le mot suivant
    devient un verbe, c'était un pronom complément suivi d'un verbe.
    Les étiquettes du document sont corrigées sur place.
    Renvoie les indices des pronoms corrigés.
    """
    fixed = []
    for tok in doc[1:-1]:
        nxt, prev = doc[tok.i + 1], doc[tok.i - 1]
        if tok.pos_ != "DET" or tok.text.lower() not in CLITIC_FORMS:
            continue
        if prev.pos_ not in {"PROPN", "PRON", "NOUN"}:
            continue
        # « Louise les montre » : spaCy a vu le verbe mais pas le pronom.
        if nxt.pos_ in {"VERB", "AUX"}:
            tok.pos_, tok.dep_ = "PRON", "obj"
            fixed.append(tok.i)
            continue
        is_word = nxt.is_alpha and not (nxt.pos_ == "PROPN" and nxt.text[0].isupper())
        if nxt.pos_ not in {"NOUN", "ADJ", "PROPN"} or not is_word:
            continue
        # « Papa le gonfle. » : une phrase sans aucun verbe. Le mot après « le »
        # est forcément le verbe, même si aucune réanalyse ne le reconnaît.
        # Le mot suivant ne doit pas pouvoir être lui-même le verbe
        # (« Tom le lion dort » : « dort » est mal étiqueté, mais c'est le verbe).
        after = doc[nxt.i + 1] if nxt.i + 1 < len(doc) else None
        after_ok = after is None or after.pos_ not in {"NOUN", "PROPN", "ADJ", "VERB", "AUX"}
        lemma = _guess_verb_lemma(nxt.text)
        if after_ok and _is_known_verb(nlp, lemma) and not any(t.pos_ in {"VERB", "AUX"} for t in tok.sent):
            tok.pos_, tok.dep_ = "PRON", "obj"
            nxt.pos_ = "VERB"
            nxt.lemma_ = lemma
            fixed.append(tok.i)
            continue
        if nxt.pos_ not in {"NOUN", "ADJ"}:
            continue
        # Deux réanalyses : « il boit… » et la phrase sans le petit mot (« Lucas boit… »).
        # Avec un sujet pronom ou sans article, spaCy reconnaît mieux le verbe.
        rest = doc[nxt.i : tok.sent.end].text
        before = doc[tok.sent.start : tok.i].text
        verb = None
        for probe_text, position in ((f"il {rest}", 1), (f"{before} {rest}", tok.i - tok.sent.start)):
            probe = nlp(probe_text)
            if position < len(probe) and probe[position].text == nxt.text and probe[position].pos_ in {"VERB", "AUX"}:
                verb = probe[position]
                break
        if verb is not None:
            tok.pos_ = "PRON"
            tok.dep_ = "obj"
            nxt.pos_ = verb.pos_
            nxt.lemma_ = verb.lemma_
            nxt.morph = verb.morph
            fixed.append(tok.i)
    return fixed


def fix_verb_lemmas(doc: Doc, nlp: Language) -> list[int]:
    """Corrige les lemmes de verbes que spaCy laisse tels quels (« tombe » → « tomber »).

    Sans cela, on cherche le pictogramme de « tombe » (le tombeau) au lieu de
    « tomber ». Seuls les verbes que le lemmatiseur connaît sont corrigés.
    Renvoie les indices des mots corrigés.
    """
    fixed = []
    for tok in doc:
        if tok.pos_ == "VERB" and _is_known_verb(nlp, tok.lemma_):
            continue
        # « Il flotte », « Inès le nettoie » : spaCy lit parfois un nom juste
        # après un pronom sujet ou complément. Si la forme est celle d'un verbe
        # connu, c'est un verbe.
        after_pronoun = (
            tok.pos_ == "NOUN"
            and tok.i > 0
            and doc[tok.i - 1].pos_ == "PRON"
            and doc[tok.i - 1].text.lower() in VERB_PRECEDING_PRONOUNS
        )
        # « La maîtresse lit une histoire », « Louise plante des graines » : sans
        # aucun verbe dans la phrase, spaCy fait du verbe un nom tête de phrase.
        # Un nom qui a un sujet et une forme de verbe connu est alors le verbe.
        verbless_root = (
            tok.pos_ == "NOUN"
            and tok.dep_ == "ROOT"
            and any(c.dep_.startswith("nsubj") for c in tok.children)
            and not any(t.pos_ in {"VERB", "AUX"} for t in tok.sent)
        )
        if tok.pos_ != "VERB" and not after_pronoun and not verbless_root:
            continue
        looked_up = _irregular_infinitives(nlp, tok.text) + _lookup_infinitives(nlp, tok.text)
        for lemma in looked_up + _verb_lemma_candidates(tok.text):
            if lemma in looked_up or _is_known_verb(nlp, lemma):
                tok.pos_ = "VERB"
                tok.lemma_ = lemma
                fixed.append(tok.i)
                break
    return fixed


# Pronoms après lesquels vient un verbe : sujets et compléments placés avant le verbe.
VERB_PRECEDING_PRONOUNS = {
    "il", "elle", "ils", "elles", "on", "je", "tu", "nous", "vous",
    "le", "la", "les", "l'", "l’", "lui", "leur", "me", "te", "se", "m'", "t'", "s'", "s’", "en", "y",
}


def _lookup_infinitives(nlp: Language, form: str) -> list[str]:
    """Infinitifs que la table de formes de spaCy donne pour ce mot (« nettoie » → « nettoyer »)."""
    try:
        table = nlp.get_pipe("lemmatizer").lookups.get_table("lemma_lookup")
    except (KeyError, ValueError):
        return []
    found = table.get(form.lower())
    if isinstance(found, str):
        found = [found]
    return [f for f in found or [] if f.endswith(("er", "ir", "re")) and f != form.lower()]


def _irregular_infinitives(nlp: Language, form: str) -> list[str]:
    """Infinitifs des verbes irréguliers dont c'est une forme (« lit » → « lire »)."""
    try:
        exceptions = nlp.get_pipe("lemmatizer").lookups.get_table("lemma_exc")["verb"]
    except (KeyError, ValueError):
        return []
    return [f for f in exceptions.get(form.lower(), []) if f != form.lower()]


def _verb_lemma_candidates(form: str) -> list[str]:
    """Infinitifs possibles d'un verbe du 1er groupe au présent (« nettoie » → « nettoyer »)."""
    lemma = _guess_verb_lemma(form)
    if not lemma:
        return []
    candidates = [lemma]
    for end, repl in (("oier", "oyer"), ("uier", "uyer"), ("aier", "ayer")):
        if lemma.endswith(end):
            candidates.insert(0, lemma[: -len(end)] + repl)
    return candidates


def _guess_verb_lemma(form: str) -> str:
    """Infinitif probable d'un verbe du 1er groupe au présent (« gonfle » → « gonfler »)."""
    low = form.lower()
    if low.endswith("ent"):
        low = low[:-2]
    return low + "r" if low.endswith("e") else ""


def _is_known_verb(nlp: Language, lemma: str) -> bool:
    """Vrai si le dictionnaire du lemmatiseur de spaCy connaît ce verbe (« caresser » oui, « sorcièrer » non)."""
    try:
        index = nlp.get_pipe("lemmatizer").lookups.get_table("lemma_index")
        return lemma in index["verb"]
    except (KeyError, ValueError):
        return False


def looks_like_name(tok) -> bool:
    """Mot à majuscule employé sans déterminant (« Nina », « Flamme »), pas « La » ni « Il »."""
    return (
        tok.text[:1].isupper()
        and tok.pos_ in {"PROPN", "NOUN"}
        and not any(c.dep_ == "det" for c in tok.children)
    )


def _morph(token, key: str) -> str | None:
    values = token.morph.get(key)
    return values[0] if values else None


def _slug(text: str) -> str:
    return "".join(c if c.isalnum() else "-" for c in text.lower()).strip("-")


def find_characters(
    doc: Doc, known: list[KnownCharacter] | None = None, min_subject_count: int = 2
) -> tuple[list[Character], dict[int, str]]:
    """Repère les personnages et renvoie aussi, pour chaque token, le personnage qu'il désigne.

    Un personnage est :
    - un personnage connu (nom propre ou nom commun, avec ses autres noms) ;
    - une entité de type personne (PER) ;
    - un nom commun sujet d'un verbe au moins `min_subject_count` fois (« le loup »).
    """
    characters: dict[str, Character] = {}
    token_to_char: dict[int, str] = {}
    alias_to_char: dict[str, str] = {}

    for k in known or []:
        cid = _slug(k.name)
        characters[cid] = Character(id=cid, name=k.name, aliases=list(k.aliases), gender=k.gender, number=k.number)
        is_common_noun = not any(w[:1].isupper() for w in k.name.split())
        for alias in k.aliases + ([k.name.lower()] if is_common_noun else []):
            alias_to_char[alias] = cid

    for ent in doc.ents:
        if ent.label_ != "PER":
            continue
        if ent.start > 0 and doc[ent.start - 1].text in {"«", '"'}:
            continue  # un mot entre guillemets (« Mê… ») n'est pas un personnage
        cid = _slug(ent.text)
        char = characters.setdefault(cid, Character(id=cid, name=ent.text))
        char.gender = char.gender or _morph(ent.root, "Gender")
        char.number = char.number or "Sing"
        for tok in ent:
            token_to_char[tok.i] = cid

    # « Nina va chez sa grand-mère », « Mamie Rose prépare », « Flamme crache du
    # feu » : spaCy ne reconnaît pas toujours un prénom (il voit « Nina » comme
    # un nom de chose, « Flamme » comme un nom commun). Un mot à majuscule,
    # sujet et sans déterminant, est un nom de personnage.
    names: dict[str, str] = {}
    for tok in doc:
        if tok.i in token_to_char or not looks_like_name(tok):
            continue
        is_subject = tok.dep_.startswith("nsubj") or (tok.dep_ == "conj" and tok.head.dep_.startswith("nsubj"))
        if not (is_subject or tok.text in names):
            continue
        cid = names.get(tok.text)
        if cid is None:
            parts = [tok]
            prev = doc[tok.i - 1] if tok.i > 0 else None
            if prev is not None and prev.i not in token_to_char and looks_like_name(prev):
                parts.insert(0, prev)  # « Mamie Rose »
            name = " ".join(t.text for t in parts)
            cid = _slug(name)
            if cid not in characters:
                # Le genre d'un mot pris comme prénom (« Flamme », le dragon) ne
                # dit rien du personnage : on le laisse aux accords qui suivent.
                characters[cid] = Character(id=cid, name=name, number="Sing")
            for t in parts:
                names[t.text] = cid
        for t in [tok] + ([doc[tok.i - 1]] if tok.i > 0 and names.get(doc[tok.i - 1].text) == cid else []):
            token_to_char[t.i] = cid

    subject_nouns = Counter(
        t.lemma_.lower() for t in doc if t.pos_ == "NOUN" and t.dep_.startswith("nsubj")
    )
    recurring = {lemma for lemma, n in subject_nouns.items() if n >= min_subject_count}

    # Le genre donné par l'enseignant (ou par son « dragon ») passe avant tout.
    gender_from_noun: set[str] = {_slug(k.name) for k in known or [] if k.gender}
    for tok in doc:
        if tok.pos_ != "NOUN" or tok.i in token_to_char:
            continue
        lemma = tok.lemma_.lower()
        cid = alias_to_char.get(lemma) or alias_to_char.get(tok.text.lower())
        if cid is None and lemma in recurring:
            cid = _slug(lemma)
            if cid not in characters:
                det = next((c.text.lower() for c in tok.children if c.dep_ == "det"), "")
                characters[cid] = Character(id=cid, name=f"{det} {tok.text}".strip())
        if cid is None:
            continue
        char = characters[cid]
        # « les jeunes renards » (pluriel) ne désigne pas Ruset le renard (singulier).
        if char.number and _morph(tok, "Number") and char.number != _morph(tok, "Number"):
            continue
        # Le genre d'un nom commun (« le dragon ») est plus sûr que celui que spaCy
        # devine pour un prénom (« Flamme », lu comme féminin).
        if cid not in gender_from_noun and _morph(tok, "Gender"):
            char.gender = _morph(tok, "Gender")
            gender_from_noun.add(cid)
        char.number = char.number or _morph(tok, "Number")
        token_to_char[tok.i] = cid

    # « Jade et Chloé sont sœurs », « Chloé est contente » : l'accord de l'attribut
    # dit le genre bien mieux que spaCy, qui devine le genre d'un prénom.
    for i, cid in token_to_char.items():
        if cid in gender_from_noun:
            continue
        tok = doc[i]
        subject = tok.head if tok.dep_ == "conj" and tok.head.dep_.startswith("nsubj") else tok
        if not subject.dep_.startswith("nsubj"):
            continue
        predicate = subject.head
        if predicate.pos_ in {"ADJ", "NOUN"} and any(c.dep_ == "cop" for c in predicate.children):
            gender = _morph(predicate, "Gender")
            if gender:
                characters[cid].gender = gender
                gender_from_noun.add(cid)

    return list(characters.values()), token_to_char


def _is_impersonal(tok) -> bool:
    """« il faut », « il pleut », « il y a ». spaCy marque aussi « il s'endort » comme
    explétif, donc on ne se fie pas à son étiquette seule mais au verbe."""
    if tok.text.lower() != "il":
        return False
    verb = tok.head
    if verb.lemma_ == "avoir":  # seulement « il y a »
        return any(c.text.lower() == "y" for c in verb.children)
    return verb.lemma_ in IMPERSONAL_VERBS


OBJECT_PRONOUNS = {"le", "la", "l'", "les", "lui", "leur"}


def clause_subject(tok, references: dict[int, str]) -> str | None:
    """Personnage sujet du verbe d'un pronom complément (« Sami l'aide » → Sami).

    En français, « le », « la », « lui »... ne peuvent pas désigner le sujet de
    leur propre verbe (sinon on dirait « se »). On remonte au plus 3 mots
    en arrière dans la même proposition pour trouver ce sujet.
    """
    if tok.text.lower() not in OBJECT_PRONOUNS:
        return None
    for prev in reversed(doc_slice(tok, 3)):
        if prev.text in {",", ";", ":", ".", "!", "?"} or prev.pos_ == "CCONJ":
            break
        if prev.i in references:
            return references[prev.i]
    return None


def doc_slice(tok, width: int):
    start = max(tok.sent.start, tok.i - width)
    return list(tok.doc[start : tok.i])


def resolve_pronouns(doc: Doc, characters: list[Character], token_to_char: dict[int, str]) -> dict[int, str]:
    """Relie chaque pronom de 3e personne au dernier personnage cité de même genre et nombre."""
    from .ontology import characters_categories, possible, requirement

    by_id = {c.id: c for c in characters}
    kinds = characters_categories(doc, characters, token_to_char)
    resolved = dict(token_to_char)
    recent: list[str] = []  # personnages, du plus récent au plus ancien

    for tok in doc:
        if tok.i in token_to_char:
            cid = token_to_char[tok.i]
            if cid in recent:
                recent.remove(cid)
            recent.insert(0, cid)
            continue
        if tok.pos_ != "PRON" or tok.text.lower() not in THIRD_PERSON_PRONOUNS:
            continue
        if _is_impersonal(tok):
            continue
        gender, number = _morph(tok, "Gender"), _morph(tok, "Number")

        def compatible(cid: str) -> bool:
            c = by_id[cid]
            same_number = number is None or c.number is None or c.number == number
            same_gender = gender is None or c.gender is None or c.gender == gender
            return same_number and same_gender

        subject = clause_subject(tok, resolved)
        required = requirement(tok)  # « Il est tout neuf » : pas un personnage
        target = next(
            (cid for cid in recent if compatible(cid) and cid != subject and possible(kinds[cid], required)),
            None,
        )
        if target:
            resolved[tok.i] = target
    return resolved


def dialogue_tokens(doc: Doc) -> set[int]:
    """Indices des tokens qui sont dans une réplique : de « - » en début de ligne jusqu'à la fin de la ligne."""
    inside, in_dialogue = set(), False
    for tok in doc:
        at_line_start = tok.i == 0 or "\n" in doc[tok.i - 1].text or doc[tok.i - 1].text_with_ws.endswith("\n")
        if at_line_start:
            in_dialogue = tok.text in DIALOGUE_DASHES
        if "\n" in tok.text:
            in_dialogue = False
            continue
        if in_dialogue:
            inside.add(tok.i)
    return inside


def resolve_speakers(doc: Doc, references: dict[int, str]) -> dict[int, str]:
    """Relie « je », « me », « moi » d'une réplique au personnage qui vient de prendre la parole."""
    resolved = dict(references)
    in_dialogue = dialogue_tokens(doc)
    speaker: str | None = None
    for tok in doc:
        if tok.i not in in_dialogue and tok.lemma_ in SPEECH_VERBS:
            subject = next((c for c in tok.children if c.dep_.startswith("nsubj")), None)
            if subject is not None and subject.i in resolved:
                speaker = resolved[subject.i]
        if tok.i in in_dialogue and tok.text.lower() in FIRST_PERSON_PRONOUNS and speaker:
            resolved[tok.i] = speaker
    return resolved
