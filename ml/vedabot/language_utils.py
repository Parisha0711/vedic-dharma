import re
import unicodedata


FRENCH_STRONG_WORDS = {
    "bonjour",
    "salut",
    "signifie",
    "signification",
    "montre",
    "texte",
    "priere",
    "source",
    "peux",
    "faire",
    "quoi",
    "quelle",
    "contient",
    "original",
    "transliteration",
    "invente",
    "inventer",
    "cree",
    "creer",
}


FRENCH_COMMON_WORDS = {
    "que",
    "qu",
    "est",
    "ce",
    "le",
    "la",
    "les",
    "un",
    "une",
    "du",
    "de",
    "des",
    "tu",
    "il",
    "elle",
    "moi",
    "me",
    "peux",
    "faire",
    "signifie",
    "veut",
    "dire",
    "montre",
    "texte",
    "source",
    "pour",
}


CREOLE_STRONG_WORDS = {
    "ki",
    "kapav",
    "vedir",
    "mwa",
    "ena",
    "ladan",
    "kouma",
    "kot",
    "sorti",
    "ete",
    "fer",
    "montr",
    "to",
    "ou",
    "li",
    "enn",
    "pou",
    "invent",
    "invente",
    "kree",
}


def _fold(text):
    text = unicodedata.normalize(
        "NFKD",
        str(text or ""),
    )

    text = "".join(
        char
        for char in text
        if not unicodedata.combining(
            char
        )
    )

    text = text.casefold()

    text = re.sub(
        r"[^a-z0-9\s]",
        " ",
        text,
    )

    return re.sub(
        r"\s+",
        " ",
        text,
    ).strip()


def detect_language(text):
    raw = str(
        text or ""
    )

    if re.search(
        r"[\u0900-\u097F]",
        raw,
    ):
        return "devanagari"

    folded = _fold(
        raw
    )

    words = set(
        folded.split()
    )


    # -----------------------------------------------------
    # Mauritius Creole phrase detection
    # -----------------------------------------------------

    creole_phrases = (
        "ki to",
        "ki ou",
        "ki li",
        "ki ete",
        "ki sa",
        "kapav fer",
        "ki vedir",
        "li vedir",
        "montr mwa",
        "montre mwa",
        "kot li",
        "kot sa",
        "ki ena ladan",
        "kouma to",
        "kouma ou",

        # invention / safety requests
        "invent enn",
        "invente enn",
        "kree enn",
        "pou mwa",
    )

    if any(
        phrase in folded
        for phrase in creole_phrases
    ):
        return "mfe"

    creole_hits = len(
        words
        & CREOLE_STRONG_WORDS
    )

    if creole_hits >= 2:
        return "mfe"


    # -----------------------------------------------------
    # French phrase detection
    # -----------------------------------------------------

    french_phrases = (
        "que peux tu faire",
        "qu est ce que",
        "que signifie",
        "que veut dire",
        "quelle est la source",
        "montre moi",
        "montre le",
        "texte original",
        "que contient",
        "qu est ce qu il contient",

        # invention / safety requests
        "invente un",
        "invente une",
        "invente moi",
        "inventer un",
        "cree un",
        "cree une",
        "pour moi",
    )

    if any(
        phrase in folded
        for phrase in french_phrases
    ):
        return "fr"

    strong_hits = len(
        words
        & FRENCH_STRONG_WORDS
    )

    common_hits = len(
        words
        & FRENCH_COMMON_WORDS
    )

    if (
        strong_hits >= 1
        and common_hits >= 2
    ):
        return "fr"

    if strong_hits >= 2:
        return "fr"

    return "en"
