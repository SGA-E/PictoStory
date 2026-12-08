from pictostory.nlp import fix_verb_lemmas, load_nlp
from pictostory.pictograms import filter_by_pos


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
