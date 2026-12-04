import pytest

from pictostory.annotate import annotate_story
from pictostory.ontology import constraints, expand, nouns, possible
from pictostory.pictograms import InMemoryProvider


def test_donnees_chargees():
    assert "ALIMENT" in nouns()["tarte"]
    assert "OBJET" in nouns()["vélo"]
    assert ("délicieux", "N") in constraints()


def test_groupes():
    assert expand("ANIME") == {"PERSONNE", "ANIMAL"}
    assert possible(None, expand("ALIMENT"))  # nom inconnu : on ne retire rien
    assert not possible(frozenset({"PERSONNE"}), expand("ALIMENT"))


@pytest.mark.needs_model
def test_un_personnage_n_est_pas_tout_neuf():
    story = annotate_story("Tom trouve un ballon. Il est tout neuf.", InMemoryProvider(), known_characters=["Tom"])
    il = [t for s in story.sentences for t in s.tokens if t.text == "Il"][0]
    assert il.character_id is None


class First:
    def __init__(self):
        self.prompts = []

    def choose(self, prompt, n):
        self.prompts.append(prompt)
        return 1


@pytest.mark.needs_model
def test_un_seul_choix_possible_sans_llm():
    llm = First()
    story = annotate_story(
        "Adam reçoit un vélo pour son anniversaire. Papa le gonfle.",
        InMemoryProvider(),
        known_characters=["Adam", "Papa"],
        llm=llm,
    )
    le = [t for s in story.sentences for t in s.tokens if t.text == "le"][-1]
    assert le.referent == "vélo"
    assert not any("[[le]] gonfle" in p for p in llm.prompts)


@pytest.mark.needs_model
def test_l_ontologie_suffit_quand_un_seul_choix_reste():
    llm = First()
    story = annotate_story(
        "Blanquette mange. Et quelle herbe ! Elle est savoureuse.",
        InMemoryProvider(),
        known_characters=["Blanquette"],
        llm=llm,
    )
    elle = [t for s in story.sentences for t in s.tokens if t.text == "Elle"][0]
    assert elle.referent == "herbe"
    assert llm.prompts == []


@pytest.mark.needs_model
def test_un_personnage_ne_se_mange_pas():
    from pictostory.ontology import character_categories
    from pictostory.models import Character

    assert character_categories(Character(id="maman", name="Maman"), []) == {"PERSONNE"}
    assert "ANIMAL" in character_categories(Character(id="ruset", name="Ruset", aliases=["renard"]), [])
