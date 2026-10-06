import json
import re
import unicodedata
from difflib import SequenceMatcher
from pathlib import Path


def fold_text(text):
    text = unicodedata.normalize(
        "NFKD",
        str(text),
    )

    text = "".join(
        c
        for c in text
        if not unicodedata.combining(c)
    )

    text = text.casefold()

    text = (
        text
        .replace("_", " ")
        .replace("-", " ")
    )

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


GENERIC = {
    "mantra",
    "mantras",
    "bhajan",
    "bhajans",
    "prayer",
    "set",
    "sets",
    "festival",
    "festivals",
    "vedic",
    "resource",
    "resources",
    "pdf",
    "the",
    "a",
    "an",
    "about",
    "tell",
    "me",
    "what",
    "is",
    "show",
    "give",
    "explain",
    "meaning",
    "original",
    "text",
    "source",
}


class EntityResolver:
    def __init__(
        self,
        raw_dir,
        collections,
    ):
        self.raw_dir = Path(
            raw_dir
        )

        self.collections = dict(
            collections
        )

        self.records = {}
        self.aliases = []

        self._load()

    def _load(self):
        for (
            collection,
            content_type,
        ) in self.collections.items():

            path = (
                self.raw_dir
                / f"{collection}.json"
            )

            if not path.exists():
                continue

            with path.open(
                "r",
                encoding="utf-8",
            ) as f:
                rows = json.load(f)

            for row in rows:
                if not isinstance(
                    row,
                    dict,
                ):
                    continue

                record_id = str(
                    row.get(
                        "id",
                        "",
                    )
                ).strip()

                if not record_id:
                    continue

                key = (
                    content_type,
                    record_id,
                )

                self.records[
                    key
                ] = row

                for alias in (
                    self._aliases_for(
                        row,
                        record_id,
                    )
                ):
                    self.aliases.append(
                        (
                            alias,
                            content_type,
                            record_id,
                        )
                    )

    def _aliases_for(
        self,
        record,
        record_id,
    ):
        values = [
            record_id
        ]

        for key in [
            "title",
            "name",
            "displayName",
            "englishTitle",
        ]:
            value = record.get(key)

            if (
                isinstance(value, str)
                and value.strip()
            ):
                values.append(
                    value.strip()
                )

        aliases = set()

        for value in values:
            folded = fold_text(
                value
            )

            if not folded:
                continue

            aliases.add(
                folded
            )

            tokens = [
                token
                for token
                in folded.split()
                if (
                    token not in GENERIC
                    and len(token) > 2
                )
            ]

            if tokens:
                aliases.add(
                    " ".join(tokens)
                )

                for token in tokens:
                    aliases.add(
                        token
                    )

        return aliases

    def get(
        self,
        content_type,
        record_id,
    ):
        return self.records.get(
            (
                content_type,
                str(record_id),
            )
        )

    def resolve(
        self,
        query,
        content_type=None,
        threshold=0.72,
    ):
        q = fold_text(query)

        q_tokens = (
            q.split()
        )

        best = None

        for (
            alias,
            ctype,
            record_id,
        ) in self.aliases:

            if (
                content_type
                and ctype != content_type
            ):
                continue

            score = 0.0

            if (
                alias
                and re.search(
                    rf"(?<!\w)"
                    rf"{re.escape(alias)}"
                    rf"(?!\w)",
                    q,
                )
            ):
                score = 1.0

            else:
                score = (
                    SequenceMatcher(
                        None,
                        alias,
                        q,
                    ).ratio()
                )

                if " " not in alias:
                    for token in q_tokens:
                        score = max(
                            score,
                            SequenceMatcher(
                                None,
                                alias,
                                token,
                            ).ratio(),
                        )

                else:
                    alias_tokens = (
                        alias.split()
                    )

                    matches = 0

                    for alias_token in (
                        alias_tokens
                    ):
                        if any(
                            SequenceMatcher(
                                None,
                                alias_token,
                                query_token,
                            ).ratio()
                            >= 0.80
                            for query_token
                            in q_tokens
                        ):
                            matches += 1

                    if alias_tokens:
                        score = max(
                            score,
                            matches
                            / len(alias_tokens),
                        )

            if (
                best is None
                or score > best[0]
            ):
                best = (
                    score,
                    ctype,
                    record_id,
                )

        if (
            not best
            or best[0] < threshold
        ):
            return None

        (
            score,
            ctype,
            record_id,
        ) = best

        return {
            "score": float(score),
            "content_type": ctype,
            "record_id": record_id,
            "record": self.get(
                ctype,
                record_id,
            ),
        }

    def titles(
        self,
        content_type=None,
        limit=20,
    ):
        results = []

        for (
            ctype,
            record_id,
        ), record in (
            self.records.items()
        ):
            if (
                content_type
                and ctype
                != content_type
            ):
                continue

            title = ""

            for key in [
                "title",
                "name",
                "displayName",
                "englishTitle",
            ]:
                value = record.get(
                    key
                )

                if (
                    isinstance(
                        value,
                        str,
                    )
                    and value.strip()
                ):
                    title = (
                        value.strip()
                    )
                    break

            if title:
                results.append({
                    "title":
                        title,
                    "content_type":
                        ctype,
                    "record_id":
                        record_id,
                })

        results.sort(
            key=lambda x:
                fold_text(
                    x["title"]
                )
        )

        return results[
            :limit
        ]

    def counts(self):
        output = {}

        for (
            content_type,
            _,
        ) in self.records:
            output[
                content_type
            ] = (
                output.get(
                    content_type,
                    0,
                )
                + 1
            )

        return output