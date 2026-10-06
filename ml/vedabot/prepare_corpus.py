import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

CHUNKS_FILE = (
    ROOT
    / "ml"
    / "extraction_model"
    / "data"
    / "processed"
    / "vedic_import_chunks.jsonl"
)

TEST_FILE = (
    ROOT
    / "ml"
    / "extraction_model"
    / "data"
    / "evaluation"
    / "held_out_examples.jsonl"
)

OUT_DIR = Path(__file__).parent / "data" / "processed"
OUT_DIR.mkdir(parents=True, exist_ok=True)


def read_jsonl(path):
    rows = []

    if not path.exists():
        return rows

    with path.open("r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()

            if not line:
                continue

            rows.append(json.loads(line))

    return rows


def convert_chunk(row):
    text = row.get("text", "").strip()

    if not text:
        return None

    return {
        "id": row.get("id", ""),
        "parent_id": row.get("parentDocumentId", ""),
        "text": text,
        "content_type": row.get("contentType", "unknown"),
        "source": row.get("source", ""),
        "split": row.get("split", "train"),
        "provenance": "vedic_import_chunks",
    }


def convert_test(row):
    text = row.get("rawText", "").strip()

    if not text:
        return None

    return {
        "id": row.get("id", ""),
        "parent_id": "",
        "text": text,
        "content_type": (
            row.get("correctedType")
            or row.get("contentType")
            or "unknown"
        ),
        "source": row.get("source", ""),
        "split": "test",
        "provenance": "held_out_examples",
    }


def write_jsonl(path, rows):
    with path.open("w", encoding="utf-8") as f:
        for row in rows:
            f.write(
                json.dumps(
                    row,
                    ensure_ascii=False,
                )
                + "\n"
            )


def main():
    corpus = []

    for row in read_jsonl(CHUNKS_FILE):
        converted = convert_chunk(row)

        if converted:
            corpus.append(converted)

    # Add held-out test records only if their IDs
    # are not already present.
    existing_ids = {row["id"] for row in corpus}

    for row in read_jsonl(TEST_FILE):
        converted = convert_test(row)

        if converted and converted["id"] not in existing_ids:
            corpus.append(converted)

    train = [x for x in corpus if x["split"] == "train"]
    validation = [x for x in corpus if x["split"] == "validation"]
    test = [x for x in corpus if x["split"] == "test"]

    write_jsonl(
        OUT_DIR / "retrieval_corpus.jsonl",
        corpus,
    )

    write_jsonl(
        OUT_DIR / "retrieval_train.jsonl",
        train,
    )

    write_jsonl(
        OUT_DIR / "retrieval_validation.jsonl",
        validation,
    )

    write_jsonl(
        OUT_DIR / "retrieval_test.jsonl",
        test,
    )

    print()
    print("VEDABOT RETRIEVAL CORPUS READY")
    print("--------------------------------")
    print(f"Total:      {len(corpus)}")
    print(f"Train:      {len(train)}")
    print(f"Validation: {len(validation)}")
    print(f"Test:       {len(test)}")
    print()
    print(f"Saved to: {OUT_DIR}")


if __name__ == "__main__":
    main()