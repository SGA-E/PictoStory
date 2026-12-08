from pictostory.annotate import annotate_story
from pictostory.models import Pictogram
from pictostory.nlp import find_characters, fix_verb_lemmas, load_nlp
from pictostory.pictograms import InMemoryProvider


def picto(id, *keywords):
    return Pictogram(id=id, keywords=list(keywords))


def test_avoir_peur_image_sur_le_nom_et_rien_sur_le_verbe():
    provider = InMemoryProvider(
        {
            "avoir": [picto(1, "avoir")],
            "peur": [picto(2, "peur")],
            "avoir peur": [picto(3, "avoir peur", "être effrayé")],
            "agneau": [picto(4, "agneau")],
        }
    )
    story = annotate_story("L'agneau a peur du loup.", provider)
    tokens = {t.text: t for t in story.sentences[0].tokens}
    assert tokens["peur"].pictogram.id == 3
    assert tokens["a"].pictogram is None and not tokens["a"].to_validate


def test_sans_expression_connue_chaque_mot_garde_son_image():
    provider = InMemoryProvider({"lire": [picto(1, "lire")], "histoire": [picto(2, "histoire")]})
    story = annotate_story("La maîtresse lit une histoire.", provider)
    tokens = {t.text: t for t in story.sentences[0].tokens}
    assert tokens["lit"].pictogram.id == 1
    assert tokens["histoire"].pictogram.id == 2


def test_verbe_lu_comme_nom_dans_une_phrase_sans_verbe():
    nlp = load_nlp()
    for text, i, lemma in (("La maîtresse lit une histoire.", 2, "lire"), ("Louise plante des graines de tournesol.", 1, "planter")):
        doc = nlp(text)
        fix_verb_lemmas(doc, nlp)
        assert (doc[i].pos_, doc[i].lemma_) == ("VERB", lemma)
    doc = nlp("Le chat dort sur le lit.")
    fix_verb_lemmas(doc, nlp)
    assert doc[5].pos_ == "NOUN"


def test_prenoms_que_spacy_ne_reconnait_pas():
    nlp = load_nlp()
    doc = nlp("Nina va chez sa grand-mère. Mamie Rose prépare une tarte. Flamme crache du feu.")
    characters, token_to_char = find_characters(doc)
    names = {c.name for c in characters}
    assert {"Nina", "Mamie Rose", "Flamme"} <= names
    assert token_to_char[doc[0].i] == "nina"
