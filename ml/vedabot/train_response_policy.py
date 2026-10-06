import json
from pathlib import Path

import joblib
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report
from sklearn.pipeline import FeatureUnion, Pipeline


ROOT = Path(__file__).parent
DATA_DIR = ROOT / "data" / "processed"
MODEL_DIR = ROOT / "models"

MODEL_DIR.mkdir(parents=True, exist_ok=True)


def load_jsonl(path):
    rows = []

    if not path.exists():
        return rows

    with path.open("r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()

            if line:
                rows.append(json.loads(line))

    return rows


def conversation_text(row):
    messages = row.get("messages", [])

    user_messages = []

    for message in messages:
        if message.get("role") == "user":
            text = message.get("content", "").strip()

            if text:
                user_messages.append(text)

    return " [NEXT] ".join(user_messages)


def prepare(rows):
    texts = []
    labels = []

    for row in rows:
        text = conversation_text(row)
        label = row.get("subtype", "").strip()

        if text and label:
            texts.append(text)
            labels.append(label)

    return texts, labels


def main():
    train_rows = load_jsonl(
        DATA_DIR / "qa_train.jsonl"
    )

    validation_rows = load_jsonl(
        DATA_DIR / "qa_validation.jsonl"
    )

    test_rows = load_jsonl(
        DATA_DIR / "qa_test.jsonl"
    )

    x_train, y_train = prepare(train_rows)
    x_validation, y_validation = prepare(validation_rows)
    x_test, y_test = prepare(test_rows)

    model = Pipeline([
        (
            "features",
            FeatureUnion([
                (
                    "word",
                    TfidfVectorizer(
                        lowercase=True,
                        ngram_range=(1, 2),
                        sublinear_tf=True,
                    ),
                ),
                (
                    "char",
                    TfidfVectorizer(
                        analyzer="char_wb",
                        lowercase=True,
                        ngram_range=(3, 5),
                        sublinear_tf=True,
                    ),
                ),
            ]),
        ),
        (
            "classifier",
            LogisticRegression(
                max_iter=4000,
                class_weight="balanced",
                C=3.0,
            ),
        ),
    ])

    model.fit(x_train, y_train)

    model_path = MODEL_DIR / "response_policy.joblib"

    joblib.dump(
        model,
        model_path,
    )

    print()
    print("VEDABOT RESPONSE POLICY")
    print("-----------------------")
    print(f"Train:      {len(x_train)}")
    print(f"Validation: {len(x_validation)}")
    print(f"Test:       {len(x_test)}")

    if x_validation:
        validation_predictions = model.predict(
            x_validation
        )

        validation_accuracy = accuracy_score(
            y_validation,
            validation_predictions,
        )

        print(
            f"Validation accuracy: "
            f"{validation_accuracy:.4f}"
        )

    if x_test:
        predictions = model.predict(
            x_test
        )

        test_accuracy = accuracy_score(
            y_test,
            predictions,
        )

        report = classification_report(
            y_test,
            predictions,
            digits=3,
            zero_division=0,
        )

        print(
            f"Test accuracy: "
            f"{test_accuracy:.4f}"
        )

        print()
        print(report)

        report_path = (
            MODEL_DIR
            / "response_policy_report.txt"
        )

        with report_path.open(
            "w",
            encoding="utf-8",
        ) as f:
            f.write(
                f"Test accuracy: "
                f"{test_accuracy:.4f}\n\n"
            )
            f.write(report)

    print()
    print(f"Saved: {model_path}")


if __name__ == "__main__":
    main()