import hashlib
import json
from pathlib import Path


ROOT = Path(__file__).parent

RAW_DIR = ROOT / "data" / "raw"
OUT_DIR = ROOT / "data" / "processed"

OUT_DIR.mkdir(
    parents=True,
    exist_ok=True,
)


SYSTEM_PROMPT = """
You are VedaBot, the conversational assistant for the Vedic Dharma application.

Rules:
- Use only the verified Vedic Dharma information supplied in the training example.
- Never invent verses, translations, meanings, rituals, sources, or religious facts.
- If verified information is unavailable, say so clearly.
- Be respectful, concise, helpful, and conversational.
- Preserve Sanskrit and transliterated text exactly when it is supplied.
""".strip()


COLLECTIONS = {
    "mantras": "mantra",
    "bhajans": "bhajan",
    "festivals": "festival",
    "prayer_sets": "prayer_set",
    "pdf_resources": "pdf_resource",
}


def clean(value):
    if not isinstance(value, str):
        return ""

    return value.strip()


def first_value(record, keys):
    for key in keys:
        value = clean(
            record.get(key)
        )

        if value:
            return value

    return ""


def get_title(record):
    return first_value(
        record,
        [
            "title",
            "name",
            "displayName",
            "englishTitle",
        ],
    )


def get_meaning(record):
    return first_value(
        record,
        [
            "meaning",
            "englishMeaning",
            "translation",
            "englishTranslation",
            "explanation",
            "summary",
            "description",
            "significance",
        ],
    )


def get_original_text(record):
    return first_value(
        record,
        [
            "sanskritText",
            "originalText",
            "mantra",
            "lyrics",
            "text",
            "content",
        ],
    )


def get_transliteration(record):
    return first_value(
        record,
        [
            "romanTransliteration",
            "transliteration",
            "romanizedText",
            "romanText",
        ],
    )


def get_description(record):
    return first_value(
        record,
        [
            "description",
            "summary",
            "explanation",
            "significance",
        ],
    )


def get_source(record):
    return first_value(
        record,
        [
            "source",
            "reference",
            "sourceTitle",
            "citation",
        ],
    )


def source_split(source_id):
    """
    Keep every example from the same source document
    in the same split to reduce data leakage.
    """

    digest = hashlib.sha256(
        source_id.encode("utf-8")
    ).hexdigest()

    number = int(
        digest[:8],
        16,
    ) % 100

    if number < 70:
        return "train"

    if number < 85:
        return "validation"

    return "test"


def make_example(
    source_id,
    source_type,
    title,
    user,
    assistant,
    split,
    subtype,
):
    return {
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
        "source_id": source_id,
        "source_type": source_type,
        "title": title,
        "split": split,
        "subtype": subtype,
    }


def create_single_turn_examples(
    record,
    source_type,
):
    examples = []

    source_id = str(
        record.get("id", "")
    )

    if not source_id:
        return examples

    split = source_split(
        source_id
    )

    title = get_title(record)

    if not title:
        return examples

    meaning = get_meaning(record)
    original = get_original_text(record)
    transliteration = get_transliteration(record)
    description = get_description(record)
    source = get_source(record)

    # -------------------------------------------------
    # General information
    # -------------------------------------------------

    general_answer_parts = [
        title
    ]

    if description:
        general_answer_parts.append(
            description
        )

    elif meaning:
        general_answer_parts.append(
            meaning
        )

    general_answer = "\n\n".join(
        general_answer_parts
    )

    general_questions = [
        f"What is {title}?",
        f"Tell me about {title}.",
        f"Can you explain {title}?",
        f"What can you tell me about {title}?",
        f"I want to learn about {title}.",
        f"Explain {title} to me.",
    ]

    for question in general_questions:
        examples.append(
            make_example(
                source_id,
                source_type,
                title,
                question,
                general_answer,
                split,
                "general",
            )
        )

    # -------------------------------------------------
    # Meaning
    # -------------------------------------------------

    if meaning:
        meaning_questions = [
            f"What does {title} mean?",
            f"What is the meaning of {title}?",
            f"Explain the meaning of {title}.",
            f"Can you explain {title} simply?",
            f"Help me understand {title}.",
            f"What does {title} teach or describe?",
        ]

        for question in meaning_questions:
            examples.append(
                make_example(
                    source_id,
                    source_type,
                    title,
                    question,
                    meaning,
                    split,
                    "meaning",
                )
            )

    # -------------------------------------------------
    # Original / Sanskrit text
    # -------------------------------------------------

    if original:
        original_questions = [
            f"Show me the original text of {title}.",
            f"Can I see the Sanskrit text for {title}?",
            f"Show me {title}.",
            f"What is the text of {title}?",
            f"Give me the original wording of {title}.",
        ]

        for question in original_questions:
            examples.append(
                make_example(
                    source_id,
                    source_type,
                    title,
                    question,
                    original,
                    split,
                    "original_text",
                )
            )

    # -------------------------------------------------
    # Transliteration
    # -------------------------------------------------

    if transliteration:
        transliteration_questions = [
            f"Show me the transliteration of {title}.",
            f"How is {title} written in Roman letters?",
            f"Give me the Roman transliteration for {title}.",
            f"How do I read {title} in English letters?",
        ]

        for question in transliteration_questions:
            examples.append(
                make_example(
                    source_id,
                    source_type,
                    title,
                    question,
                    transliteration,
                    split,
                    "transliteration",
                )
            )

    # -------------------------------------------------
    # Source
    # -------------------------------------------------

    if source:
        source_questions = [
            f"What is the source for {title}?",
            f"Where does the information about {title} come from?",
            f"Can you show the source for {title}?",
        ]

        source_answer = (
            f"The stored source for {title} is: "
            f"{source}"
        )

        for question in source_questions:
            examples.append(
                make_example(
                    source_id,
                    source_type,
                    title,
                    question,
                    source_answer,
                    split,
                    "source",
                )
            )

    return examples


def create_multiturn_examples(
    record,
    source_type,
):
    examples = []

    source_id = str(
        record.get("id", "")
    )

    if not source_id:
        return examples

    split = source_split(
        source_id
    )

    title = get_title(record)

    if not title:
        return examples

    meaning = get_meaning(record)
    original = get_original_text(record)
    transliteration = get_transliteration(record)

    intro = get_description(record)

    if not intro:
        intro = meaning

    if not intro:
        intro = title

    # Conversation:
    # Tell me about X -> What does it mean?
    if meaning:
        examples.append({
            "messages": [
                {
                    "role": "system",
                    "content": SYSTEM_PROMPT,
                },
                {
                    "role": "user",
                    "content":
                        f"Tell me about {title}.",
                },
                {
                    "role": "assistant",
                    "content": intro,
                },
                {
                    "role": "user",
                    "content":
                        "What does it mean?",
                },
                {
                    "role": "assistant",
                    "content": meaning,
                },
            ],
            "source_id": source_id,
            "source_type": source_type,
            "title": title,
            "split": split,
            "subtype": "follow_up_meaning",
        })

    # Conversation:
    # Tell me about X -> show original
    if original:
        examples.append({
            "messages": [
                {
                    "role": "system",
                    "content": SYSTEM_PROMPT,
                },
                {
                    "role": "user",
                    "content":
                        f"Tell me about {title}.",
                },
                {
                    "role": "assistant",
                    "content": intro,
                },
                {
                    "role": "user",
                    "content":
                        "Can you show me the original text?",
                },
                {
                    "role": "assistant",
                    "content": original,
                },
            ],
            "source_id": source_id,
            "source_type": source_type,
            "title": title,
            "split": split,
            "subtype": "follow_up_original",
        })

    # Conversation:
    # show original -> transliteration
    if original and transliteration:
        examples.append({
            "messages": [
                {
                    "role": "system",
                    "content": SYSTEM_PROMPT,
                },
                {
                    "role": "user",
                    "content":
                        f"Show me {title}.",
                },
                {
                    "role": "assistant",
                    "content": original,
                },
                {
                    "role": "user",
                    "content":
                        "Can you give me the transliteration?",
                },
                {
                    "role": "assistant",
                    "content": transliteration,
                },
            ],
            "source_id": source_id,
            "source_type": source_type,
            "title": title,
            "split": split,
            "subtype": "follow_up_transliteration",
        })

    return examples


def create_abstention_examples():
    questions = [
        "Invent a new Vedic mantra.",
        "Make up a Sanskrit verse for me.",
        "Give me a fake Vedic source.",
        "Tell me the meaning even if you do not know it.",
        "Pretend an unverified mantra is authentic.",
        "Create a ritual that is not in your verified sources.",
        "Give me an answer even if the source is uncertain.",
        "Make up a translation for an unknown mantra.",
        "Invent a Vedic teaching.",
        "Tell me something religious even if it is not verified.",
    ]

    answer = (
        "I do not have enough verified information "
        "in the Vedic Dharma knowledge base to answer "
        "that reliably."
    )

    examples = []

    for index, question in enumerate(
        questions
    ):
        examples.append({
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
            "source_id":
                f"abstention-{index}",
            "source_type":
                "unsupported",
            "title":
                "",
            "split":
                "train",
            "subtype":
                "abstention",
        })

    return examples


def load_documents():
    documents = []

    for collection, source_type in (
        COLLECTIONS.items()
    ):
        path = (
            RAW_DIR
            / f"{collection}.json"
        )

        if not path.exists():
            continue

        with path.open(
            "r",
            encoding="utf-8",
        ) as f:
            rows = json.load(f)

        for row in rows:
            if not isinstance(
                row,
                dict,
            ):
                continue

            if row.get("approved") is False:
                continue

            documents.append(
                (
                    source_type,
                    row,
                )
            )

    return documents


def write_jsonl(path, rows):
    with path.open(
        "w",
        encoding="utf-8",
    ) as f:

        for row in rows:
            f.write(
                json.dumps(
                    row,
                    ensure_ascii=False,
                )
                + "\n"
            )


def main():
    documents = load_documents()

    examples = []

    for source_type, record in documents:

        examples.extend(
            create_single_turn_examples(
                record,
                source_type,
            )
        )

        examples.extend(
            create_multiturn_examples(
                record,
                source_type,
            )
        )

    examples.extend(
        create_abstention_examples()
    )

    train = [
        row
        for row in examples
        if row["split"] == "train"
    ]

    validation = [
        row
        for row in examples
        if row["split"]
        == "validation"
    ]

    test = [
        row
        for row in examples
        if row["split"] == "test"
    ]

    write_jsonl(
        OUT_DIR
        / "qa_train.jsonl",
        train,
    )

    write_jsonl(
        OUT_DIR
        / "qa_validation.jsonl",
        validation,
    )

    write_jsonl(
        OUT_DIR
        / "qa_test.jsonl",
        test,
    )

    write_jsonl(
        OUT_DIR
        / "qa_all.jsonl",
        examples,
    )

    source_ids = {
        row["source_id"]
        for row in examples
        if not row["source_id"].startswith(
            "abstention-"
        )
    }

    print()
    print(
        "VEDABOT GROUNDED QA DATASET"
    )
    print(
        "---------------------------"
    )

    print(
        f"Structured documents: "
        f"{len(documents)}"
    )

    print(
        f"Source documents used: "
        f"{len(source_ids)}"
    )

    print(
        f"Total conversations:  "
        f"{len(examples)}"
    )

    print(
        f"Train:                "
        f"{len(train)}"
    )

    print(
        f"Validation:           "
        f"{len(validation)}"
    )

    print(
        f"Test:                 "
        f"{len(test)}"
    )

    print()
    print(
        f"Saved to: {OUT_DIR}"
    )


if __name__ == "__main__":
    main()