import re
import unicodedata


def fold_text(value):
    text = unicodedata.normalize(
        "NFKD",
        str(value or ""),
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
        r"[^\w\s]",
        " ",
        text,
        flags=re.UNICODE,
    )

    return re.sub(
        r"\s+",
        " ",
        text,
    ).strip()


STOPWORDS = {
    "a",
    "an",
    "and",
    "are",
    "as",
    "at",
    "be",
    "by",
    "can",
    "do",
    "does",
    "for",
    "from",
    "how",
    "i",
    "in",
    "is",
    "it",
    "me",
    "of",
    "on",
    "or",
    "the",
    "this",
    "to",
    "what",
    "when",
    "where",
    "which",
    "who",
    "why",
    "with",
    "you",
    "your",

    # Generic action words should not count
    # as evidence of topical grounding.
    "use",
    "uses",
    "used",
    "using",
    "change",
    "changing",
    "cook",
    "cooking",
    "explain",
    "explaining",
    "tell",
    "show",
    "give",
    "make",
    "making",
}


class GroundingValidator:
    """
    Checks whether retrieved evidence is strong
    enough to support a grounded answer.

    This validator does not generate content.
    """

    def _tokens(
        self,
        text,
    ):
        return {
            token
            for token
            in fold_text(
                text
            ).split()
            if (
                len(token) >= 3
                and token
                not in STOPWORDS
            )
        }


    def validate(
        self,
        question,
        results,
    ):
        if not results:
            return {
                "accepted": False,
                "reason": "no_results",
                "overlap": 0.0,
            }

        best = results[0]

        evidence = str(
            best.get(
                "text",
                "",
            )
            or ""
        )

        if not evidence.strip():
            return {
                "accepted": False,
                "reason": "empty_evidence",
                "overlap": 0.0,
            }

        question_tokens = (
            self._tokens(
                question
            )
        )

        evidence_tokens = (
            self._tokens(
                evidence
            )
        )

        if not question_tokens:
            return {
                "accepted": True,
                "reason": "no_query_terms",
                "overlap": 1.0,
            }

        overlap_count = len(
            question_tokens
            & evidence_tokens
        )

        overlap = (
            overlap_count
            / len(
                question_tokens
            )
        )

        retrieval_score = float(
            best.get(
                "score",
                0.0,
            )
            or 0.0
        )

        neural_score = (
            best.get(
                "neural_rank_score"
            )
        )

        # Require at least some lexical support.
        if overlap_count == 0:
            return {
                "accepted": False,
                "reason": "no_term_overlap",
                "overlap": overlap,
                "retrieval_score":
                    retrieval_score,
                "neural_score":
                    neural_score,
            }

        # Very weak lexical retrieval should not
        # become a confident religious answer.
        if (
            retrieval_score < 0.03
            and overlap < 0.20
        ):
            return {
                "accepted": False,
                "reason": "weak_retrieval",
                "overlap": overlap,
                "retrieval_score":
                    retrieval_score,
                "neural_score":
                    neural_score,
            }

        return {
            "accepted": True,
            "reason": "supported",
            "overlap": overlap,
            "retrieval_score":
                retrieval_score,
            "neural_score":
                neural_score,
        }
