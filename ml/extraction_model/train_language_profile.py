import io
import json
import random
import zipfile
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path

import joblib
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report
from sklearn.pipeline import FeatureUnion, Pipeline


BASE_DIR = Path(__file__).resolve().parent
RAW_DIR = BASE_DIR / "data" / "raw"
PROCESSED_DIR = BASE_DIR / "data" / "processed"
MODEL_DIR = BASE_DIR / "models"

AKSHARANTAR_DIR = RAW_DIR / "aksharantar"
SAAMAYIK_DIR = RAW_DIR / "saamayik"

DATASET_FILE = PROCESSED_DIR / "language_profile_examples.jsonl"
MODEL_FILE = MODEL_DIR / "language_profile_classifier.joblib"
REPORT_FILE = MODEL_DIR / "language_profile_report.json"
METADATA_FILE = MODEL_DIR / "language_profile_metadata.json"

SPLITS = {
    "train": "train",
    "validation": "valid",
    "test": "test",
}

LIMITS = {
    "train": 10000,
    "validation": 1500,
    "test": 1500,
}


def reservoir_sample(items, limit, seed):
    random_generator = random.Random(seed)
    selected = []
    seen = 0

    for item in items:
        seen += 1

        if len(selected) < limit:
            selected.append(item)
            continue

        index = random_generator.randrange(seen)

        if index < limit:
            selected[index] = item

    return selected


def iter_aksharantar_pairs(zip_path, prefix, split_name):
    member_name = f"{prefix}_{SPLITS[split_name]}.json"

    with zipfile.ZipFile(zip_path) as archive:
        with io.TextIOWrapper(
            archive.open(member_name),
            encoding="utf-8-sig",
        ) as file:
            for line in file:
                line = line.strip().rstrip(",")

                if not line or line in {"[", "]"}:
                    continue

                try:
                    item = json.loads(line)
                except json.JSONDecodeError:
                    continue

                native_text = str(item.get("native word", "")).strip()
                roman_text = str(item.get("english word", "")).strip()

                if len(native_text) < 2 or len(roman_text) < 2:
                    continue

                yield {
                    "id": str(item.get("unique_identifier", "")).strip(),
                    "native": native_text,
                    "roman": roman_text,
                    "source": str(item.get("source", "")).strip(),
                }


def iter_saamayik_rows(split_name):
    file_path = SAAMAYIK_DIR / f"{split_name}.jsonl"

    with file_path.open("r", encoding="utf-8") as file:
        for line in file:
            item = json.loads(line)

            sanskrit_text = str(item.get("sanskritDevanagari", "")).strip()
            english_text = str(item.get("english", "")).strip()

            if len(sanskrit_text) < 2 or len(english_text) < 2:
                continue

            yield {
                "id": str(item.get("id", "")).strip(),
                "sanskrit": sanskrit_text,
                "english": english_text,
            }


def create_row(identifier, text, label, split_name, source):
    return {
        "id": f"{source}-{split_name}-{label}-{identifier}",
        "text": text,
        "label": label,
        "split": split_name,
        "source": source,
    }


def build_language_dataset():
    rows = []

    aksharantar_sources = [
        {
            "prefix": "san",
            "zipPath": AKSHARANTAR_DIR / "san.zip",
            "nativeLabel": "sanskrit_devanagari",
            "romanLabel": "roman_sanskrit",
            "source": "aksharantar_sanskrit",
        },
        {
            "prefix": "hin",
            "zipPath": AKSHARANTAR_DIR / "hin.zip",
            "nativeLabel": "hindi_devanagari",
            "romanLabel": "roman_hindi",
            "source": "aksharantar_hindi",
        },
    ]

    for source_config in aksharantar_sources:
        for split_name, limit in LIMITS.items():
            pairs = reservoir_sample(
                iter_aksharantar_pairs(
                    source_config["zipPath"],
                    source_config["prefix"],
                    split_name,
                ),
                limit,
                f"{source_config['prefix']}-{split_name}",
            )

            for pair in pairs:
                identifier = pair["id"] or str(len(rows))

                rows.append(
                    create_row(
                        identifier,
                        pair["native"],
                        source_config["nativeLabel"],
                        split_name,
                        source_config["source"],
                    )
                )

                rows.append(
                    create_row(
                        identifier,
                        pair["roman"],
                        source_config["romanLabel"],
                        split_name,
                        source_config["source"],
                    )
                )

    for split_name, limit in LIMITS.items():
        examples = reservoir_sample(
            iter_saamayik_rows(split_name),
            limit,
            f"saamayik-{split_name}",
        )

        for item in examples:
            identifier = item["id"] or str(len(rows))

            rows.append(
                create_row(
                    identifier,
                    item["sanskrit"],
                    "sanskrit_devanagari",
                    split_name,
                    "saamayik",
                )
            )

            rows.append(
                create_row(
                    identifier,
                    item["english"],
                    "english",
                    split_name,
                    "saamayik",
                )
            )

    rows.sort(key=lambda row: (row["split"], row["label"], row["id"]))
    return rows


def write_jsonl(file_path, rows):
    with file_path.open("w", encoding="utf-8") as file:
        for row in rows:
            file.write(json.dumps(row, ensure_ascii=False) + "\n")


def evaluate(model, rows, labels):
    texts = [row["text"] for row in rows]
    expected = [row["label"] for row in rows]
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
    }


def main():
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
    MODEL_DIR.mkdir(parents=True, exist_ok=True)

    rows = build_language_dataset()
    write_jsonl(DATASET_FILE, rows)

    train_rows = [row for row in rows if row["split"] == "train"]
    validation_rows = [row for row in rows if row["split"] == "validation"]
    test_rows = [row for row in rows if row["split"] == "test"]

    labels = sorted({row["label"] for row in train_rows})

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
                                ngram_range=(2, 6),
                                sublinear_tf=True,
                                max_features=50000,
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

    model.fit(
        [row["text"] for row in train_rows],
        [row["label"] for row in train_rows],
    )

    joblib.dump(model, MODEL_FILE)

    metadata = {
        "modelName": "vedic-dharma-language-profile-classifier",
        "modelVersion": "language-profile-v1-local",
        "createdAt": datetime.now(timezone.utc).isoformat(),
        "labels": labels,
        "trainingExamples": len(train_rows),
        "validationExamples": len(validation_rows),
        "testExamples": len(test_rows),
        "trainingLabelCounts": dict(
            sorted(Counter(row["label"] for row in train_rows).items())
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

    print(f"Built {len(rows)} language-profile examples")
    print(f"Labels: {', '.join(labels)}")
    print(f"Validation accuracy: {report['validation']['accuracy']}")
    print(f"Test accuracy: {report['test']['accuracy']}")
    print(f"Dataset: {DATASET_FILE}")
    print(f"Model: {MODEL_FILE}")
    print(f"Report: {REPORT_FILE}")


if __name__ == "__main__":
    main()