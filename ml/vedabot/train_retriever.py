import json
from pathlib import Path

import joblib

from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.pipeline import FeatureUnion


ROOT = Path(__file__).parent

PASSAGE_FILE = (
    ROOT
    / "data"
    / "processed"
    / "retrieval_corpus.jsonl"
)

RAW_DIR = ROOT / "data" / "raw"
MODEL_DIR = ROOT / "models"

MODEL_DIR.mkdir(parents=True, exist_ok=True)


COLLECTION_TYPES = {
    "mantras": "mantra",
    "bhajans": "bhajan",
    "festivals": "festival",
    "prayer_sets": "prayer_set",
    "pdf_resources": "pdf_resource",
}


BLOCKED_FIELDS = {
    "createdAt",
    "updatedAt",
    "created_at",
    "updated_at",
    "imageUrl",
    "imageURL",
    "storagePath",
    "downloadUrl",
    "url",
    "uid",
}


def read_jsonl(path):
    rows = []

    if not path.exists():
        return rows

    with path.open("r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()

            if line:
                rows.append(json.loads(line))

    return rows


def collect_strings(value, key=None):
    strings = []

    if key in BLOCKED_FIELDS:
        return strings

    if isinstance(value, str):
        value = value.strip()

        if value:
            strings.append(
                f"{key}: {value}"
                if key
                else value
            )

    elif isinstance(value, dict):
        for child_key, child_value in value.items():
            strings.extend(
                collect_strings(
                    child_value,
                    child_key,
                )
            )

    elif isinstance(value, list):
        for item in value:
            strings.extend(
                collect_strings(
                    item,
                    key,
                )
            )

    return strings


def load_passages():
    rows = []

    for row in read_jsonl(PASSAGE_FILE):
        text = row.get("text", "").strip()

        if not text:
            continue

        item = dict(row)
        item["structured"] = False

        rows.append(item)

    return rows


def load_firestore_records():
    rows = []

    for collection, content_type in COLLECTION_TYPES.items():
        path = RAW_DIR / f"{collection}.json"

        if not path.exists():
            continue

        with path.open("r", encoding="utf-8") as f:
            documents = json.load(f)

        for document in documents:
            if not isinstance(document, dict):
                continue

            document_id = str(
                document.get("id", "")
            )

            strings = []

            # Put title/name first because these are
            # extremely important for retrieval.
            for key in [
                "title",
                "name",
                "englishTitle",
                "displayName",
            ]:
                value = document.get(key)

                if isinstance(value, str) and value.strip():
                    strings.append(
                        f"{key}: {value.strip()}"
                    )

            strings.extend(
                collect_strings(document)
            )

            text = "\n".join(strings).strip()

            if not text:
                continue

            rows.append({
                "id": f"firestore-{collection}-{document_id}",
                "parent_id": document_id,
                "text": text,
                "content_type": content_type,
                "source": f"Vedic Dharma {collection}",
                "split": "live",
                "provenance": "firestore",
                "structured": True,
            })

    return rows


def main():
    rows = load_passages()
    structured_rows = load_firestore_records()

    rows.extend(structured_rows)

    texts = []

    for row in rows:
        index_parts = []

        for field in [
            "source_name",
            "source",
            "authority_class",
            "structure_reference",
            "translator",
        ]:
            value = row.get(field)

            if value:
                index_parts.append(
                    str(value)
                )

        index_parts.append(
            row["text"]
        )

        texts.append(
            "\n".join(index_parts)
        )

    vectorizer = FeatureUnion([
        (
            "word",
            TfidfVectorizer(
                lowercase=True,
                strip_accents="unicode",
                ngram_range=(1, 2),
                sublinear_tf=True,
                max_features=40000,
            ),
        ),
        (
            "char",
            TfidfVectorizer(
                analyzer="char_wb",
                lowercase=True,
                strip_accents="unicode",
                ngram_range=(3, 5),
                sublinear_tf=True,
                max_features=40000,
            ),
        ),
    ])

    matrix = vectorizer.fit_transform(texts)

    joblib.dump(
        vectorizer,
        MODEL_DIR / "retriever_vectorizer.joblib",
    )

    joblib.dump(
        matrix,
        MODEL_DIR / "retriever_matrix.joblib",
    )

    with (
        MODEL_DIR / "retriever_corpus.json"
    ).open("w", encoding="utf-8") as f:
        json.dump(
            rows,
            f,
            ensure_ascii=False,
            indent=2,
        )

    print()
    print("VEDABOT HYBRID RETRIEVER TRAINED")
    print("--------------------------------")
    print(f"Passages:   {len(rows) - len(structured_rows)}")
    print(f"Structured: {len(structured_rows)}")
    print(f"Total:      {len(rows)}")
    print(f"Matrix:     {matrix.shape}")


if __name__ == "__main__":
    main()