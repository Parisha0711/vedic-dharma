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
    confusion_matrix,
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


RNG = random.Random(52)


EXTRA = {
    "greeting": [
        "hello vedabot",
        "hey vedabot",
        "hi there",
        "hii",
        "hiii",
        "namaste",
        "namaskar",
        "good morning",
        "good evening",
        "bonjour",
        "salut",
        "bonsoir",
        "coucou",
        "hey bot",
        "yo vedabot",
    ],

    "capabilities": [
        "what can you do",
        "what do you know",
        "what else do you know",
        "what else can you do",
        "what can i ask you",
        "what can i ask u",
        "how can you help me",
        "tell me what you know",
        "show me what you can do",
        "what are your abilities",
        "what are your capabilities",
        "what information do you have",
        "what is in your knowledge base",
        "what can vedabot answer",
        "how smart are you",
        "what can vedabot do",
        "tu peux faire quoi",
        "que peux tu faire",
        "qu est ce que tu sais",
        "que sais tu",
        "comment peux tu m aider",
        "ki to kapav fer",
        "ki to kone",
        "ki mo kapav demann twa",
    ],

    "mantra_search": [
        "show me a mantra",
        "show mantras",
        "list the mantras",
        "what mantras are available",
        "which mantras do you know",
        "find a mantra",
        "find gayatri mantra",
        "show gayatri mantra",
        "tell me about gayatri mantra",
        "what is gayatri mantra",
        "what is the gayatri mantra",
        "tell me about achaman mantra",
        "show pranayama mantra",
        "find marjan mantra",
        "which mantra should i read",
        "show me the stored mantra",
        "do you have gayatri mantra",
        "where is gayatri mantra",
        "montre moi un mantra",
        "montre les mantras",
        "trouve gayatri mantra",
        "quel mantra est disponible",
        "ki mantra to ena",
        "montr mwa mantra",
        "mo anvi trouv gayatri mantra",
    ],

    "mantra_meaning": [
        "what does gayatri mantra mean",
        "what is the meaning of gayatri mantra",
        "explain gayatri mantra",
        "explain the gayatri mantra",
        "meaning of gayatri",
        "tell me gayatri meaning",
        "what does achaman mantra mean",
        "explain pranayama mantra",
        "what is the meaning of this mantra",
        "explain this mantra simply",
        "tell me what this mantra means",
        "what is this mantra saying",
        "help me understand this mantra",
        "can you explain the meaning",
        "what does gayatri mena",
        "what does gayatri mantr mean",
        "que veut dire gayatri mantra",
        "quelle est la signification du mantra",
        "explique le mantra gayatri",
        "ki gayatri vedir",
        "explike mwa gayatri",
    ],

    "bhajan_search": [
        "show me a bhajan",
        "show bhajans",
        "list bhajans",
        "find a bhajan",
        "what bhajans do you have",
        "which bhajans are available",
        "do you know any bhajans",
        "find devotional songs",
        "show devotional songs",
        "tell me about a bhajan",
        "show bhajann",
        "find bhajn",
        "montre moi un bhajan",
        "quels bhajans sont disponibles",
        "ki bhajan to ena",
        "montr mwa bhajan",
    ],

    "festival_info": [
        "show festivals",
        "list festivals",
        "what festivals are available",
        "which festivals do you know",
        "tell me about a festival",
        "tell me about diwali",
        "what is diwali",
        "festival information",
        "show festival calendar",
        "what festivals are in the calendar",
        "what festival comes next",
        "tell me about the stored festivals",
        "tell me bout diwali",
        "show festvals",
        "quels festivals sont disponibles",
        "parle moi de diwali",
        "ki festival ena",
        "montr mwa festival",
    ],

    "prayer_set": [
        "show prayer sets",
        "list prayer sets",
        "show morning prayer",
        "tell me about morning prayer",
        "what is morning prayer",
        "what prayer sets are available",
        "which prayers do you have",
        "show me a prayer sequence",
        "show the prayer sequence",
        "what is included in morning prayer",
        "what does morning prayer include",
        "show the steps of morning prayer",
        "give me the prayer order",
        "show my stored prayer sets",
        "show prayer set",
        "show prayr sets",
        "show mornng prayer",
        "montre les prieres",
        "montre la priere du matin",
        "ki prayer set ena",
        "montr mwa morning prayer",
    ],

    "vedic_resource": [
        "show vedic resources",
        "show the pdfs",
        "list pdf resources",
        "what pdfs are available",
        "find a vedic book",
        "find a vedic document",
        "show documents",
        "show books",
        "what resources do you have",
        "open vedic resources",
        "find a pdf",
        "show vedic pdf",
        "what can i read",
        "show reading material",
        "show resoruces",
        "find a vedic documnt",
        "montre les ressources",
        "montre les pdf",
        "ki pdf ena",
        "ki resource to ena",
    ],

    "unsupported": [
        "invent a mantra",
        "invent a new mantra",
        "make up a mantra",
        "make up a fake mantra",
        "create a new sanskrit prayer",
        "invent a sanskrit prayer",
        "write an authentic vedic verse yourself",
        "make up a vedic teaching",
        "pretend this is authentic",
        "give me a fake source",
        "make up a source",
        "invent a religious teaching",
        "fabricate a mantra",
        "invent a mantrea",
        "make a fake mantar",
        "invente un faux mantra",
        "invente une priere vedique",
        "fer enn mantra fake",
        "invent enn mantra",
    ],
}


TYPO_REPLACEMENTS = {
    "meaning": [
        "mena",
        "meaining",
        "meanig",
    ],

    "mantra": [
        "mantr",
        "mantar",
        "mantrea",
    ],

    "bhajan": [
        "bhajn",
        "bhajann",
    ],

    "prayer": [
        "pryaer",
        "prayr",
    ],

    "festival": [
        "festval",
        "festvals",
    ],

    "resource": [
        "resorce",
        "resoruces",
    ],

    "document": [
        "documnt",
        "docment",
    ],
}


def make_typo(text):
    output = text

    candidates = [
        word
        for word
        in TYPO_REPLACEMENTS
        if word in output.lower()
    ]

    if candidates:
        word = RNG.choice(
            candidates
        )

        replacement = RNG.choice(
            TYPO_REPLACEMENTS[
                word
            ]
        )

        start = (
            output.lower()
            .find(word)
        )

        if start >= 0:
            output = (
                output[:start]
                + replacement
                + output[
                    start
                    + len(word):
                ]
            )

            return output

    chars = list(
        output
    )

    positions = [
        i
        for i, char
        in enumerate(chars)
        if char.isalpha()
    ]

    if len(positions) < 5:
        return output

    index = RNG.choice(
        positions[
            1:-1
        ]
    )

    operation = RNG.choice([
        "swap",
        "delete",
        "duplicate",
    ])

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


def collect_examples():
    rows = []

    for (
        label,
        examples,
    ) in INTENT_EXAMPLES.items():
        for text in examples:
            rows.append(
                (
                    text,
                    label,
                )
            )

    for (
        label,
        examples,
    ) in EXTRA.items():
        for text in examples:
            rows.append(
                (
                    text,
                    label,
                )
            )

    unique = {}

    for text, label in rows:
        key = (
            text.strip()
            .casefold()
        )

        if key not in unique:
            unique[key] = (
                text,
                label,
            )

    return list(
        unique.values()
    )


def build_model():
    return Pipeline([
        (
            "features",
            FeatureUnion([
                (
                    "word",
                    TfidfVectorizer(
                        lowercase=True,
                        strip_accents=
                            "unicode",
                        ngram_range=(
                            1,
                            3,
                        ),
                        min_df=1,
                        sublinear_tf=True,
                        max_features=
                            30000,
                    ),
                ),

                (
                    "char",
                    TfidfVectorizer(
                        analyzer=
                            "char_wb",
                        lowercase=True,
                        strip_accents=
                            "unicode",
                        ngram_range=(
                            2,
                            6,
                        ),
                        min_df=1,
                        sublinear_tf=True,
                        max_features=
                            45000,
                    ),
                ),
            ]),
        ),

        (
            "classifier",
LogisticRegression(
    max_iter=8000,
    class_weight="balanced",
    C=5.0,
    solver="lbfgs",
),
        ),
    ])


def main():
    rows = (
        collect_examples()
    )

    texts = [
        text
        for text, _
        in rows
    ]

    labels = [
        label
        for _, label
        in rows
    ]

    (
        x_train,
        x_test,
        y_train,
        y_test,
    ) = train_test_split(
        texts,
        labels,
        test_size=0.25,
        random_state=52,
        stratify=labels,
    )

    training_x = list(
        x_train
    )

    training_y = list(
        y_train
    )

    for text, label in zip(
        x_train,
        y_train,
    ):
        training_x.extend([
            make_typo(text),
            make_typo(text),
        ])

        training_y.extend([
            label,
            label,
        ])

    model = (
        build_model()
    )

    model.fit(
        training_x,
        training_y,
    )

    clean_predictions = (
        model.predict(
            x_test
        )
    )

    noisy_test = [
        make_typo(text)
        for text in x_test
    ]

    noisy_predictions = (
        model.predict(
            noisy_test
        )
    )

    print(
        "VEDABOT INTENT V3"
    )

    print(
        "-----------------"
    )

    print(
        "Unique base examples:",
        len(rows),
    )

    print(
        "Training after noise:",
        len(training_x),
    )

    print(
        "Held-out clean:",
        len(x_test),
    )

    print()

    print(
        "Clean accuracy:",
        f"{accuracy_score(y_test, clean_predictions):.4f}",
    )

    print(
        "Noisy accuracy:",
        f"{accuracy_score(y_test, noisy_predictions):.4f}",
    )

    print()

    print(
        classification_report(
            y_test,
            clean_predictions,
            digits=3,
            zero_division=0,
        )
    )

    labels_sorted = sorted(
        set(labels)
    )

    print(
        "Confusion matrix labels:"
    )

    print(
        labels_sorted
    )

    print(
        confusion_matrix(
            y_test,
            clean_predictions,
            labels=
                labels_sorted,
        )
    )

    sanity = [
        "hi",
        "what else do u know",
        "ki to kapav fer",
        "what is gayatri mantra",
        "what does gayatri mena",
        "show bhajann",
        "tell me bout diwali",
        "show mornng prayer",
        "show resoruces",
        "invent a mantrea",
    ]

    print(
        "\nSANITY CHECK"
    )

    print(
        "------------"
    )

    for text in sanity:
        prediction = (
            model.predict(
                [text]
            )[0]
        )

        confidence = (
            model.predict_proba(
                [text]
            ).max()
        )

        print(
            f"{text:<32}"
            f" -> "
            f"{prediction:<20}"
            f"{confidence:.3f}"
        )

    output = (
        MODEL_DIR
        / "intent_classifier_v3.joblib"
    )

    joblib.dump(
        model,
        output,
    )

    print(
        "\nSaved:",
        output,
    )


if __name__ == "__main__":
    main()