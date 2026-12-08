from pictostory.models import Pictogram
from pictostory.wsd import LLMDisambiguator, build_wsd_prompt, describe, group_candidates


def p(id, keywords, categories=()):
    return Pictogram(id=id, keywords=list(keywords), categories=list(categories))


FOOT = p(1, ["ballon", "ballon de foot"], ["sport material", "football"])
AIR = p(2, ["ballon", "montgolfière"], ["aerial transport"])
TOY = p(3, ["ballon"], ["toy"])
TOY_BIS = p(4, ["ballon"], ["toy"])


class FakeLLM:
    def __init__(self, answer):
        self.answer = answer
        self.prompts = []

    def choose(self, prompt, n):
        self.prompts.append((prompt, n))
        return self.answer


def test_description_et_regroupement():
    assert describe(AIR) == "ballon, montgolfière (aerial transport)"
    groups = group_candidates([FOOT, TOY, AIR, TOY_BIS])
    assert [[x.id for x in g] for g in groups] == [[1], [3, 4], [2]]
    same = group_candidates([p(5, ["trouver", "localiser"]), p(6, ["localiser", "trouver"])])
    assert len(same) == 1


def test_question_fermee():
    prompt = build_wsd_prompt("Le ballon retombe dans la mare.", "ballon", group_candidates([FOOT, AIR]))
    assert "Le [[ballon]] retombe" in prompt
    assert "1. ballon, ballon de foot (sport material, football)" in prompt
    assert "3. aucun ne convient" in prompt


def test_accord_avec_arasaac_sur():
    llm = FakeLLM(1)
    picto, confidence = LLMDisambiguator(llm).choose("ballon", "Tom lance le ballon.", [FOOT, AIR], word="ballon")
    assert picto.id == 1 and confidence == 0.9


def test_autre_sens_a_verifier():
    picto, confidence = LLMDisambiguator(FakeLLM(2)).choose("ballon", "Le ballon vole.", [FOOT, AIR], word="ballon")
    assert picto.id == 2 and confidence == 0.5


def test_aucun_ne_convient():
    picto, confidence = LLMDisambiguator(FakeLLM(3)).choose("ballon", "x", [FOOT, AIR])
    assert picto.id == 1 and confidence == 0.0


def test_un_seul_sens_pas_de_question():
    llm = FakeLLM(1)
    picto, confidence = LLMDisambiguator(llm).choose("ballon", "x", [TOY, TOY_BIS])
    assert picto.id == 3 and confidence == 1.0
    assert llm.prompts == []
