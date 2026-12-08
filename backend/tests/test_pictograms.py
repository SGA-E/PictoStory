from pictostory.nlp import fix_verb_lemmas, load_nlp
from pictostory.models import Pictogram
from pictostory.pictograms import ChainedProvider, GlobalSymbolsProvider, InMemoryProvider, filter_by_pos, lemma_variants


def item(id, *keywords):
    return {"_id": id, "keywords": [{"keyword": k, "type": t} for k, t in keywords]}


def test_adjectif_ecarte_le_nom_et_le_chiffre():
    haut = [item(39702, ("haut", 2), ("top", 2)), item(39778, ("haut", 4), ("grand", 4))]
    assert [i["_id"] for i in filter_by_pos(haut, "haut", "ADJ")] == [39778]
    neuf = [item(2635, ("9", 4), ("neuf", 4)), item(4705, ("nouveau", 4), ("neuf", 4))]
    assert [i["_id"] for i in filter_by_pos(neuf, "neuf", "ADJ")] == [4705]


def test_sans_correspondance_on_garde_tout():
    items = [item(1, ("ballon", 2))]
    assert filter_by_pos(items, "ballon", "VERB") == items
    assert filter_by_pos(items, "ballon", None) == items


def test_lemme_de_verbe_corrige():
    nlp = load_nlp()
    doc = nlp("Hugo tombe de la balançoire.")
    fix_verb_lemmas(doc, nlp)
    assert doc[1].lemma_ == "tomber"


def test_nom_lu_apres_un_pronom_redevient_verbe():
    nlp = load_nlp()
    for text, i, lemma in (("Il flotte au milieu des nénuphars.", 1, "flotter"), ("Inès le nettoie le samedi.", 2, "nettoyer")):
        doc = nlp(text)
        fix_verb_lemmas(doc, nlp)
        assert (doc[i].pos_, doc[i].lemma_) == ("VERB", lemma)
    doc = nlp("Elle a la flotte.")
    fix_verb_lemmas(doc, nlp)
    assert doc[3].pos_ == "NOUN"


def test_autres_formes_essayees():
    assert lemma_variants("enfuir", "VERB") == ["s'enfuir"]
    assert lemma_variants("relever", "VERB") == ["se relever"]
    assert lemma_variants("gentille", "NOUN") == ["gentil"]
    assert lemma_variants("dorée", "ADJ") == ["doré"]


def label(id, set_id, text, pos="noun", url="https://globalsymbols.com/x.png"):
    return {"text": text, "picto": {"id": id, "symbolset_id": set_id, "part_of_speech": pos, "image_url": url}}


def test_banque_de_secours_etiquette_exacte(tmp_path, monkeypatch):
    provider = GlobalSymbolsProvider(cache_dir=tmp_path)
    labels = [
        label(1, 16, "soir"),  # Blissymbolics : écarté
        label(2, 81, "Soir"),  # Sclera
        label(3, 13, "soir du sabbat"),  # étiquette différente : écarté
        label(4, 205, "Soir, soirée"),  # Mulberry : passe devant Sclera
        label(5, 13, "soir", pos="verb"),  # mauvaise catégorie : écarté
    ]
    monkeypatch.setattr(provider, "_fetch", lambda query: labels)
    found = provider.search("soir", "NOUN")
    assert [p.id for p in found] == [4, 2]
    assert found[0].source == "globalsymbols"
    assert found[0].credit == "Mulberry Additional Symbols"
    assert found[0].image_url == "https://globalsymbols.com/x.png"


def test_chaine_arasaac_puis_secours():
    arasaac = InMemoryProvider({"chat": [Pictogram(id=1, keywords=["chat"])]})
    secours = InMemoryProvider({"chat": [Pictogram(id=9, keywords=["chat"], source="globalsymbols")],
                                "soir": [Pictogram(id=8, keywords=["soir"], source="globalsymbols")]})
    chain = ChainedProvider([arasaac, secours])
    assert [p.id for p in chain.search("chat")] == [1]
    assert [p.id for p in chain.search("soir")] == [8]
    assert chain.search("nénuphar") == []


def test_image_d_une_autre_banque_toujours_a_verifier():
    from pictostory.annotate import annotate_story

    provider = InMemoryProvider({"soir": [Pictogram(id=8, keywords=["soir"], source="globalsymbols")]})
    story = annotate_story("Le soir tombe.", provider)
    soir = next(t for s in story.sentences for t in s.tokens if t.text == "soir")
    assert soir.pictogram.id == 8
    assert soir.to_validate


def test_le_sens_principal_passe_devant(tmp_path):
    import json

    from pictostory.pictograms import ArasaacProvider

    provider = ArasaacProvider(cache_dir=tmp_path)
    data = [item(5973, ("raconter", 3), ("lire", 3)), item(7141, ("lire", 3))]
    (tmp_path / "fr_lire.json").write_text(json.dumps(data), encoding="utf-8")
    assert [p.id for p in provider.search("lire", "VERB")] == [7141, 5973]
    data = [item(38258, ("peur de la guerre", 2), ("avoir peur", 3)), item(39668, ("avoir peur", 3))]
    (tmp_path / "fr_avoir_peur.json").write_text(json.dumps(data), encoding="utf-8")
    assert [p.id for p in provider.search_phrase("avoir peur")] == [39668, 38258]


def test_index_hors_connexion(tmp_path):
    import gzip
    import json

    from pictostory.pictograms import OfflineArasaacProvider

    index = [
        {"_id": 1, "keywords": [{"keyword": "Lire", "type": 3}], "categories": []},
        {"_id": 2, "keywords": [{"keyword": "raconter", "type": 3}, {"keyword": "lire", "type": 3}], "categories": []},
        {"_id": 3, "keywords": [{"keyword": "avoir peur", "type": 3}], "categories": []},
    ]
    path = tmp_path / "index.json.gz"
    with gzip.open(path, "wt", encoding="utf-8") as f:
        json.dump(index, f)
    provider = OfflineArasaacProvider(path)
    assert [p.id for p in provider.search("lire", "VERB")] == [1, 2]
    assert [p.id for p in provider.search_phrase("avoir  peur")] == [3]
    assert provider.search("dragon", "NOUN") == []


def test_index_fourni_avec_l_appli():
    from pictostory.pictograms import OfflineArasaacProvider

    assert OfflineArasaacProvider().search("chat", "NOUN")
