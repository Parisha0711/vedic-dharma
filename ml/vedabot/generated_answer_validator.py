import re
import unicodedata


STOPWORDS = {
    "a", "an", "and", "are", "as",
    "at", "be", "because", "been",
    "being", "but", "by", "can",
    "could", "did", "do", "does",
    "for", "from", "had", "has",
    "have", "how", "i", "if",
    "in", "is", "it", "its",
    "may", "me", "more", "not",
    "of", "on", "one", "or",
    "our", "so", "that", "the",
    "their", "them", "there",
    "these", "they", "this",
    "those", "to", "us", "was",
    "we", "were", "what", "when",
    "where", "which", "who", "why",
    "will", "with", "would",
    "you", "your",
}


# Religious concepts that Qwen must NOT import from
# generic training knowledge unless the actual evidence
# contains them.
RISKY_TERMS = {
    "avatar",
    "avatars",
    "bhagavan",
    "deity",
    "deities",
    "manifestation",
    "manifestations",
    "chakra",
    "chakras",
    "hinduism",
    "hindu",
    "incarnation",
    "incarnations",
    "kundalini",
    "moksha",
    "preserver",
    "reincarnation",
    "shiva",
    "trinity",
    "vishnu",
}


RISKY_PHRASES = {
    "four vedas",
    "one of the four vedas",
    "creation preservation destruction",
    "creation, preservation and destruction",
    "supreme deity",
    "a represents creation",
    "u represents preservation",
    "m represents destruction",
    "a-u-m",
    "god of",
                "god of fire",
    "fire god",
    "other deities",
    "human consciousness",
    "divine manifestation",
    "divine manifestations",
    "spiritual manifestation",
}


NUMBER_WORDS = {
    0: "zero",
    1: "one",
    2: "two",
    3: "three",
    4: "four",
    5: "five",
    6: "six",
    7: "seven",
    8: "eight",
    9: "nine",
    10: "ten",
    11: "eleven",
    12: "twelve",
    13: "thirteen",
    14: "fourteen",
    15: "fifteen",
    16: "sixteen",
    17: "seventeen",
    18: "eighteen",
    19: "nineteen",
    20: "twenty",
    30: "thirty",
    40: "forty",
    50: "fifty",
    60: "sixty",
    70: "seventy",
    80: "eighty",
    90: "ninety",
    100: "one hundred",
}


def fold(value):
    text = unicodedata.normalize(
        "NFKD",
        str(value or ""),
    )

    text = "".join(
        c
        for c in text
        if not unicodedata.combining(c)
    )

    text = text.casefold()

    text = re.sub(
        r"[^\w\s]",
        " ",
        text,
    )

    return re.sub(
        r"\s+",
        " ",
        text,
    ).strip()


def tokens(value):
    return {
        token
        for token in fold(value).split()
        if (
            len(token) >= 3
            and token not in STOPWORDS
        )
    }


def number_word(number):
    try:
        value = int(number)
    except Exception:
        return None

    if value in NUMBER_WORDS:
        return NUMBER_WORDS[value]

    if 21 <= value <= 99:
        tens = (value // 10) * 10
        units = value % 10

        if (
            tens in NUMBER_WORDS
            and units in NUMBER_WORDS
        ):
            return (
                NUMBER_WORDS[tens]
                + " "
                + NUMBER_WORDS[units]
            )

    return None


class GeneratedAnswerValidator:

    NUMBER_RE = re.compile(
        r"\b\d+\b"
    )

    REFERENCE_RE = re.compile(
        r"\b(?:rig|rg|yajur|sama|atharva)"
        r"(?:veda)?\s+\d+(?:[.:\-]\d+)+",
        flags=re.IGNORECASE,
    )

    QUOTE_RE = re.compile(
        r'["“](.+?)["”]'
    )

    def validate(
        self,
        answer,
        evidence,
    ):

        answer = str(
            answer or ""
        ).strip()

        if not answer:
            return {
                "accepted": False,
                "reason": "empty_answer",
            }

        if not evidence:
            return {
                "accepted": False,
                "reason": "no_evidence",
            }

        evidence_text = " ".join(
            str(
                row.get(
                    "text",
                    "",
                )
            )
            + " "
            + str(
                row.get(
                    "source",
                    "",
                )
            )
            for row in evidence[:5]
        )

        evidence_folded = fold(
            evidence_text
        )

        answer_folded = fold(
            answer
        )

        evidence_tokens = tokens(
            evidence_text
        )

        answer_tokens = tokens(
            answer
        )

        # -------------------------------------------
        # 1. Block imported religious concepts.
        # -------------------------------------------

        for term in RISKY_TERMS:

            if (
                re.search(
                    rf"\b{re.escape(term)}\b",
                    answer_folded,
                )
                and not re.search(
                    rf"\b{re.escape(term)}\b",
                    evidence_folded,
                )
            ):
                return {
                    "accepted": False,
                    "reason":
                        f"unsupported_term:{term}",
                }

        for phrase in RISKY_PHRASES:

            if (
                fold(phrase)
                in answer_folded
                and fold(phrase)
                not in evidence_folded
            ):
                return {
                    "accepted": False,
                    "reason":
                        f"unsupported_phrase:{phrase}",
                }

        # -------------------------------------------
        # 2. Verse/source references must exist.
        # -------------------------------------------

        for reference in (
            self.REFERENCE_RE.findall(
                answer
            )
        ):

            if (
                fold(reference)
                not in evidence_folded
            ):
                return {
                    "accepted": False,
                    "reason":
                        "unsupported_reference",
                }

        # -------------------------------------------
        # 3. Numbers must exist numerically OR in
        #    written form in the evidence.
        #
        #    This allows:
        #       evidence: "one hundred"
        #       answer:   "100"
        # -------------------------------------------

        evidence_numbers = set(
            self.NUMBER_RE.findall(
                evidence_text
            )
        )

        for number in (
            self.NUMBER_RE.findall(
                answer
            )
        ):

            if number in evidence_numbers:
                continue

            written = number_word(
                number
            )

            if (
                written
                and fold(written)
                in evidence_folded
            ):
                continue

            return {
                "accepted": False,
                "reason":
                    f"unsupported_number:{number}",
            }

        # -------------------------------------------
        # 4. Long direct quotes must originate from
        #    retrieved evidence.
        # -------------------------------------------

        for quote in (
            self.QUOTE_RE.findall(
                answer
            )
        ):

            if (
                len(
                    quote.split()
                ) >= 5
                and fold(quote)
                not in evidence_folded
            ):
                return {
                    "accepted": False,
                    "reason":
                        "unsupported_quote",
                }

        # -------------------------------------------
        # 4B. SOURCE IDENTITY GUARD
        # -------------------------------------------

        sources = " ".join(
            str(
                row.get(
                    "source",
                    "",
                )
            )
            for row in evidence[:5]
        )

        source_folded = fold(
            sources
        )

        # Samaveda evidence must not be renamed
        # Rigveda merely because a cross-reference
        # such as "(Rg. ...)" appears in the text.
        if (
            "samaveda" in source_folded
            and "rigveda" not in source_folded
        ):
            bad_rig_labels = (
                "rig veda",
                "rigveda",
                "rg veda",
            )

            for label in bad_rig_labels:
                if label in answer_folded:
                    return {
                        "accepted": False,
                        "reason":
                            "source_confusion:"
                            "samaveda_to_rigveda",
                    }

        if (
            "satyarth prakash"
            in source_folded
        ):
            bad_primary_labels = (
                "in the veda",
                "in the vedas",
                "vedic scripture states",
                "the vedas state",
            )

            for label in bad_primary_labels:
                if label in answer_folded:
                    return {
                        "accepted": False,
                        "reason":
                            "source_confusion:"
                            "commentary_as_veda",
                    }

        if (
            "vedkijyoti"
            in source_folded
        ):
            bad_primary_labels = (
                "the vedas state",
                "the vedas prescribe",
                "in the vedas",
                "according to the vedas",
                "vedic texts state",
            )

            for label in bad_primary_labels:
                if label in answer_folded:
                    return {
                        "accepted": False,
                        "reason":
                            "source_confusion:"
                            "secondary_as_primary",
                    }

        # -------------------------------------------
        # 5. Require meaningful lexical connection.
        #
        #    We deliberately DO NOT treat every
        #    capitalised word as an entity anymore.
        # -------------------------------------------

        if answer_tokens:

            overlap = (
                answer_tokens
                & evidence_tokens
            )

            coverage = (
                len(overlap)
                / len(answer_tokens)
            )

            if (
                len(overlap) < 2
                or coverage < 0.10
            ):
                return {
                    "accepted": False,
                    "reason":
                        "weak_evidence_traceability",
                    "coverage":
                        round(
                            coverage,
                            3,
                        ),
                }

        return {
            "accepted": True,
            "reason":
                "grounded_natural_answer",
            "answer":
                answer,
        }
