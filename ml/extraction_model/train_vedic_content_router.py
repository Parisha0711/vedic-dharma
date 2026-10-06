import json
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

import joblib
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix
from sklearn.pipeline import FeatureUnion, Pipeline


BASE_DIR = Path(__file__).resolve().parent
PROCESSED_DIR = BASE_DIR / "data" / "processed"
MODEL_DIR = BASE_DIR / "models"

INPUT_FILE = PROCESSED_DIR / "vedic_import_chunks.jsonl"
MODEL_FILE = MODEL_DIR / "vedic_content_router.joblib"
REPORT_FILE = MODEL_DIR / "vedic_content_router_report.json"
METADATA_FILE = MODEL_DIR / "vedic_content_router_metadata.json"


def load_rows():
    with INPUT_FILE.open("r", encoding="utf-8") as file:
        return [
            json.loads(line)
            for line in file
            if line.strip()
        ]


def evaluate(model, rows, labels):
    texts = [row["text"] for row in rows]
    expected = [row["contentType"] for row in rows]
    predicted = model.predict(texts)

    return {
        "examples": len(rows),
        "accuracy": round(float(accuracy_score(expected, predicted)), 4),
        "classificationReport": classification_report(
            expected,
            predicted,
            labels=labels,
            output_dict=True,
            zero_division=0,
        ),
        "confusionMatrix": confusion_matrix(
            expected,
            predicted,
            labels=labels,
        ).tolist(),
    }


def main():
    MODEL_DIR.mkdir(parents=True, exist_ok=True)

    rows = load_rows()
    train_rows = [row for row in rows if row["split"] == "train"]
    validation_rows = [row for row in rows if row["split"] == "validation"]
    test_rows = [row for row in rows if row["split"] == "test"]

    labels = sorted(
        {row["contentType"] for row in train_rows}
    )

    model = Pipeline(
        steps=[
            (
                "features",
                FeatureUnion(
                    [
                        (
                            "wordFeatures",
                            TfidfVectorizer(
                                ngram_range=(1, 2),
                                sublinear_tf=True,
                                max_features=15000,
                            ),
                        ),
                        (
                            "characterFeatures",
                            TfidfVectorizer(
                                analyzer="char_wb",
                                ngram_range=(3, 6),
                                sublinear_tf=True,
                                max_features=30000,
                            ),
                        ),
                    ]
                ),
            ),
            (
                "classifier",
                LogisticRegression(
                    max_iter=5000,
                    class_weight="balanced",
                ),
            ),
        ]
    )

    model.fit(
        [row["text"] for row in train_rows],
        [row["contentType"] for row in train_rows],
    )

    joblib.dump(model, MODEL_FILE)

    metadata = {
        "modelName": "vedic-dharma-content-router",
        "modelVersion": "vedic-content-router-v1-local",
        "createdAt": datetime.now(timezone.utc).isoformat(),
        "labels": labels,
        "trainingExamples": len(train_rows),
        "validationExamples": len(validation_rows),
        "testExamples": len(test_rows),
        "trainingLabelCounts": dict(
            sorted(
                Counter(
                    row["contentType"]
                    for row in train_rows
                ).items()
            )
        ),
    }

    report = {
        "metadata": metadata,
        "validation": evaluate(model, validation_rows, labels),
        "test": evaluate(model, test_rows, labels),
    }

    METADATA_FILE.write_text(
        json.dumps(metadata, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    REPORT_FILE.write_text(
        json.dumps(report, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    print(f"Trained labels: {', '.join(labels)}")
    print(f"Validation accuracy: {report['validation']['accuracy']}")
    print(f"Test accuracy: {report['test']['accuracy']}")
    print(f"Model: {MODEL_FILE}")
    print(f"Report: {REPORT_FILE}")


if __name__ == "__main__":
    main()
