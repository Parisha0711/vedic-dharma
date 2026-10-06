import json
from datetime import datetime, timezone
from pathlib import Path

import joblib
from sklearn.feature_extraction.text import TfidfVectorizer


BASE_DIR = Path(__file__).resolve().parent
PROCESSED_DIR = BASE_DIR / "data" / "processed"
MODEL_DIR = BASE_DIR / "models"

INPUT_FILE = PROCESSED_DIR / "vedic_import_chunks.jsonl"
MODEL_FILE = MODEL_DIR / "vedic_source_retriever.joblib"
REPORT_FILE = MODEL_DIR / "vedic_source_retriever_report.json"


def load_rows():
    with INPUT_FILE.open("r", encoding="utf-8") as file:
        return [
            json.loads(line)
            for line in file
            if line.strip()
        ]


def main():
    MODEL_DIR.mkdir(parents=True, exist_ok=True)

    rows = load_rows()
    texts = [row["text"] for row in rows]

    # Character patterns handle Devanagari, Roman text, punctuation,
    # OCR spacing mistakes, and partial line matches.
    vectorizer = TfidfVectorizer(
        analyzer="char_wb",
        ngram_range=(3, 6),
        sublinear_tf=True,
        max_features=100000,
    )

    matrix = vectorizer.fit_transform(texts)

    items = [
        {
            "id": row["id"],
            "parentDocumentId": row["parentDocumentId"],
            "source": row["source"],
            "contentType": row["contentType"],
            "chunkIndex": row["chunkIndex"],
            "preview": row["text"][:220],
        }
        for row in rows
    ]

    payload = {
        "modelName": "vedic-dharma-source-retriever",
        "modelVersion": "vedic-source-retriever-v1-local",
        "createdAt": datetime.now(timezone.utc).isoformat(),
        "vectorizer": vectorizer,
        "matrix": matrix,
        "items": items,
    }

    joblib.dump(payload, MODEL_FILE)

    report = {
        "modelName": payload["modelName"],
        "modelVersion": payload["modelVersion"],
        "chunksIndexed": len(items),
        "documentsIndexed": len(
            {item["parentDocumentId"] for item in items}
        ),
        "sourcesIndexed": len(
            {item["source"] for item in items}
        ),
        "contentTypesIndexed": sorted(
            {item["contentType"] for item in items}
        ),
    }

    REPORT_FILE.write_text(
        json.dumps(report, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    print(f"Indexed {report['chunksIndexed']} approved Vedic text chunks")
    print(f"Sources indexed: {report['sourcesIndexed']}")
    print(f"Model: {MODEL_FILE}")
    print(f"Report: {REPORT_FILE}")


if __name__ == "__main__":
    main()