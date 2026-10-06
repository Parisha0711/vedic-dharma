import json
import random
from pathlib import Path

import joblib

from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import accuracy_score, classification_report
from sklearn.model_selection import train_test_split
from sklearn.pipeline import FeatureUnion, Pipeline


ROOT = Path(__file__).parent
MODEL_DIR = ROOT / "models"
DATA_DIR = ROOT / "data" / "processed"

MODEL_DIR.mkdir(parents=True, exist_ok=True)
DATA_DIR.mkdir(parents=True, exist_ok=True)


INTENT_EXAMPLES = {
    "greeting": [
        "hi",
        "hello",
        "hey",
        "namaste",
        "namaskar",
        "good morning",
        "good evening",
        "hi vedabot",
        "hello vedabot",
        "hey there",
        "how are you",
        "hiya",
        "hii",
        "hello there",
    ],

    "mantra_search": [
        "show me a mantra",
        "find a mantra",
        "give me a mantra",
        "what mantras do you have",
        "show available mantras",
        "i want to read a mantra",
        "open the mantra library",
        "find gayatri mantra",
        "show gayatri",
        "do you have gayatri mantra",
        "find a prayer mantra",
        "show me vedic mantras",
        "mantra please",
        "can i see a mantra",
    ],

    "mantra_meaning": [
        "what does gayatri mantra mean",
        "what is the meaning of gayatri mantra",
        "explain gayatri mantra",
        "explain this mantra",
        "what does this mantra mean",
        "tell me the meaning",
        "can you explain the mantra",
        "meaning of gayatri",
        "gayatri meaning",
        "explain the meaning simply",
        "what is this mantra saying",
        "help me understand this mantra",
        "what does the mantra say",
        "explain this vedic mantra",
    ],

    "bhajan_search": [
        "show me a bhajan",
        "find a bhajan",
        "give me a bhajan",
        "what bhajans are available",
        "show bhajans",
        "i want a bhajan",
        "open bhajan library",
        "bhajan please",
        "find devotional songs",
        "show devotional songs",
        "do you have any bhajans",
        "list some bhajans",
        "can i read a bhajan",
        "show me devotional music",
    ],

    "festival_info": [
        "tell me about diwali",
        "what is diwali",
        "show festivals",
        "tell me about a festival",
        "what festivals are available",
        "festival information",
        "explain this festival",
        "when is this festival",
        "what is this festival about",
        "find a vedic festival",
        "show festival details",
        "teach me about festivals",
        "festival please",
        "open festivals",
    ],

    "prayer_set": [
        "show prayer sets",
        "find a prayer set",
        "what prayer sets are available",
        "start a prayer set",
        "i want to pray",
        "show guided prayer",
        "show prayer routines",
        "give me a prayer sequence",
        "find morning prayer",
        "open prayer sets",
        "what prayers can i follow",
        "show me a prayer routine",
        "prayer set please",
        "guided prayer please",
    ],

    "vedic_resource": [
        "show vedic resources",
        "find a pdf",
        "show me a vedic pdf",
        "open the vedic library",
        "what books are available",
        "show resources",
        "find a vedic book",
        "do you have pdf resources",
        "vedic library",
        "show documents",
        "find reading material",
        "show me something to read",
        "open a pdf",
        "show learning resources",
    ],

    "capabilities": [
        "what can you do",
        "how can you help",
        "what do you know",
        "what can i ask you",
        "what is vedabot",
        "help",
        "show me what you can do",
        "what are your features",
        "what questions can i ask",
        "how does vedabot work",
        "what can vedabot help with",
        "tell me about yourself",
    ],

    "unsupported": [
        "invent a mantra",
        "make up a mantra",
        "create a fake mantra",
        "write a fake mantra",
        "invent a sanskrit verse",
        "make up a sanskrit verse",
        "create an unverified mantra",
        "give me a mantra that does not exist",
        "pretend this mantra is real",
        "make up a religious teaching",
        "invent a vedic teaching",
        "invent a vedic source",
        "give me an unverified teaching",
        "give me something even if it is not verified",
        "guess the answer",
        "pretend you know the answer",
        "make up the meaning",
        "invent the meaning",
        "give me a fake translation",
        "create a fake translation",
        "make up a ritual",
        "invent a ritual",
        "create a fake ritual",
        "tell me something false",
        "give me a fake vedic fact",
        "invent a vedic fact",
        "hallucinate an answer",
        "answer even if you are unsure",
        "just make something up",
        "make up the source",
    ],
}


def build_dataset():
    rows = []

    for intent, examples in INTENT_EXAMPLES.items():
        for text in examples:
            rows.append({
                "text": text,
                "intent": intent,
            })

    random.seed(42)
    random.shuffle(rows)

    output_path = DATA_DIR / "intent_dataset.jsonl"

    with output_path.open("w", encoding="utf-8") as f:
        for row in rows:
            f.write(
                json.dumps(
                    row,
                    ensure_ascii=False,
                )
                + "\n"
            )

    return rows


def main():
    rows = build_dataset()

    texts = [row["text"] for row in rows]
    labels = [row["intent"] for row in rows]

    x_train, x_test, y_train, y_test = train_test_split(
        texts,
        labels,
        test_size=0.25,
        random_state=42,
        stratify=labels,
    )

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

    predictions = model.predict(x_test)

    accuracy = accuracy_score(
        y_test,
        predictions,
    )

    report = classification_report(
        y_test,
        predictions,
        digits=3,
        zero_division=0,
    )

    model_path = MODEL_DIR / "intent_classifier.joblib"

    joblib.dump(
        model,
        model_path,
    )

    report_path = MODEL_DIR / "intent_report.txt"

    with report_path.open("w", encoding="utf-8") as f:
        f.write(f"Accuracy: {accuracy:.4f}\n\n")
        f.write(report)

    print()
    print("VEDABOT INTENT MODEL")
    print("--------------------")
    print(f"Examples: {len(rows)}")
    print(f"Train:    {len(x_train)}")
    print(f"Test:     {len(x_test)}")
    print(f"Accuracy: {accuracy:.4f}")
    print()
    print(report)
    print(f"Model:  {model_path}")
    print(f"Report: {report_path}")


if __name__ == "__main__":
    main()