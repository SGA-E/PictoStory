"""Structures de données échangées entre le pipeline et l'application.

Elles reprennent les classes de l'ontologie : Histoire, Phrase, Token,
Personnage, Mention et Pictogramme.
"""

from __future__ import annotations

from dataclasses import asdict, dataclass, field


@dataclass
class Pictogram:
    """Un pictogramme candidat pour un mot."""

    id: int
    keywords: list[str]
    source: str = "arasaac"  # « arasaac » ou « globalsymbols » (banque de secours)
    url: str = ""  # adresse de l'image, pour les banques autres qu'ARASAAC
    credit: str = ""  # nom de la banque d'origine (ex. « Mulberry Symbols »), pour les crédits
    categories: list[str] = field(default_factory=list)  # thèmes ARASAAC, en anglais (« football », « family »)

    @property
    def image_url(self) -> str:
        if self.source == "arasaac":
            return f"https://static.arasaac.org/pictograms/{self.id}/{self.id}_500.png"
        return self.url


@dataclass
class Character:
    """Un personnage de l'histoire, avec un identifiant stable."""

    id: str
    name: str
    gender: str | None = None  # "Masc", "Fem" ou None
    number: str | None = None  # "Sing", "Plur" ou None
    aliases: list[str] = field(default_factory=list)  # autres noms : « chèvre », « coureuse »


@dataclass
class Token:
    """Un mot de l'histoire tel qu'il sera affiché à l'enfant."""

    text: str
    lemma: str
    pos: str
    pictogram: Pictogram | None = None
    candidates: list[Pictogram] = field(default_factory=list)
    confidence: float = 0.0
    to_validate: bool = False
    character_id: str | None = None  # renseigné si le mot désigne un personnage
    referent: str | None = None  # pronom qui renvoie à une chose : lemme du nom (« herbe »)
    # Pour un pronom : l'application est-elle sûre de ce qu'il désigne ? Sinon
    # l'enseignant le vérifie, en choisissant parmi `reference_options`.
    reference_sure: bool | None = None
    reference_options: list[str] = field(default_factory=list)
    reference_agreement: bool = False  # les règles et le LLM ont donné la même réponse


@dataclass
class Sentence:
    text: str
    tokens: list[Token]


@dataclass
class Story:
    sentences: list[Sentence]
    characters: list[Character]

    def to_dict(self) -> dict:
        return asdict(self)

    def validate_reference(self, sentence: int, token: int, choice: str | None) -> Token:
        """L'enseignant choisit ce que désigne un pronom : un personnage, un nom, ou rien (None)."""
        tok = self.sentences[sentence].tokens[token]
        ids = {c.id for c in self.characters}
        tok.character_id = choice if choice in ids else None
        tok.referent = choice if choice is not None and choice not in ids else None
        tok.reference_sure = True
        return tok
