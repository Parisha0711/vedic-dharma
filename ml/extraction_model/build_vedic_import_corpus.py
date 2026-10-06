import hashlib
import json
import re
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path


BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data"
INPUT_FILE = DATA_DIR / "training_examples.jsonl"
PROCESSED_DIR = DATA_DIR / "processed"

CHUNKS_FILE = PROCESSED_DIR / "vedic_import_chunks.jsonl"
REPORT_FILE = PROCESSED_DIR / "vedic_import_corpus_report.json"

VALID_TYPES = {"mantra", "bhajan", "instruction"}
TARGET_CHUNK_LENGTH = 700
MINIMUM_CHUNK_LENGTH = 80


def clean_text(text):
    return re.sub(r"[ \t]+", " ", text).strip()


def stable_split(document_id):
    number = int(hashlib.sha256(document_id.encode("utf-8")).hexdigest()[:8], 16)
    bucket = number % 100

    if bucket < 70:
        return "train"
    if bucket < 85:
        return "validation"
    return "test"


def split_long_block(block):
    if len(block) <= TARGET_CHUNK_LENGTH:
        return [block]

    sentences = re.split(r"(?<=[.!?।])\s+", block)
    pieces = []
    current = ""

    for sentence in sentences:
        sentence = clean_text(sentence)

        if not sentence:
            continue

        if current and len(current) + len(sentence) + 1 > TARGET_CHUNK_LENGTH:
            pieces.append(current)
            current = sentence
        else:
            current = f"{current} {sentence}".strip()

    if current:
        pieces.append(current)

    return pieces


def make_chunks(raw_text):
    paragraphs = [
        clean_text(paragraph)
        for paragraph in re.split(r"\n\s*\n", raw_text)
        if clean_text(paragraph)
    ]

    blocks = []
    for paragraph in paragraphs:
        blocks.extend(split_long_block(paragraph))

    chunks = []
    current = ""

    for block in blocks:
        if current and len(current) + len(block) + 2 > TARGET_CHUNK_LENGTH:
            if len(current) >= MINIMUM_CHUNK_LENGTH:
                chunks.append(current)
            current = block
        else:
            current = f"{current}\n\n{block}".strip()

    if len(current) >= MINIMUM_CHUNK_LENGTH:
        chunks.append(current)

    return chunks


def main():
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)

    rows = []
    rejected = []
    seen_hashes = set()

    with INPUT_FILE.open("r", encoding="utf-8") as file:
        for line_number, line in enumerate(file, start=1):
            if not line.strip():
                continue

            document = json.loads(line)
            content_type = document.get("correctedType") or document.get("contentType")
            raw_text = str(document.get("rawText", "")).strip()
            document_id = str(document.get("id", f"document-{line_number}"))
            source = str(document.get("source", "Unknown source")).strip()

            if content_type not in VALID_TYPES or len(raw_text) < MINIMUM_CHUNK_LENGTH:
                rejected.append(document_id)
                continue

            text_hash = str(document.get("rawTextHash", "")).strip()
            if not text_hash:
                text_hash = hashlib.sha256(
                    raw_text.encode("utf-8")
                ).hexdigest()

            if text_hash in seen_hashes:
                continue

            seen_hashes.add(text_hash)
            split = stable_split(document_id)
            chunks = make_chunks(raw_text)

            for chunk_index, chunk in enumerate(chunks):
                rows.append(
                    {
                        "id": f"{document_id}-chunk-{chunk_index}",
                        "parentDocumentId": document_id,
                        "rawTextHash": text_hash,
                        "text": chunk,
                        "contentType": content_type,
                        "source": source,
                        "split": split,
                        "chunkIndex": chunk_index,
                    }
                )

    with CHUNKS_FILE.open("w", encoding="utf-8") as file:
        for row in rows:
            file.write(json.dumps(row, ensure_ascii=False) + "\n")

    report = {
        "createdAt": datetime.now(timezone.utc).isoformat(),
        "documentsUsed": len(seen_hashes),
        "chunksCreated": len(rows),
        "rejectedDocuments": rejected,
        "typeCounts": dict(Counter(row["contentType"] for row in rows)),
        "splitCounts": dict(Counter(row["split"] for row in rows)),
        "sourceCount": len({row["source"] for row in rows}),
    }

    REPORT_FILE.write_text(
        json.dumps(report, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    print(f"Built {len(rows)} Vedic import chunks")
    print(f"Documents used: {len(seen_hashes)}")
    print(f"Report: {REPORT_FILE}")


if __name__ == "__main__":
    main()