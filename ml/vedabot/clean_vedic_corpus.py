import json
import re
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).parent

SOURCE = (
    ROOT
    / "data"
    / "processed"
    / "vedic_scripture_corpus.jsonl"
)

OUTPUT = (
    ROOT
    / "data"
    / "processed"
    / "vedic_scripture_corpus_clean_preview.jsonl"
)


PRIMARY_SOURCES = {
    "yajurveda",
    "samaveda",
    "atharvaveda",
}


# Legacy-font characters observed in the extracted
# Sanskrit / transliteration layers of the PDFs.
LEGACY_CHARS = set(
    "¼ÊﬂŒÁ◊ŸÿÃð§‡"
    "≈¶Æƒ°μ‹›"
    "å∂æΔ¨í¢¤ûö"
)

BAD_MARKERS = (
    "/DEL",
    "/orn",
    "\x00",
    "�",
)


ENGLISH_WORDS = {
    "a",
    "an",
    "and",
    "are",
    "as",
    "at",
    "be",
    "been",
    "being",
    "but",
    "by",
    "can",
    "come",
    "do",
    "does",
    "earth",
    "for",
    "from",
    "god",
    "has",
    "have",
    "he",
    "her",
    "him",
    "his",
    "in",
    "is",
    "it",
    "knowledge",
    "life",
    "lord",
    "man",
    "may",
    "not",
    "of",
    "on",
    "one",
    "or",
    "our",
    "people",
    "should",
    "so",
    "that",
    "the",
    "their",
    "them",
    "there",
    "they",
    "this",
    "those",
    "through",
    "to",
    "truth",
    "us",
    "we",
    "what",
    "when",
    "which",
    "who",
    "with",
    "world",
    "you",
    "your",
}


def read_jsonl(path):
    rows = []

    with path.open(
        "r",
        encoding="utf-8",
    ) as f:
        for line in f:
            line = line.strip()

            if line:
                rows.append(
                    json.loads(line)
                )

    return rows


def bad_token(token):
    if any(
        marker in token
        for marker in BAD_MARKERS
    ):
        return True

    if any(
        char in LEGACY_CHARS
        for char in token
    ):
        return True

    return False


def english_like(text):
    words = re.findall(
        r"[A-Za-z]+(?:'[A-Za-z]+)?",
        text.lower(),
    )

    if not words:
        return False

    common = sum(
        word in ENGLISH_WORDS
        for word in words
    )

    count = len(words)

    if count >= 12:
        return common >= 3

    if count >= 6:
        return common >= 2

    if count >= 3:
        return (
            common >= 1
            and common / count >= 0.20
        )

    return False


VEDIC_ALLOWED_STARTS = {
    "agni",
    "indra",
    "yajna",
    "savita",
    "varuna",
    "mitra",
    "vayu",
    "soma",
    "prajapati",
    "vishnu",
    "rudra",
    "maruts",
    "ashwins",
    "brahma",
    "brahman",
    "atman",
    "prana",
    "aum",
    "om",
    "veda",
    "vedic",
}


ENGLISH_STARTERS = {
    "the",
    "this",
    "that",
    "these",
    "those",
    "may",
    "o",
    "we",
    "you",
    "he",
    "she",
    "they",
    "who",
    "when",
    "where",
    "if",
    "let",
    "lord",
    "god",
    "man",
    "woman",
    "teacher",
    "scholar",
    "learned",
    "people",
    "earth",
    "fire",
    "sun",
}


def trim_leading_ascii_residue(text):
    """
    Conservatively remove a short lowercase
    transliteration fragment before a clearly
    English translation.

    Example:
        jinvati This Lord of the earth...
    becomes:
        This Lord of the earth...

    Capitalised Vedic terms are preserved.
    """

    matches = list(
        re.finditer(
            r"[A-Za-z]+(?:'[A-Za-z]+)?",
            text,
        )
    )

    if len(matches) < 4:
        return text

    first_raw = (
        matches[0].group()
    )

    first = (
        first_raw.lower()
    )

    # Only auto-trim suspicious lowercase
    # prefixes. This prevents accidental removal
    # of proper nouns and Vedic terminology.
    if not first_raw[0].islower():
        return text

    if (
        first in ENGLISH_WORDS
        or first in VEDIC_ALLOWED_STARTS
    ):
        return text

    words = [
        match.group().lower()
        for match in matches
    ]

    for index in range(
        1,
        min(
            9,
            len(words),
        ),
    ):
        candidate = words[index]

        if (
            candidate
            not in ENGLISH_STARTERS
            and candidate
            not in ENGLISH_WORDS
        ):
            continue

        window = (
            words[
                index:
                index + 16
            ]
        )

        common = sum(
            word in ENGLISH_WORDS
            for word in window
        )

        if (
            common >= 4
            and (
                common
                / len(window)
            )
            >= 0.30
        ):
            return (
                text[
                    matches[index]
                    .start():
                ]
                .strip()
            )

    return text


def normalize_text(text):
    text = text.replace(
        "•",
        " - ",
    )

    text = re.sub(
        r"\s+",
        " ",
        text,
    )

    text = re.sub(
        r"\s+([,.;:!?])",
        r"\1",
        text,
    )

    return text.strip(
        " \t\n-"
    )


def clean_primary_text(text):
    text = str(
        text or ""
    ).strip()

    if not text:
        return ""

    had_legacy_contamination = (
        any(
            char in LEGACY_CHARS
            for char in text
        )
        or any(
            marker in text
            for marker in BAD_MARKERS
        )
    )

    tokens = text.split()

    # Split the passage around tokens containing
    # known legacy-font characters.
    groups = []
    current = []

    for token in tokens:
        if bad_token(token):
            if current:
                groups.append(
                    " ".join(current)
                )
                current = []

            continue

        current.append(token)

    if current:
        groups.append(
            " ".join(current)
        )

    # Keep only groups that look like genuine
    # English prose.
    kept = [
        group
        for group in groups
        if english_like(group)
    ]

    candidate = normalize_text(
        " ".join(kept)
    )

    # Fallback:
    # remove only contaminated tokens if the
    # resulting passage clearly looks English.
    if not candidate:
        stripped = normalize_text(
            " ".join(
                token
                for token in tokens
                if not bad_token(token)
            )
        )

        if english_like(stripped):
            candidate = stripped

    if had_legacy_contamination:
        candidate = (
            trim_leading_ascii_residue(
                candidate
            )
        )

    return candidate


def has_contamination(text):
    if any(
        marker in text
        for marker in BAD_MARKERS
    ):
        return True

    return any(
        char in LEGACY_CHARS
        for char in text
    )


def main():
    rows = read_jsonl(
        SOURCE
    )

    output_rows = []

    changed = []
    dropped = []

    for row in rows:
        item = dict(row)

        source_id = item.get(
            "source_id"
        )

        original = str(
            item.get(
                "text",
                "",
            )
        ).strip()

        # Only primary Veda translation records
        # receive legacy-transliteration cleaning.
        if source_id in PRIMARY_SOURCES:
            cleaned = clean_primary_text(
                original
            )

            if not cleaned:
                dropped.append(
                    item
                )
                continue

            item["text"] = cleaned

            if cleaned != original:
                changed.append(
                    (
                        item.get(
                            "record_id"
                        ),
                        source_id,
                        original,
                        cleaned,
                    )
                )

        else:
            # Satyarth Prakash remains source text.
            # Only normalise bullet formatting.
            item["text"] = normalize_text(
                original
            )

        output_rows.append(
            item
        )

    remaining = [
        row
        for row in output_rows
        if (
            row.get("source_id")
            in PRIMARY_SOURCES
            and has_contamination(
                row.get(
                    "text",
                    "",
                )
            )
        )
    ]

    with OUTPUT.open(
        "w",
        encoding="utf-8",
    ) as f:
        for row in output_rows:
            f.write(
                json.dumps(
                    row,
                    ensure_ascii=False,
                )
                + "\n"
            )

    print()
    print(
        "VEDIC CORPUS CLEANING PREVIEW"
    )
    print(
        "-----------------------------"
    )

    print(
        "Input:",
        len(rows),
    )

    print(
        "Output:",
        len(output_rows),
    )

    print(
        "Changed primary passages:",
        len(changed),
    )

    print(
        "Dropped unusable passages:",
        len(dropped),
    )

    print(
        "Remaining legacy contamination:",
        len(remaining),
    )

    print(
        "\nOUTPUT COUNTS:"
    )

    counts = Counter(
        row.get(
            "source_id"
        )
        for row in output_rows
    )

    for source, count in sorted(
        counts.items()
    ):
        print(
            f"  {source}: {count}"
        )

    print(
        "\nFIRST 8 CLEANED EXAMPLES:"
    )

    for (
        record_id,
        source,
        before,
        after,
    ) in changed[:8]:

        print(
            "\n"
            + "=" * 72
        )

        print(
            record_id,
            "|",
            source,
        )

        print(
            "BEFORE:",
            before[:220],
        )

        print(
            "AFTER :",
            after[:220],
        )

    if dropped:
        print(
            "\nDROPPED RECORD IDS:"
        )

        for row in dropped[:30]:
            print(
                row.get(
                    "record_id"
                )
            )

    if remaining:
        print(
            "\n❌ CLEANING NOT SAFE YET"
        )

        for row in remaining[:20]:
            print(
                row.get(
                    "record_id"
                ),
                row.get(
                    "text",
                    "",
                )[:250],
            )

    else:
        print()
        print(
            "✅ No known legacy-font contamination "
            "remains in primary-Veda passages."
        )

    print()
    print(
        "Preview:",
        OUTPUT,
    )


if __name__ == "__main__":
    main()
