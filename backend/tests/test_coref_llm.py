import re

import pytest

from pictostory.annotate import annotate_story
from pictostory.coref_llm import OllamaLLM
from pictostory.pictograms import InMemoryProvider


class FakeLLM:
    """Répond comme le ferait un bon LLM, en cherchant le choix qui contient `answers[mot clé]`."""

    def __init__(self, answers: dict[str, str]):
        self.answers = answers
        self.prompts: list[str] = []

    def choose(self, prompt: str, n_choices: int) -> int | None:
        self.prompts.append(prompt)
        if "remplace :" in prompt:  # 1re question : être vivant ou chose ?
            wanted = next((w for c, w in self.answers.items() if c in prompt), None)
            if wanted is None or wanted not in prompt.split("Dans la dernière")[0]:
                return None  # pas d'avis
            return 1 if wanted[:1].isupper() else 2
        for clue, wanted in self.answers.items():
            if clue in prompt:
                for line in prompt.splitlines():
                    m = re.match(r"(\d+)\. (.*)", line)
                    if m and wanted in m.group(2):
                        return int(m.group(1))
        return None  # pas d'avis : on garde les règles


def tokens(story, text):
    return [t for s in story.sentences for t in s.tokens if t.text == text]


TEXT = "Blanquette mange. Et quelle herbe ! Elle est savoureuse."


@pytest.mark.needs_model
def test_llm_relie_un_pronom_a_une_chose():
    llm = FakeLLM({"[[Elle]] est savoureuse": "herbe"})
    story = annotate_story(TEXT, InMemoryProvider(), known_characters=["Blanquette"], llm=llm)
    (elle,) = tokens(story, "Elle")
    assert elle.character_id is None
    assert elle.referent == "herbe"
    assert "1. personne ou un animal" in llm.prompts[0].replace("une personne", "personne")


@pytest.mark.needs_model
def test_sans_reponse_du_llm_on_garde_les_regles():
    story = annotate_story(TEXT, InMemoryProvider(), known_characters=["Blanquette"], llm=FakeLLM({}))
    (elle,) = tokens(story, "Elle")
    assert elle.character_id == "blanquette"


@pytest.mark.needs_model
def test_je_dans_un_dialogue_est_celui_qui_parle():
    text = "Un soir, Blanquette dit à monsieur Seguin :\n- Je veux aller dans la montagne."
    story = annotate_story(
        text, InMemoryProvider(), known_characters=["Blanquette", "monsieur Seguin"]
    )
    (je,) = tokens(story, "Je")
    assert je.character_id == "blanquette"


def test_ollama_absent_ne_bloque_pas():
    llm = OllamaLLM(url="http://127.0.0.1:9", timeout=0.5)
    assert llm.choose("question", 3) is None


@pytest.mark.needs_model
def test_sens_general_ne_remplace_pas_un_personnage_trouve():
    text = "Ruset sort du terrier. Les renardeaux le suivent."
    llm = FakeLLM({"[[le]]": "sens général"})
    story = annotate_story(
        text, InMemoryProvider(), known_characters=["Ruset", "renardeaux: renardeau"], llm=llm
    )
    (le,) = tokens(story, "le")
    assert le.character_id == "ruset"


@pytest.mark.needs_model
def test_on_n_est_pas_soumis_au_llm():
    llm = FakeLLM({"[[on]]": "Blanquette"})
    story = annotate_story(
        "Blanquette regarde la montagne. Comme on doit être bien là-haut !",
        InMemoryProvider(),
        known_characters=["Blanquette"],
        llm=llm,
    )
    (on,) = tokens(story, "on")
    assert on.character_id is None
    assert not any("[[on]]" in p for p in llm.prompts)


def test_erreur_ollama_comptee_et_mode_processeur():
    import httpx

    sent = []

    def handler(request):
        sent.append(request.content)
        return httpx.Response(500, text="CUDA error: unsupported toolchain")

    llm = OllamaLLM(cpu_only=True)
    llm.client = httpx.Client(transport=httpx.MockTransport(handler))
    assert llm.choose("question", 3) is None
    assert llm.calls == 1 and "CUDA" in llm.errors[0]
    assert b'"num_gpu": 0' in sent[0] or b'"num_gpu":0' in sent[0]
    assert llm.summary().endswith("0/1 réponses utilisables")


@pytest.mark.needs_model
def test_nom_compose_et_antecedent_lointain_proposes():
    llm = FakeLLM({"[[le]] perdre": "bateau", "[[Il]] est rouge": "cerf-volant"})
    annotate_story(
        "Sacha pose un petit bateau sur l'eau. Il flotte bien. Le vent le pousse vers le milieu. "
        "Sacha a peur de le perdre. Mila fabrique un cerf-volant. Il est rouge.",
        InMemoryProvider(),
        known_characters=["Sacha", "Mila"],
        llm=llm,
    )
    perdre = next(p for p in llm.prompts if "[[le]] perdre" in p and "« " in p)
    assert "« bateau »" in perdre
    rouge = next(p for p in llm.prompts if "[[Il]] est rouge" in p and "« " in p)
    assert "« cerf-volant »" in rouge
    assert "« - »" not in rouge


@pytest.mark.needs_model
def test_genre_du_prenom_par_l_accord():
    story = annotate_story("Jade et Chloé sont sœurs.", InMemoryProvider(), known_characters=["Jade", "Chloé"])
    assert {c.id: c.gender for c in story.characters}["chloé"] == "Fem"
