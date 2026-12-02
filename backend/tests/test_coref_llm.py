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
    assert "1. Blanquette est savoureuse." in llm.prompts[0]
    assert "2. L'herbe est savoureuse." in llm.prompts[0]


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
@pytest.mark.parametrize(
    "texte, pronom, groupe, attendu",
    [
        ("Tom trouve un ballon. Il est tout neuf.", "Il", "le ballon", "Le ballon est tout neuf."),
        ("Adam a un vélo. Papa le gonfle.", "le", "le vélo", "Papa gonfle le vélo."),
        ("Léo a des bottes. Léo les retire devant la porte.", "les", "les bottes", "Léo retire les bottes devant la porte."),
        ("Paul fait un bonhomme. Il lui met une carotte.", "lui", "le bonhomme", "Il met au bonhomme une carotte."),
        ("Maël regarde les étoiles. On dit qu'elles sont loin.", "elles", "les étoiles", "On dit que les étoiles sont loin."),
    ],
)
def test_phrase_reecrite_pour_le_llm(texte, pronom, groupe, attendu):
    import spacy
    from pictostory.coref_llm import substitute
    from pictostory.nlp import DEFAULT_MODEL, fix_object_pronouns

    nlp = spacy.load(DEFAULT_MODEL)
    doc = nlp(texte)
    fix_object_pronouns(doc, nlp)
    tok = [t for t in doc if t.text == pronom][-1]
    assert substitute(doc, tok, groupe) == attendu


def test_article_defini():
    from pictostory.coref_llm import definite

    assert definite("eau", "Fem", "Sing") == "l'eau"
    assert definite("tarte", "Fem", "Sing") == "la tarte"
    assert definite("bottes", "Fem", "Plur") == "les bottes"
