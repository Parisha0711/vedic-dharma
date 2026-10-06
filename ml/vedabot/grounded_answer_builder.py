import re
import unicodedata


def clean_text(value):
    text = str(
        value or ""
    )

    text = text.replace(
        "\u200b",
        "",
    )

    text = text.replace(
        "\ufeff",
        "",
    )

    text = re.sub(
        r"\s+",
        " ",
        text,
    ).strip()

    text = re.sub(
        r"^\s*\d+\s*[.)．。]?\s*",
        "",
        text,
    )

    return text.strip()


class GroundedAnswerBuilder:
    """
    Builds readable answers only from
    retrieved verified evidence.

    The retrieved religious/source passages
    themselves are never translated here.
    """

    def _is_multi_aspect(
        self,
        question,
        results,
    ):
        folded = (
            unicodedata.normalize(
                "NFKD",
                str(question or ""),
            )
            .casefold()
        )

        explicit_multi = (
            " and " in folded
            or " as well as " in folded
            or " along with " in folded
            or " et " in folded
            or " ek " in folded
        )

        detected_aspects = set()

        for item in results:
            for aspect in (
                item.get(
                    "query_aspects",
                    [],
                )
                or []
            ):
                detected_aspects.add(
                    aspect
                )

        return (
            explicit_multi
            or len(
                detected_aspects
            ) >= 2
        )


    def _unique_candidates(
        self,
        results,
        limit=2,
    ):
        selected = []
        seen = set()

        for item in results:
            text = clean_text(
                item.get(
                    "text",
                    "",
                )
            )

            if not text:
                continue

            key = text.casefold()

            if key in seen:
                continue

            seen.add(
                key
            )

            candidate = dict(
                item
            )

            candidate[
                "_clean_text"
            ] = text

            selected.append(
                candidate
            )

            if (
                len(selected)
                >= limit
            ):
                break

        return selected


    def _aspect_label(
        self,
        item,
        language,
    ):
        aspects = (
            item.get(
                "query_aspects",
                [],
            )
            or []
        )

        if "importance" in aspects:
            if language == "mfe":
                return "Linportans"

            return "Importance"

        if "benefits" in aspects:
            if language == "fr":
                return "Bénéfices"

            if language == "mfe":
                return "Benefis"

            return "Benefits"

        return None


    def _source_line(
        self,
        candidates,
        language,
    ):
        sources = []

        for item in candidates:
            source = str(
                item.get(
                    "source",
                    "",
                )
                or ""
            ).strip()

            if (
                source
                and source
                not in sources
            ):
                sources.append(
                    source
                )

        if not sources:
            return ""

        if len(sources) == 1:
            if language == "fr":
                return (
                    f"Source : {sources[0]}"
                )

            if language == "mfe":
                return (
                    f"Source: {sources[0]}"
                )

            return (
                f"Source: {sources[0]}"
            )

        if language == "fr":
            return (
                "Sources : "
                + "; ".join(
                    sources
                )
            )

        return (
            "Sources: "
            + "; ".join(
                sources
            )
        )


    def _abstention(
        self,
        language,
    ):
        if language == "fr":
            return (
                "Je n'ai pas trouvé suffisamment "
                "d'informations vérifiées dans la "
                "base de connaissances Vedic Dharma "
                "pour répondre de manière fiable."
            )

        if language == "mfe":
            return (
                "Mo pa finn trouv ase linformasion "
                "verifie dan baz konesans Vedic "
                "Dharma pou reponn sa avek ase "
                "fiabilite."
            )

        return (
            "I don't have enough reliable "
            "information to answer that yet."
        )


    def answer(
        self,
        question,
        results,
        language="en",
    ):
        if not results:
            return self._abstention(
                language
            )

        multi = (
            self._is_multi_aspect(
                question,
                results,
            )
        )

        candidates = (
            self._unique_candidates(
                results,
                limit=(
                    2
                    if multi
                    else 1
                ),
            )
        )

        if not candidates:
            return self._abstention(
                language
            )

        source_line = (
            self._source_line(
                candidates,
                language,
            )
        )

        if len(candidates) == 1:
            item = candidates[0]

            passage = item[
                "_clean_text"
            ]

            source = str(
                item.get(
                    "source",
                    "",
                )
                or ""
            ).strip()

            if not source:
                return passage

            if language == "fr":
                return (
                    f"Selon {source}, "
                    f"{passage}"
                )

            if language == "mfe":
                return (
                    f"Dapre {source}, "
                    f"{passage}"
                )

            return (
                f"According to {source}, "
                f"{passage}"
            )

        if language == "fr":
            intro = (
                "Selon les sources Vedic Dharma "
                "récupérées :"
            )

        elif language == "mfe":
            intro = (
                "Dapre bann source Vedic Dharma "
                "ki finn retrouve:"
            )

        else:
            intro = (
                "According to the retrieved "
                "Vedic Dharma sources:"
            )

        lines = [
            intro,
            "",
        ]

        for item in candidates:
            passage = item[
                "_clean_text"
            ]

            label = (
                self._aspect_label(
                    item,
                    language,
                )
            )

            if label:
                lines.append(
                    f"• {label}: "
                    f"{passage}"
                )
            else:
                lines.append(
                    f"• {passage}"
                )

        if source_line:
            lines.extend(
                [
                    "",
                    source_line,
                ]
            )

        return "\n".join(
            lines
        )
