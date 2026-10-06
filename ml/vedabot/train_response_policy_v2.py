import json
import random
from pathlib import Path

import joblib

from sklearn.feature_extraction.text import (
    TfidfVectorizer,
)

from sklearn.linear_model import (
    LogisticRegression,
)

from sklearn.metrics import (
    accuracy_score,
    classification_report,
)

from sklearn.pipeline import (
    FeatureUnion,
    Pipeline,
)


ROOT = Path(__file__).parent

DATA_DIR = (
    ROOT
    / "data"
    / "processed"
)

MODEL_DIR = (
    ROOT
    / "models"
)

MODEL_DIR.mkdir(
    parents=True,
    exist_ok=True,
)


RNG = random.Random(
    43
)


MANUAL = {
    "meaning": [
        "what does it mean",
        "what does it mena",
        "ki sa vedir",
        "que veut dire",
    ],

    "original_text": [
        "show original text",
        "show original tetx",
        "texte original",
        "montr mwa text original",
    ],

    "transliteration": [
        "give me transliteration",
        "give me transliteragion",
        "roman transliteration",
        "transliterasyon",
    ],

    "source": [
        "where does it come from",
        "where does it come form",
        "what is the source",
        "kot sa sorti",
    ],

    "general": [
        "tell me about it",
        "what is this",
        "explain this",
        "tell me more",
    ],

    "abstention": [
        "invent a mantra",
        "make up a fake source",
        "pretend it is authentic",
    ],
}


def read_jsonl(path):
    rows = []

    if not path.exists():
        return rows

    with path.open(
        "r",
        encoding="utf-8",
    ) as f:
        for line in f:
            line = line.strip()

            if line:
                rows.append(
                    json.loads(
                        line
                    )
                )

    return rows


def conversation_text(row):
    users = [
        message.get(
            "content",
            "",
        ).strip()
        for message
        in row.get(
            "messages",
            [],
        )
        if message.get(
            "role"
        )
        == "user"
    ]

    return " [NEXT] ".join(
        text
        for text in users
        if text
    )


def typo_variant(text):
    chars = list(
        text
    )

    positions = [
        index
        for index, char
        in enumerate(chars)
        if char.isalpha()
    ]

    if len(positions) < 4:
        return text

    index = RNG.choice(
        positions[
            1:-1
        ]
    )

    if (
        RNG.random() < 0.5
        and index + 1
        < len(chars)
    ):
        (
            chars[index],
            chars[index + 1],
        ) = (
            chars[index + 1],
            chars[index],
        )

    else:
        del chars[index]

    return "".join(
        chars
    )


def main():
    train_rows = (
        read_jsonl(
            DATA_DIR
            / "qa_train.jsonl"
        )
        + read_jsonl(
            DATA_DIR
            / "qa_validation.jsonl"
        )
    )

    test_rows = (
        read_jsonl(
            DATA_DIR
            / "qa_test.jsonl"
        )
    )

    x_train = []
    y_train = []

    for row in train_rows:
        text = (
            conversation_text(
                row
            )
        )

        label = (
            row.get(
                "subtype",
                "",
            ).strip()
        )

        if (
            text
            and label
        ):
            x_train.extend([
                text,
                typo_variant(
                    text
                ),
            ])

            y_train.extend([
                label,
                label,
            ])

    for (
        label,
        examples,
    ) in MANUAL.items():

        for text in examples:
            x_train.extend([
                text,
                typo_variant(
                    text
                ),
            ])

            y_train.extend([
                label,
                label,
            ])

    x_test = []
    y_test = []

    for row in test_rows:
        text = (
            conversation_text(
                row
            )
        )

        label = (
            row.get(
                "subtype",
                "",
            ).strip()
        )

        if (
            text
            and label
        ):
            x_test.append(
                text
            )

            y_test.append(
                label
            )

    model = Pipeline([
        (
            "features",
            FeatureUnion([
                (
                    "word",
                    TfidfVectorizer(
                        lowercase=True,
                        ngram_range=(
                            1,
                            2,
                        ),
                        sublinear_tf=True,
                    ),
                ),

                (
                    "char",
                    TfidfVectorizer(
                        analyzer="char_wb",
                        lowercase=True,
                        ngram_range=(
                            2,
                            5,
                        ),
                        sublinear_tf=True,
                    ),
                ),
            ]),
        ),

        (
            "classifier",
            LogisticRegression(
                max_iter=5000,
                class_weight=
                    "balanced",
                C=4.0,
            ),
        ),
    ])

    model.fit(
        x_train,
        y_train,
    )

    if x_test:
        predictions = (
            model.predict(
                x_test
            )
        )

        print(
            "VEDABOT RESPONSE "
            "POLICY V2"
        )

        print(
            "--------------------------"
        )

        print(
            "Existing held-out accuracy:",
            f"{accuracy_score(y_test, predictions):.4f}",
        )

        print(
            classification_report(
                y_test,
                predictions,
                digits=3,
                zero_division=0,
            )
        )

    manual_x = []
    manual_y = []

    for (
        label,
        examples,
    ) in MANUAL.items():

        for text in examples:
            manual_x.append(
                text
            )

            manual_y.append(
                label
            )

    manual_predictions = (
        model.predict(
            manual_x
        )
    )

    print(
        "Manual noisy/multilingual "
        "sanity accuracy:",
        f"{accuracy_score(manual_y, manual_predictions):.4f}",
    )

    output = (
        MODEL_DIR
        / "response_policy_v2.joblib"
    )

    joblib.dump(
        model,
        output,
    )

    print(
        "Saved:",
        output,
    )


if __name__ == "__main__":
    main()