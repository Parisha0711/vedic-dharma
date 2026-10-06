import re
import unicodedata


STOPWORDS = {
    "a",
    "an",
    "and",
    "are",
    "as",
    "at",
    "be",
    "been",
    "being",
    "by",
    "can",
    "could",
    "do",
    "does",
    "did",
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
    "that",
    "to",
    "was",
    "were",
    "what",
    "when",
    "where",
    "which",
    "who",
    "why",
    "with",
    "would",
    "you",
    "your",

    # Generic verbs.
    "considered",
    "tell",
    "show",
    "give",
    "explain",
    "use",
    "used",
    "using",
}


ASPECTS = {
    "importance": {
        "query": {
            "important",
            "importance",
            "significant",
            "significance",
        },
        "evidence": {
            "important",
            "importance",
            "significant",
            "significance",
            "essential",
            "prescribed",
        },
    },

    "benefits": {
        "query": {
            "benefit",
            "benefits",
            "advantage",
            "advantages",
            "effect",
            "effects",
        },
        "evidence": {
            "benefit",
            "benefits",
            "advantage",
            "advantages",
            "health",
            "healthy",
            "effect",
            "effects",
            "efficient",
            "wellbeing",
            "wellness",
            "positive",
        },
    },
}


def fold_text(value):
    text = unicodedata.normalize(
        "NFKD",
        str(value or ""),
    )

    text = "".join(
        char
        for char in text
        if not unicodedata.combining(char)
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


class EvidenceSelectionGuardrail:
    """
    Deterministic evidence guardrail.

    Neural ranking remains primary evidence
    ranking, while this layer checks lexical
    coverage and explicit question aspects.
    """

    def _tokens(
        self,
        text,
    ):
        return {
            token
            for token in fold_text(text).split()
            if (
                len(token) >= 3
                and token not in STOPWORDS
            )
        }


    def coverage(
        self,
        question,
        evidence,
    ):
        query_tokens = self._tokens(
            question
        )

        if not query_tokens:
            return 0.0

        evidence_tokens = self._tokens(
            evidence
        )

        return (
            len(
                query_tokens
                & evidence_tokens
            )
            / len(query_tokens)
        )


    def _active_aspects(
        self,
        question,
    ):
        tokens = self._tokens(
            question
        )

        active = []

        for name, config in ASPECTS.items():
            if (
                tokens
                & config["query"]
            ):
                active.append(
                    name
                )

        return active


    def _aspect_matches(
        self,
        evidence,
        active_aspects,
    ):
        evidence_tokens = self._tokens(
            evidence
        )

        matches = []

        for name in active_aspects:
            evidence_terms = (
                ASPECTS[name][
                    "evidence"
                ]
            )

            if (
                evidence_tokens
                & evidence_terms
            ):
                matches.append(
                    name
                )

        return matches


    def rerank(
        self,
        question,
        results,
    ):
        if not results:
            return results

        active_aspects = (
            self._active_aspects(
                question
            )
        )

        enriched = []

        for item in results:
            candidate = dict(
                item
            )

            evidence = candidate.get(
                "text",
                "",
            )

            coverage = self.coverage(
                question,
                evidence,
            )

            aspect_matches = (
                self._aspect_matches(
                    evidence,
                    active_aspects,
                )
            )

            if active_aspects:
                aspect_score = (
                    len(aspect_matches)
                    / len(active_aspects)
                )
            else:
                aspect_score = 0.0

            candidate[
                "query_coverage"
            ] = coverage

            candidate[
                "query_aspects"
            ] = aspect_matches

            candidate[
                "query_aspect_score"
            ] = aspect_score

            enriched.append(
                candidate
            )

        window = enriched[:5]

        # If the question contains explicit
        # semantic aspects such as importance
        # or benefits, prioritize candidates
        # that actually address those aspects.
        if active_aspects:

            window = sorted(
                window,
                key=lambda item: (
                    item.get(
                        "query_aspect_score",
                        0.0,
                    ),
                    item.get(
                        "query_coverage",
                        0.0,
                    ),

                    # When two passages address the
                    # same semantic aspect equally,
                    # defer to the frozen neural
                    # evidence ranker before lexical
                    # retrieval score.
                    float(
                        item.get(
                            "neural_rank_score",
                            -999.0,
                        )
                        or -999.0
                    ),

                    float(
                        item.get(
                            "score",
                            0.0,
                        )
                        or 0.0
                    ),
                ),
                reverse=True,
            )

            return (
                window
                + enriched[5:]
            )

        # Otherwise retain the previous
        # lexical-coverage safeguard.
        top_coverage = enriched[0].get(
            "query_coverage",
            0.0,
        )

        best_coverage = max(
            item.get(
                "query_coverage",
                0.0,
            )
            for item in window
        )

        if (
            best_coverage
            >= top_coverage + 0.25
        ):

            window = sorted(
                window,
                key=lambda item: (
                    item.get(
                        "query_coverage",
                        0.0,
                    ),
                    float(
                        item.get(
                            "score",
                            0.0,
                        )
                        or 0.0
                    ),
                    float(
                        item.get(
                            "neural_rank_score",
                            -999.0,
                        )
                        or -999.0
                    ),
                ),
                reverse=True,
            )

            enriched = (
                window
                + enriched[5:]
            )

        return enriched
