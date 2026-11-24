import json
import re
import unicodedata
from pathlib import Path

import joblib
from sklearn.metrics.pairwise import (
    cosine_similarity,
)


ROOT = Path(__file__).parent

MODEL_DIR = (
    ROOT
    / "models"
)


SOURCE_ALIASES = {
    "yajurveda": {
        "yajurveda",
        "yajur veda",
    },
    "samaveda": {
        "samaveda",
        "sama veda",
    },
    "atharvaveda": {
        "atharvaveda",
        "atharva veda",
    },
    "rigveda": {
        "rigveda",
        "rig veda",
        "rgveda",
        "rg veda",
    },
    "satyarth_prakash": {
        "satyarth prakash",
        "satyarth prakasha",
    },
}


SOURCE_QUERY_STOPWORDS = {
    "what",
    "does",
    "do",
    "did",
    "say",
    "says",
    "said",
    "about",
    "according",
    "to",
    "the",
    "a",
    "an",
    "in",
    "tell",
    "me",
    "please",
    "explain",
    "from",
    "and",
}


def source_topic_query(
    query,
    source_id=None,
):
    """
    When the user explicitly names a scripture,
    remove the scripture name and conversational
    filler before similarity scoring.

    Example:
      "What does Samaveda say about Agni?"
    becomes approximately:
      "agni"

    The source itself is enforced separately.
    """

    folded = fold_text(
        query
    )

    if not source_id:
        return folded

    source_tokens = set()

    for alias in SOURCE_ALIASES.get(
        source_id,
        set(),
    ):
        source_tokens.update(
            fold_text(alias).split()
        )

    tokens = [
        token
        for token in folded.split()
        if (
            token
            not in SOURCE_QUERY_STOPWORDS
            and token
            not in source_tokens
        )
    ]

    cleaned = " ".join(
        tokens
    ).strip()

    return cleaned or folded


def fold_text(text):
    text = unicodedata.normalize(
        "NFKD",
        str(text or ""),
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
        flags=re.UNICODE,
    )

    return re.sub(
        r"\s+",
        " ",
        text,
    ).strip()


class VedaRetriever:
    def __init__(self):
        self.vectorizer = (
            joblib.load(
                MODEL_DIR
                / "retriever_vectorizer.joblib"
            )
        )

        self.matrix = (
            joblib.load(
                MODEL_DIR
                / "retriever_matrix.joblib"
            )
        )

        # Corpus entries must stay aligned with the retrieval matrix rows.
        with (
            MODEL_DIR
            / "retriever_corpus.json"
        ).open(
            "r",
            encoding="utf-8",
        ) as f:
            self.corpus = (
                json.load(f)
            )

    def search(
        self,
        query,
        top_k=5,
        content_type=None,
        preferred_record_id=None,
        source_id=None,
    ):
        search_query = (
            source_topic_query(
                query,
                source_id=source_id,
            )
        )

        query_vector = (
            self.vectorizer
            .transform(
                [search_query]
            )
        )

        similarities = (
            cosine_similarity(
                query_vector,
                self.matrix,
            )[0]
        )

        query_folded = (
            fold_text(
                search_query
            )
        )

        query_tokens = set(
            query_folded.split()
        )

        scored = []

        for index, base_score in (
            enumerate(similarities)
        ):
            row = self.corpus[
                index
            ]

            if (
                content_type
                and row.get(
                    "content_type"
                )
                != content_type
            ):
                continue

            if (
                source_id
                and row.get(
                    "source_id"
                )
                != source_id
            ):
                continue

            score = float(
                base_score
            )

            text_folded = (
                fold_text(
                    row.get(
                        "text",
                        "",
                    )
                )
            )

            text_tokens = set(
                text_folded.split()
            )

            if (
                query_folded
                and query_folded
                in text_folded
            ):
                score += 0.30

            if query_tokens:
                overlap = (
                    len(
                        query_tokens
                        & text_tokens
                    )
                    / len(
                        query_tokens
                    )
                )

                score += (
                    0.08
                    * overlap
                )

            if row.get(
                "structured"
            ):
                score += 0.04

            if (
                preferred_record_id
                and str(
                    row.get(
                        "parent_id",
                        "",
                    )
                )
                == str(
                    preferred_record_id
                )
            ):
                score += 0.35

            scored.append(
                (
                    score,
                    index,
                )
            )

        scored.sort(
            reverse=True,
            key=lambda item:
                item[0],
        )

        results = []

        for score, index in (
            scored[:top_k]
        ):
            row = dict(
                self.corpus[
                    index
                ]
            )

            row["score"] = float(
                score
            )

            results.append(
                row
            )

        return results