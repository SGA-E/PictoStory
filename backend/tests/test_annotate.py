import pytest

from pictostory.annotate import annotate_story
from pictostory.models import Pictogram
from pictostory.pictograms import InMemoryProvider
from pictostory.wsd import BaselineDisambiguator

STORY = (
    "Max se promène dans la forêt. Il rencontre le loup. "
    "Le loup a faim. Le loup mange un avocat. Il est content."
)

PROVIDER = InMemoryProvider(
    {
        "avocat": [Pictogram(1, ["avocat", "fruit"]), Pictogram(2, ["avocat", "métier"])],
        "forêt": [Pictogram(3, ["forêt"])],
    }
)


def tokens(story, text):
    return [t for s in story.sentences for t in s.tokens if t.text == text]


@pytest.mark.needs_model
def test_personnages_detectes():
    story = annotate_story(STORY, PROVIDER, known_characters=["Max"])
    assert {c.id for c in story.characters} == {"max", "loup"}


@pytest.mark.needs_model
def test_pronoms_relies_au_bon_personnage():
    story = annotate_story(STORY, PROVIDER, known_characters=["Max"])
    il_1, il_2 = tokens(story, "Il")
    assert il_1.character_id == "max"  # « Il rencontre le loup »
    assert il_2.character_id == "loup"  # « Il est content », après « Le loup mange »


@pytest.mark.needs_model
def test_mot_ambigu_marque_a_valider():
    story = annotate_story(STORY, PROVIDER, known_characters=["Max"])
    (avocat,) = tokens(story, "avocat")
    assert len(avocat.candidates) == 2
    assert avocat.to_validate
    (foret,) = tokens(story, "forêt")
    assert foret.pictogram.id == 3 and not foret.to_validate


def test_baseline_sans_candidat():
    assert BaselineDisambiguator().choose("chat", "Le chat dort.", []) == (None, 0.0)


@pytest.mark.needs_model
def test_autres_noms_du_personnage():
    story = annotate_story(
        "Blanquette va dans la montagne. La petite chèvre est heureuse.",
        PROVIDER,
        known_characters=["Blanquette: chèvre"],
    )
    (chevre,) = tokens(story, "chèvre")
    assert chevre.character_id == "blanquette"


@pytest.mark.needs_model
def test_pluriel_et_pronom_complement():
    story = annotate_story(
        "Ruset sort du terrier. Les renardeaux le suivent. Ils courent autour du terrier.",
        PROVIDER,
        known_characters=["Ruset: renard", "renardeaux: renardeau"],
    )
    (le,) = tokens(story, "le")
    (ils,) = tokens(story, "Ils")
    assert le.character_id == "ruset"
    assert ils.character_id == "renardeaux"


@pytest.mark.needs_model
def test_il_impersonnel_ignore():
    story = annotate_story(
        "Monsieur Seguin aime sa chèvre. Elle a tout ce qu'il faut.",
        PROVIDER,
        known_characters=["Monsieur Seguin"],
    )
    (il,) = tokens(story, "il")
    assert il.character_id is None


def test_nettoyage_ocr():
    from pictostory.ocr import clean_text

    assert clean_text("Les renar-\ndeaux le\nsuivent.\n\nIls courent.") == (
        "Les renardeaux le suivent.\n\nIls courent."
    )


@pytest.mark.needs_model
@pytest.mark.parametrize(
    "phrase, pronom",
    [
        ("Lucas la boit sans rien dire.", "la"),
        ("Tom le lance très haut.", "le"),
        ("Leur père les surveille.", "les"),
        ("Sami l'aide à se relever.", "l'"),
        ("Lila le caresse doucement.", "le"),
        ("Nina la goûte tout de suite.", "la"),
        ("Papa le gonfle.", "le"),
        ("Pirate la garde entre ses pattes.", "la"),
    ],
)
def test_pronom_complement_corrige(phrase, pronom):
    from pictostory.nlp import fix_object_pronouns, load_nlp

    nlp = load_nlp()
    doc = nlp(phrase)
    fixed = fix_object_pronouns(doc, nlp)
    assert [doc[i].text for i in fixed] == [pronom]
    assert doc[fixed[0]].pos_ == "PRON"
    assert doc[fixed[0] + 1].pos_ in {"VERB", "AUX"}


@pytest.mark.needs_model
@pytest.mark.parametrize(
    "phrase", ["Tom le lion dort.", "Lila mange la pomme.", "Lila la sorcière."]
)
def test_article_laisse_tel_quel(phrase):
    from pictostory.nlp import fix_object_pronouns, load_nlp

    nlp = load_nlp()
    assert fix_object_pronouns(nlp(phrase), nlp) == []


@pytest.mark.needs_model
def test_pronom_complement_ne_designe_pas_le_sujet():
    story = annotate_story(
        "Hugo tombe. Sami l'aide à se relever.",
        PROVIDER,
        known_characters=["Hugo", "Sami"],
    )
    (l_,) = tokens(story, "l'")
    assert l_.character_id == "hugo"


@pytest.mark.needs_model
def test_pronom_sur_ou_a_verifier():
    from pictostory.annotate import annotate_story
    from pictostory.pictograms import InMemoryProvider

    story = annotate_story(
        "Maël regarde les étoiles. Il les compte. Tom et Hugo jouent. Il rit.",
        InMemoryProvider(),
        known_characters=["Maël", "Tom", "Hugo"],
    )
    toks = [t for s in story.sentences for t in s.tokens]
    les = next(t for t in toks if t.text == "les" and t.pos == "PRON")
    assert les.reference_sure and les.referent == "étoile"
    il = [t for t in toks if t.text == "Il"][-1]
    assert il.reference_sure is False  # Tom ou Hugo : l'enseignant vérifie
    assert set(il.reference_options) >= {"tom", "hugo"}


@pytest.mark.needs_model
def test_l_enseignant_corrige_un_pronom():
    from pictostory.annotate import annotate_story
    from pictostory.pictograms import InMemoryProvider

    story = annotate_story("Tom et Hugo jouent. Il rit.", InMemoryProvider(), known_characters=["Tom", "Hugo"])
    s, t = next((i, j) for i, s in enumerate(story.sentences) for j, t in enumerate(s.tokens) if t.text == "Il")
    tok = story.validate_reference(s, t, "hugo")
    assert tok.character_id == "hugo" and tok.reference_sure


def test_l_enseignant_dit_il_ou_elle():
    from pictostory.nlp import KnownCharacter, load_nlp

    k = KnownCharacter.parse("Flamme (il): dragon")
    assert (k.name, k.aliases, k.gender) == ("Flamme", ["dragon"], "Masc")
    assert KnownCharacter.parse("Mamie Rose").gender is None
    # Sans « (il) » ni « (elle) » : le genre du nom commun donné.
    k = KnownCharacter.parse("Tortue: tortue").with_gender_from_aliases(load_nlp())
    assert k.gender == "Fem"


def test_le_genre_donne_par_l_enseignant_passe_avant():
    story = annotate_story("Flamme crache du feu. Elle a peur.", InMemoryProvider(), known_characters=["Flamme (il)"])
    assert story.characters[0].gender == "Masc"
