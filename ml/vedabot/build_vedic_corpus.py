from __future__ import annotations

import json
import re
from collections import Counter
from pathlib import Path

from pypdf import PdfReader


VEDABOT_ROOT = Path(__file__).resolve().parent
SOURCE_ROOT = VEDABOT_ROOT / "data" / "vedic_sources"
MANIFEST_PATH = SOURCE_ROOT / "source_manifest.json"

OUTPUT_DIR = VEDABOT_ROOT / "data" / "processed"
OUTPUT_PATH = OUTPUT_DIR / "vedic_scripture_corpus_preview.jsonl"


# ---------------------------------------------------------------------------
# Sources that are NOT allowed into this preview.
# Rigveda stays blocked until the clean replacement is verified.
# ---------------------------------------------------------------------------

BLOCKED_STATUSES = {
    "pending_clean_source",
    "blocked",
    "rejected",
}


def normalise_space(text: str) -> str:
    text = text.replace("\u00a0", " ")
    text = re.sub(r"[ \t]+", " ", text)
    return text.strip()



def strip_legacy_font_tokens(text: str) -> str:
    """
    Remove obvious legacy-font Sanskrit garbage while preserving
    readable English and Roman transliteration.

    This intentionally targets only high-confidence corrupted glyphs.
    """
    hard_garbage = set(
        "¼ÊﬂŒÁ◊ŸÿÃð§‡"
    )

    cleaned = []

    for token in text.split():
        bad_count = sum(
            1 for ch in token
            if ch in hard_garbage
        )

        # Remove only tokens strongly showing legacy-font corruption.
        if bad_count >= 2:
            continue

        cleaned.append(token)

    return " ".join(cleaned)


def clean_line(line: str) -> str:
    line = normalise_space(line)

    # Decorative PDF separators.
    line = re.sub(r"^[~_\-=*•·\s]{8,}$", "", line)

    # Common isolated page-number forms.
    if re.fullmatch(
        r"[\(\[\s]*[ivxlcdmIVXLCDM0-9\-–—]+[\)\]\s]*",
        line,
    ):
        return ""

    line = strip_legacy_font_tokens(line)

    return line.strip()


def english_quality(line: str) -> float:
    """
    Estimate whether the extracted line is usable Latin/English text.

    The embedded legacy Sanskrit fonts produce strings such as:
        •Ê, ﬂ, Œ, Æ, Á, etc.

    Those should not enter the knowledge corpus.
    """
    if not line:
        return 0.0

    ascii_letters = sum(
        1 for char in line
        if ("A" <= char <= "Z") or ("a" <= char <= "z")
    )

    visible_chars = sum(
        1 for char in line
        if not char.isspace()
    )

    if visible_chars == 0:
        return 0.0

    return ascii_letters / visible_chars


def looks_like_usable_line(line: str) -> bool:
    line = clean_line(line)

    if len(line) < 3:
        return False

    # Keep useful structural headings.
    structural_patterns = [
        r"\bCHAPTER\s+\d+\b",
        r"\bKANDA\s*[- ]?\s*\d+\b",
        r"\bSUKTA\s*[- ]?\s*\d+\b",
        r"\bMANDALA\s*[- ]?\s*\d+\b",
        r"\bDEVATA\b",
        r"\bRSHI\b",
        r"\bRISHI\b",
    ]

    if any(
        re.search(pattern, line, flags=re.IGNORECASE)
        for pattern in structural_patterns
    ):
        return True

    # Require a reasonable amount of readable Latin text.
    if english_quality(line) < 0.48:
        return False

    # Reject lines dominated by legacy-font corruption.
    suspicious_chars = sum(
        line.count(char)
        for char in [
            "Ê", "ﬂ", "Œ", "Á", "Æ", "◊", "Ÿ",
            "ÿ", "Ã", "ð", "§", "‡", "¤", "≈",
        ]
    )

    if suspicious_chars >= 4:
        return False

    return True


def detect_structure(
    source_id: str,
    text: str,
    previous: str | None,
) -> str | None:
    """
    Extract the strongest visible source reference available on a page.
    """

    patterns = []

    if source_id == "atharvaveda":
        patterns.extend([
            r"Kanda\s*(\d+)\s*/\s*Sukta\s*(\d+)",
            r"KANDA\s*[- ]?\s*(\d+).*?SUKTA\s*[- ]?\s*(\d+)",
        ])

    elif source_id == "samaveda":
        patterns.extend([
            r"\b(?:PART|PURVARCHIKA|UTTARARCHIKA)\b[^\n]{0,80}",
            r"\bCHAPTER\s*[- ]?\s*([IVXLCDM0-9]+)\b",
        ])

    elif source_id == "yajurveda":
        patterns.extend([
            r"\bCHAPTER\s*[- ]?\s*(\d+)\b",
            r"\bADHYAYA\s*[- ]?\s*(\d+)\b",
        ])

    elif source_id == "satyarth_prakash":
        patterns.extend([
            r"(?m)^\s*CHAPTER\s+([0-9IVXLCDM]+)\s*$",
        ])

    for pattern in patterns:
        match = re.search(
            pattern,
            text,
            flags=re.IGNORECASE | re.DOTALL,
        )

        if match:
            value = normalise_space(match.group(0))
            return value[:180]

    return previous


def page_starts_scripture_body(
    source_id: str,
    text: str,
) -> bool:
    upper = text.upper()

    if source_id == "satyarth_prakash":
        return bool(
            re.search(
                r"(?m)^\s*CHAPTER\s+(?:1|I|ONE)\s*$",
                upper,
            )
        )

    if source_id == "yajurveda":
        return bool(
            re.search(
                r"(?m)^\s*\d+\.\s*\([^)]*"
                r"(?:DEVATA|RSHI|RISHI)",
                upper,
            )
        )

    if source_id == "samaveda":
        return bool(
            re.search(
                r"(?m)^\s*\d+\.\s*[^\n]{0,100}"
                r"(?:DEVATA|RSHI|RISHI)",
                upper,
            )
        )

    if source_id == "atharvaveda":
        return bool(
            re.search(
                r"KANDA\s*\d+\s*/\s*SUKTA\s*\d+",
                upper,
            )
            or (
                "DEVATA" in upper
                and re.search(
                    r"(?m)^\s*\d+\.",
                    upper,
                )
            )
        )

    return False


def split_into_paragraphs(text: str) -> list[str]:
    """
    Convert readable PDF lines into retrieval-sized passages.
    """
    usable_lines = []

    for raw_line in text.splitlines():
        line = clean_line(raw_line)

        if looks_like_usable_line(line):
            usable_lines.append(line)

    paragraphs = []
    buffer = ""

    for line in usable_lines:
        structural = bool(
            re.search(
                r"\b("
                r"CHAPTER|KANDA|SUKTA|MANDALA|"
                r"DEVATA|RSHI|RISHI"
                r")\b",
                line,
                flags=re.IGNORECASE,
            )
        )

        if structural and buffer:
            if len(buffer) >= 100:
                paragraphs.append(buffer.strip())
            buffer = ""

        candidate = (
            f"{buffer} {line}".strip()
            if buffer
            else line
        )

        # Good retrieval chunk size.
        if len(candidate) > 900:
            if len(buffer) >= 100:
                paragraphs.append(buffer.strip())
            buffer = line
        else:
            buffer = candidate

        if (
            len(buffer) >= 350
            and re.search(r'[.!?]["\']?$', buffer)
        ):
            paragraphs.append(buffer.strip())
            buffer = ""

    if len(buffer) >= 100:
        paragraphs.append(buffer.strip())

    return paragraphs


ENGLISH_SIGNAL_WORDS = {
    "the", "and", "of", "to", "in", "is", "are", "be",
    "may", "with", "for", "that", "this", "you", "your",
    "we", "our", "all", "from", "as", "by", "who",
    "which", "knowledge", "lord", "god", "life", "world",
    "truth", "people", "human", "universe", "earth",
}


def english_signal_score(sentence: str) -> int:
    words = re.findall(
        r"[A-Za-z]+",
        sentence.lower(),
    )

    return sum(
        1
        for word in words
        if word in ENGLISH_SIGNAL_WORDS
    )


LEGACY_GARBAGE_CHARS = set(
    "¼ÊﬂŒÁ◊ŸÿÃð§‡"
)


def contains_legacy_garbage(text: str) -> bool:
    return any(
        char in LEGACY_GARBAGE_CHARS
        for char in text
    )



def extract_primary_veda_english(text: str) -> str:
    """
    The Tulsi Ram PDFs contain legacy-font Sanskrit followed by
    readable Roman transliteration and English translation.

    For retrieval we conservatively keep the English translation
    rather than indexing corrupted legacy-font Sanskrit.
    """
    text = normalise_space(text)

    # Sentence-like boundaries.
    parts = re.split(
        r'(?<=[.!?])\s+',
        text,
    )

    start_index = None

    for index, part in enumerate(parts):
        ascii_words = re.findall(
            r"[A-Za-z]{2,}",
            part,
        )

        if len(ascii_words) < 5:
            continue

        score = english_signal_score(part)

        # A genuine English sentence normally contains several
        # ordinary English function/content words.
        if score >= 3:
            start_index = index
            break

    if start_index is None:
        # If no reliable English start is detected, do not guess.
        return ""

    # Preserve a short clean English sentence immediately before
    # the detected start, e.g. "Yajna is sacred."
    if start_index > 0:
        previous = parts[start_index - 1].strip()

        previous_words = re.findall(
            r"[A-Za-z]{2,}",
            previous,
        )

        if (
            2 <= len(previous_words) <= 12
            and not contains_legacy_garbage(previous)
            and english_signal_score(previous) >= 1
        ):
            start_index -= 1

    result = " ".join(
        parts[start_index:]
    )

    return normalise_space(result)


def clean_retrieval_text(
    source_id: str,
    text: str,
) -> str:
    if source_id in {
        "yajurveda",
        "samaveda",
        "atharvaveda",
        "rigveda",
    }:
        return extract_primary_veda_english(text)

    return normalise_space(text)



def reject_non_content(text: str) -> bool:
    lowered = text.casefold()

    blocked_phrases = [
        "exclusive digital distributor",
        "all rights reserved",
        "printed by",
        "published by",
        "isbn",
        "website:",
        "email:",
        "copyright",
        "table of contents",
        "contents page",
    ]

    if any(
        phrase in lowered
        for phrase in blocked_phrases
    ):
        return True

    # Extremely short / metadata-like fragments.
    word_count = len(text.split())

    if word_count < 18:
        return True

    return False


def process_source(
    source: dict,
) -> list[dict]:
    source_id = source["id"]

    if source.get("status") in BLOCKED_STATUSES:
        print(
            f"⏭️  SKIP {source['title']}: "
            f"{source.get('status')}"
        )
        return []

    if not source.get(
        "approved_as_vedic_authority",
        False,
    ):
        print(
            f"⛔ SKIP {source['title']}: "
            "not approved"
        )
        return []

    records = []

    for relative_file in source.get("files", []):
        path = SOURCE_ROOT / relative_file

        if not path.exists():
            print(
                f"❌ Missing: {path}"
            )
            continue

        print(
            f"\n📖 Processing {source['title']}"
            f"\n   {relative_file}"
        )

        reader = PdfReader(path)

        body_started = False
        structure_ref = None

        source_count = 0

        for page_index, page in enumerate(
            reader.pages
        ):
            page_number = page_index + 1

            raw_text = page.extract_text() or ""

            if not raw_text.strip():
                continue

            if not body_started:
                if page_starts_scripture_body(
                    source_id,
                    raw_text,
                ):
                    body_started = True

                    # Satyarth Prakash Chapter 1 begins partway through
                    # its first body page. Drop the preceding preface text.
                    if source_id == "satyarth_prakash":
                        chapter_match = re.search(
                            r"(?mi)^\s*CHAPTER\s+(?:1|I|ONE)\s*$",
                            raw_text,
                        )

                        if chapter_match:
                            raw_text = raw_text[
                                chapter_match.start():
                            ]

                    print(
                        f"   ✅ Body detected at "
                        f"PDF page {page_number}"
                    )
                else:
                    continue

            structure_ref = detect_structure(
                source_id,
                raw_text,
                structure_ref,
            )

            paragraphs = split_into_paragraphs(
                raw_text
            )

            for paragraph_index, paragraph in enumerate(
                paragraphs,
                start=1,
            ):
                paragraph = normalise_space(
                    paragraph
                )

                if reject_non_content(paragraph):
                    continue

                retrieval_text = clean_retrieval_text(
                    source_id,
                    paragraph,
                )

                if not retrieval_text:
                    continue

                if len(retrieval_text.split()) < 12:
                    continue

                if (
                    source_id in {
                        "rigveda",
                        "yajurveda",
                        "samaveda",
                        "atharvaveda",
                    }
                    and contains_legacy_garbage(
                        retrieval_text
                    )
                ):
                    continue

                record = {
                    "record_id": (
                        f"{source_id}:"
                        f"p{page_number}:"
                        f"{paragraph_index}"
                    ),
                    "source_id": source_id,
                    "source_name": source["title"],
                    "source_class": source[
                        "source_class"
                    ],
                    "authority_class": source[
                        "authority_class"
                    ],
                    "tradition": "vedic",
                    "approved_as_vedic_authority": True,
                    "is_puranic_source": source.get(
                        "is_puranic_source",
                        False,
                    ),
                    "pdf_page": page_number,
                    "structure_reference": structure_ref,
                    "source_file": relative_file,
                    "author": source.get("author"),
                    "translator": source.get(
                        "translator"
                    ),
                    "text_language": "en",
                    "text_scope": (
                        "english_translation_only"
                        if source_id in {
                            "rigveda",
                            "yajurveda",
                            "samaveda",
                            "atharvaveda",
                        }
                        else "source_text"
                    ),
                    "text": retrieval_text,
                }

                records.append(record)
                source_count += 1

        print(
            f"   ✅ Extracted "
            f"{source_count} passages"
        )

    return records


def main() -> None:
    OUTPUT_DIR.mkdir(
        parents=True,
        exist_ok=True,
    )

    manifest = json.loads(
        MANIFEST_PATH.read_text(
            encoding="utf-8"
        )
    )

    all_records = []

    for source in manifest["sources"]:
        all_records.extend(
            process_source(source)
        )

    # Remove exact duplicate retrieval passages within each source.
    deduplicated = []
    seen_passages = set()

    for record in all_records:
        dedupe_key = (
            record["source_id"],
            re.sub(
                r"\\s+",
                " ",
                record["text"].casefold(),
            ).strip(),
        )

        if dedupe_key in seen_passages:
            continue

        seen_passages.add(dedupe_key)
        deduplicated.append(record)

    removed_duplicates = (
        len(all_records) - len(deduplicated)
    )

    all_records = deduplicated

    print(
        f"\\n🧹 Exact duplicates removed: "
        f"{removed_duplicates}"
    )

    with OUTPUT_PATH.open(
        "w",
        encoding="utf-8",
    ) as handle:
        for record in all_records:
            handle.write(
                json.dumps(
                    record,
                    ensure_ascii=False,
                )
                + "\n"
            )

    counts = Counter(
        record["source_id"]
        for record in all_records
    )

    print(
        "\n"
        + "=" * 80
    )
    print(
        "VEDIC CORPUS PREVIEW COMPLETE"
    )
    print(
        "=" * 80
    )

    print(
        f"Output: {OUTPUT_PATH}"
    )

    print(
        f"Total passages: "
        f"{len(all_records)}"
    )

    print(
        "\nPassages by source:"
    )

    for source_id, count in sorted(
        counts.items()
    ):
        print(
            f"  {source_id}: {count}"
        )

    print(
        "\n===== SAMPLE RECORDS ====="
    )

    seen = set()

    for record in all_records:
        source_id = record["source_id"]

        if source_id in seen:
            continue

        seen.add(source_id)

        print(
            "\n--- "
            + record["source_name"]
            + " ---"
        )

        print(
            "Page:",
            record["pdf_page"],
        )

        print(
            "Reference:",
            record["structure_reference"],
        )

        print(
            "Text:",
            record["text"][:700],
        )

    print(
        "\n✅ Existing retrieval corpus "
        "was NOT modified."
    )

    print(
        "✅ Neural evidence ranker "
        "was NOT retrained."
    )


if __name__ == "__main__":
    main()
