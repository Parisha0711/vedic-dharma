import json
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

import joblib
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report, confusion_matrix
from sklearn.pipeline import FeatureUnion, Pipeline


BASE_DIR = Path(__file__).parent
DATA_FILE = BASE_DIR / "data" / "processed" / "content_type_examples.jsonl"
MODEL_DIR = BASE_DIR / "models"
MODEL_FILE = MODEL_DIR / "content_type_classifier.joblib"
REPORT_JSON_FILE = MODEL_DIR / "content_type_report.json"
REPORT_TEXT_FILE = MODEL_DIR / "content_type_report.txt"
METADATA_FILE = MODEL_DIR / "content_type_metadata.json"


def load_examples():
    rows = []

    with DATA_FILE.open("r", encoding="utf-8") as file:
        for line in file:
            item = json.loads(line)

            text = str(item.get("rawText", "")).strip()
            label = str(
                item.get("contentType") or item.get("correctedType") or ""
            ).strip()
            split = str(item.get("split", "")).strip()

            if text and label and split:
                rows.append(
                    {
                        "id": item.get("id", ""),
                        "text": text,
                        "label": label,
                        "split": split,
                    }
                )

    return rows


def evaluate_model(model, rows, labels):
    if not rows:
        return {
            "exampleCount": 0,
            "accuracy": None,
            "report": {},
            "confusionMatrix": [],
        }

    texts = [row["text"] for row in rows]
    expected = [row["label"] for row in rows]
    predicted = model.predict(texts)

    return {
        "exampleCount": len(rows),
        "accuracy": round(float(accuracy_score(expected, predicted)), 4),
        "report": classification_report(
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
    if not DATA_FILE.exists():
        raise FileNotFoundError(
            f"Missing {DATA_FILE}. Run build_training_corpus.py first."
        )

    rows = load_examples()
    train_rows = [row for row in rows if row["split"] == "train"]
    validation_rows = [row for row in rows if row["split"] == "validation"]
    test_rows = [row for row in rows if row["split"] == "test"]

    labels = sorted({row["label"] for row in train_rows})

    if len(train_rows) < 10:
        raise ValueError("Need at least 10 training examples.")

    if len(labels) < 2:
        raise ValueError("Need at least two content types to train a classifier.")

    unseen_labels = {
        row["label"]
        for row in validation_rows + test_rows
        if row["label"] not in labels
    }

    if unseen_labels:
        raise ValueError(
            "Validation or test data contains labels missing from training: "
            + ", ".join(sorted(unseen_labels))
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
                                max_features=30000,
                            ),
                        ),
                        (
                            "characterFeatures",
                            TfidfVectorizer(
                                analyzer="char_wb",
                                ngram_range=(3, 5),
                                sublinear_tf=True,
                                max_features=40000,
                            ),
                        ),
                    ]
                ),
            ),
            (
                "classifier",
                LogisticRegression(
                    max_iter=2500,
                    class_weight="balanced",
                ),
            ),
        ]
    )

    train_texts = [row["text"] for row in train_rows]
    train_labels = [row["label"] for row in train_rows]
    model.fit(train_texts, train_labels)

    validation_results = evaluate_model(model, validation_rows, labels)
    test_results = evaluate_model(model, test_rows, labels)

    MODEL_DIR.mkdir(parents=True, exist_ok=True)
    joblib.dump(model, MODEL_FILE)

    metadata = {
        "modelName": "vedic-dharma-content-type-classifier",
        "modelVersion": "content-type-v2-local",
        "createdAt": datetime.now(timezone.utc).isoformat(),
        "labels": labels,
        "trainingExamples": len(train_rows),
        "validationExamples": len(validation_rows),
        "testExamples": len(test_rows),
        "trainingTypeCounts": dict(
            sorted(Counter(train_labels).items())
        ),
    }

    report = {
        "metadata": metadata,
        "validation": validation_results,
        "test": test_results,
    }

    REPORT_JSON_FILE.write_text(
        json.dumps(report, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    METADATA_FILE.write_text(
        json.dumps(metadata, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    REPORT_TEXT_FILE.write_text(
        "\n".join(
            [
                "Vedic Dharma Content-Type Classifier",
                "",
                f"Labels: {', '.join(labels)}",
                f"Training examples: {len(train_rows)}",
                f"Validation examples: {len(validation_rows)}",
                f"Test examples: {len(test_rows)}",
                "",
                f"Validation accuracy: {validation_results['accuracy']}",
                f"Test accuracy: {test_results['accuracy']}",
                "",
                "The test set is currently small. Treat these metrics as a baseline.",
            ]
        ),
        encoding="utf-8",
    )

    print(f"Saved model: {MODEL_FILE}")
    print(f"Saved report: {REPORT_TEXT_FILE}")
    print(f"Validation accuracy: {validation_results['accuracy']}")
    print(f"Test accuracy: {test_results['accuracy']}")


if __name__ == "__main__":
    main()