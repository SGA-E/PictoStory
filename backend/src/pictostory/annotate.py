"""Pipeline complet : texte → histoire annotée avec pictogrammes et personnages."""

from __future__ import annotations

from .coref_llm import ChoiceLLM, refine_with_llm
from .locutions import find_locutions
from .models import Sentence, Story, Token
from .nlp import (
    CONTENT_POS,
    KnownCharacter,
    add_known_characters,
    find_characters,
    fix_object_pronouns,
    fix_verb_lemmas,
    load_nlp,
    looks_like_name,
    resolve_pronouns,
    resolve_speakers,
)
from .pictograms import PictogramProvider
from .wsd import (
    CONFIDENCE_THRESHOLD,
    BaselineDisambiguator,
    Disambiguator,
)


def annotate_story(
    text: str,
    provider: PictogramProvider,
    disambiguator: Disambiguator | None = None,
    known_characters: list[str] | None = None,
    model: str | None = None,
    llm: ChoiceLLM | None = None,
) -> Story:
    nlp = load_nlp(model) if model else load_nlp()
    known = [KnownCharacter.parse(k).with_gender_from_aliases(nlp) for k in known_characters or []]
    add_known_characters(nlp, known)
    if disambiguator is None:
        # Le modèle local ne choisit pas mieux que la première image d'ARASAAC
        # (mesure du 8 décembre 2026, evaluate_pictos) : on ne s'en sert pas ici.
        disambiguator = BaselineDisambiguator()

    doc = nlp(text)
    fix_object_pronouns(doc, nlp)
    fix_verb_lemmas(doc, nlp)
    characters, token_to_char = find_characters(doc, known)
    references = resolve_pronouns(doc, characters, token_to_char)
    references = resolve_speakers(doc, references)
    references, referents, status = refine_with_llm(doc, characters, token_to_char, references, llm)
    locutions = find_locutions(doc, provider)

    sentences = []
    for sent in doc.sents:
        tokens = []
        for tok in sent:
            if tok.is_space:
                continue
            token = Token(
                text=tok.text,
                lemma=tok.lemma_,
                pos=tok.pos_,
                character_id=references.get(tok.i),
                referent=referents.get(tok.i),
            )
            if tok.i in status:
                token.reference_sure = status[tok.i].sure
                token.reference_options = status[tok.i].options
                token.reference_agreement = status[tok.i].rules_and_llm_agree
            if tok.i in locutions.absorbed:
                pass  # « a » dans « a peur » : l'image est sur « peur »
            elif tok.pos_ in CONTENT_POS or tok.i in locutions.pictos:
                token.candidates = locutions.pictos.get(tok.i) or provider.search(tok.lemma_, tok.pos_)
                token.pictogram, token.confidence = disambiguator.choose(
                    tok.lemma_, sent.text, token.candidates, word=tok.text
                )
                # Un pictogramme douteux n'est pas affiché tant que l'enseignant ne l'a pas validé.
                token.to_validate = bool(token.candidates) and token.confidence < CONFIDENCE_THRESHOLD
                # Une image d'une autre banque qu'ARASAAC est toujours montrée à
                # l'enseignant : le style change, il décide si elle convient.
                if token.pictogram is not None and token.pictogram.source != "arasaac":
                    token.to_validate = True
                # « Rose », « Flamme » le dragon, « Papa » : un nom de personnage qui
                # est aussi un mot courant. L'image (la fleur, le feu, le papa) est
                # parfois juste, parfois non : l'enseignant décide.
                if tok.i in token_to_char and looks_like_name(tok):
                    token.to_validate = bool(token.candidates)
            tokens.append(token)
        sentences.append(Sentence(text=sent.text, tokens=tokens))

    return Story(sentences=sentences, characters=characters)
