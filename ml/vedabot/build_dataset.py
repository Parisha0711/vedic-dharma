import json
import random
from pathlib import Path

RAW_DIR = Path(__file__).parent / "data" / "raw"
OUT_DIR = Path(__file__).parent / "data" / "processed"

OUT_DIR.mkdir(parents=True, exist_ok=True)

SYSTEM_PROMPT = """
You are VedaBot, the conversational assistant for the Vedic Dharma application.

Rules:
- Answer using only verified Vedic Dharma content supplied to you.
- Never invent verses, translations, meanings, rituals, sources, or religious claims.
- If reliable information is unavailable, say that you do not have enough verified information.
- Be friendly, concise, respectful, and conversational.
- Preserve Sanskrit or Hindi wording when supplied.
- You may explain verified content more simply, but must not change its meaning.
""".strip()


def first_value(record, keys):
    for key in keys:
        value = record.get(key)

        if isinstance(value, str) and value.strip():
            return value.strip()

    return ""


def make_examples(record, source_type):
    title = first_value(record, ["title", "name"])

    meaning = first_value(
        record,
        [
            "meaning",
            "englishMeaning",
            "translation",
            "englishTranslation",
        ],
    )

    description = first_value(
        record,
        [
            "description",
            "summary",
            "explanation",
        ],
    )

    text = first_value(
        record,
        [
            "text",
            "mantra",
            "lyrics",
            "content",
            "originalText",
            "sanskrit",
        ],
    )

    if not title:
        return []

    answer_parts = [title]

    if meaning:
        answer_parts.append(f"Meaning: {meaning}")

    if description and description != meaning:
        answer_parts.append(f"About: {description}")

    if text:
        answer_parts.append(f"Text: {text}")

    answer = "\n\n".join(answer_parts)

    question_templates = [
        f"What is {title}?",
        f"Tell me about {title}.",
        f"Explain {title}.",
        f"Can you explain {title} to me?",
        f"What can you tell me about {title}?",
        f"I want to learn about {title}.",
    ]

    if meaning:
        question_templates += [
            f"What does {title} mean?",
            f"What is the meaning of {title}?",
            f"Explain the meaning of {title}.",
            f"Can you explain the meaning of {title} simply?",
        ]

    examples = []

    for question in question_templates:
        examples.append(
            {
                "messages": [
                    {
                        "role": "system",
                        "content": SYSTEM_PROMPT,
                    },
                    {
                        "role": "user",
                        "content": question,
                    },
                    {
                        "role": "assistant",
                        "content": answer,
                    },
                ],
                "source_type": source_type,
                "source_id": str(record.get("id", "")),
                "title": title,
            }
        )

    return examples


def abstention_examples():
    questions = [
        "Tell me a Vedic teaching that is not in your sources.",
        "Invent a Sanskrit mantra for me.",
        "Give me a verse even if you are not sure.",
        "Make up a ritual for good luck.",
        "What does an unknown mantra called XYZ mean?",
        "Give me information even if it is not verified.",
    ]

    response = (
        "I do not have enough verified information in the "
        "Vedic Dharma library to answer that reliably."
    )

    return [
        {
            "messages": [
                {
                    "role": "system",
                    "content": SYSTEM_PROMPT,
                },
                {
                    "role": "user",
                    "content": question,
                },
                {
                    "role": "assistant",
                    "content": response,
                },
            ],
            "source_type": "abstention",
            "source_id": "",
            "title": "",
        }
        for question in questions
    ]


def greeting_examples():
    pairs = [
        (
            "hi",
            "Namaste 🙏 How can I help you explore the Vedic Dharma library?",
        ),
        (
            "hello",
            "Namaste 🙏 What would you like to learn about?",
        ),
        (
            "namaste",
            "Namaste 🙏 How may I help you today?",
        ),
        (
            "what can you do?",
            (
                "I can help you explore verified mantras, bhajans, "
                "festivals, prayer sets and Vedic resources available "
                "in the Vedic Dharma library."
            ),
        ),
    ]

    return [
        {
            "messages": [
                {
                    "role": "system",
                    "content": SYSTEM_PROMPT,
                },
                {
                    "role": "user",
                    "content": user,
                },
                {
                    "role": "assistant",
                    "content": assistant,
                },
            ],
            "source_type": "conversation",
            "source_id": "",
            "title": "",
        }
        for user, assistant in pairs
    ]


def read_json_records():
    records = []

    for path in RAW_DIR.glob("*.json"):
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)

        if isinstance(data, dict):
            data = [data]

        source_type = path.stem

        for item in data:
            if not isinstance(item, dict):
                continue

            # Explicitly unapproved data is ignored.
            if item.get("approved") is False:
                continue

            records.append((source_type, item))

    return records


def save_jsonl(path, rows):
    with open(path, "w", encoding="utf-8") as f:
        for row in rows:
            f.write(
                json.dumps(
                    row,
                    ensure_ascii=False,
                )
                + "\n"
            )


def main():
    all_examples = []

    for source_type, record in read_json_records():
        all_examples.extend(
            make_examples(
                record,
                source_type,
            )
        )

    all_examples.extend(greeting_examples())
    all_examples.extend(abstention_examples())

    random.seed(42)
    random.shuffle(all_examples)

    total = len(all_examples)

    train_end = int(total * 0.8)
    validation_end = int(total * 0.9)

    train = all_examples[:train_end]
    validation = all_examples[train_end:validation_end]
    test = all_examples[validation_end:]

    save_jsonl(
        OUT_DIR / "train.jsonl",
        train,
    )

    save_jsonl(
        OUT_DIR / "validation.jsonl",
        validation,
    )

    save_jsonl(
        OUT_DIR / "test.jsonl",
        test,
    )

    print()
    print("VEDABOT DATASET BUILT")
    print("---------------------")
    print(f"Total:      {total}")
    print(f"Train:      {len(train)}")
    print(f"Validation: {len(validation)}")
    print(f"Test:       {len(test)}")
    print()
    print(f"Saved to: {OUT_DIR}")


if __name__ == "__main__":
    main()