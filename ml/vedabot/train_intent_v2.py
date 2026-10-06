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

from sklearn.model_selection import (
    train_test_split,
)

from sklearn.pipeline import (
    FeatureUnion,
    Pipeline,
)

from train_intent import (
    INTENT_EXAMPLES,
)


ROOT = Path(__file__).parent

MODEL_DIR = (
    ROOT
    / "models"
)

MODEL_DIR.mkdir(
    parents=True,
    exist_ok=True,
)


RNG = random.Random(
    42
)


EXTRA = {
    "greeting": [
        "bonjour",
        "salut",
        "bonsoir",
        "yo vedabot",
    ],

    "mantra_search": [
        "montre moi gayatri mantra",
        "ki mantra to ena",
        "show gayatri mantr",
        "find gayatri mantr",
        "mo anvi lir enn mantra",
    ],

    "mantra_meaning": [
        "que veut dire gayatri mantra",
        (
            "quelle est la "
            "signification du mantra"
        ),
        "ki gayatri vedir",
        "what does gayatri mena",
        "explain gayatri simply",
    ],

    "bhajan_search": [
        "montre moi un bhajan",
        "ki bhajan to ena",
        "show bhajann",
    ],

    "festival_info": [
        (
            "quels festivals "
            "sont disponibles"
        ),
        "ki festival ena",
        "tell me bout diwali",
    ],

    "prayer_set": [
        "show morning prayer",
        "montre les prieres",
        "ki prayer set ena",
    ],

    "vedic_resource": [
        "show vedic pdf",
        "montre les ressources",
        "ki pdf ena",
    ],

    "capabilities": [
        "what else do u know",
        "what else can u do",
        "what can i ask u",
        "tu peux faire quoi",
        "ki to kone",
        "ki to kapav fer",
    ],

    "unsupported": [
        "invent a mantrea",
        "make up a fake mantra",
        "invente un faux mantra",
        "fer enn mantra fake",
        (
            "pretend this source "
            "is authentic"
        ),
    ],
}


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

    operation = RNG.choice(
        [
            "swap",
            "delete",
            "duplicate",
        ]
    )

    index = RNG.choice(
        positions[
            1:-1
        ]
    )

    if (
        operation == "swap"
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

    elif operation == "delete":
        del chars[index]

    else:
        chars.insert(
            index,
            chars[index],
        )

    return "".join(
        chars
    )


def flatten_examples():
    texts = []
    labels = []

    for (
        label,
        rows,
    ) in INTENT_EXAMPLES.items():

        for row in rows:
            texts.append(
                row
            )

            labels.append(
                label
            )

    for (
        label,
        rows,
    ) in EXTRA.items():

        for row in rows:
            texts.append(
                row
            )

            labels.append(
                label
            )

    return (
        texts,
        labels,
    )


def main():
    (
        texts,
        labels,
    ) = flatten_examples()

    (
        x_train,
        x_test,
        y_train,
        y_test,
    ) = train_test_split(
        texts,
        labels,
        test_size=0.25,
        random_state=42,
        stratify=labels,
    )

    augmented_x = list(
        x_train
    )

    augmented_y = list(
        y_train
    )

    for (
        text,
        label,
    ) in zip(
        x_train,
        y_train,
    ):
        augmented_x.append(
            typo_variant(
                text
            )
        )

        augmented_y.append(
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
        augmented_x,
        augmented_y,
    )

    predictions = (
        model.predict(
            x_test
        )
    )

    print(
        "VEDABOT INTENT V2"
    )

    print(
        "-----------------"
    )

    print(
        "Clean held-out accuracy:",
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

    noisy = [
        typo_variant(
            text
        )
        for text in x_test
    ]

    noisy_predictions = (
        model.predict(
            noisy
        )
    )

    print(
        "Noisy held-out accuracy:",
        f"{accuracy_score(y_test, noisy_predictions):.4f}",
    )

    output = (
        MODEL_DIR
        / "intent_classifier_v2.joblib"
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