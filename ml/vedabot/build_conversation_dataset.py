import ast
import csv
import hashlib
import json
import random
import re
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).parent

EXTERNAL_DIR = (
    ROOT
    / "data"
    / "external"
)

PROCESSED_DIR = (
    ROOT
    / "data"
    / "processed"
)

OUTPUT_DIR = (
    PROCESSED_DIR
    / "conversation_v3"
)

OUTPUT_DIR.mkdir(
    parents=True,
    exist_ok=True,
)


RNG = random.Random(42)


# ---------------------------------------------------------
# DATASET LIMITS
# ---------------------------------------------------------

# We deliberately do not dump the entire OpenAssistant
# dataset into VedaBot.
#
# These datasets are used to teach conversational behaviour,
# NOT Vedic facts.
MAX_OASST_EN = 15000
MAX_OASST_FR = 5000

MAX_DAILYDIALOG = 20000


# ---------------------------------------------------------
# GENERAL HELPERS
# ---------------------------------------------------------

def clean_text(value):
    if value is None:
        return ""

    text = str(value)

    text = (
        text
        .replace("\u00a0", " ")
        .replace("\u200b", "")
        .replace("’", "'")
        .replace("“", '"')
        .replace("”", '"')
    )

    text = re.sub(
        r"\s+",
        " ",
        text,
    )

    return text.strip()


def stable_id(*parts):
    raw = "||".join(
        str(part)
        for part in parts
    )

    return hashlib.sha256(
        raw.encode(
            "utf-8"
        )
    ).hexdigest()[:20]


def truthy(value):
    return (
        str(value)
        .strip()
        .casefold()
        in {
            "true",
            "1",
            "yes",
        }
    )


def write_jsonl(
    path,
    rows,
):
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

            if not line:
                continue

            try:
                rows.append(
                    json.loads(
                        line
                    )
                )

            except Exception:
                continue

    return rows


# ---------------------------------------------------------
# NORMALISED RECORD
# ---------------------------------------------------------

def make_record(
    source,
    split,
    language,
    kind,
    user,
    assistant,
    context=None,
    grounded=False,
    knowledge_authority=False,
    weight=1.0,
    metadata=None,
):
    user = clean_text(
        user
    )

    assistant = clean_text(
        assistant
    )

    if not user:
        return None

    if not assistant:
        return None

    context = [
        clean_text(item)
        for item in (
            context or []
        )
        if clean_text(item)
    ]

    record_id = stable_id(
        source,
        split,
        language,
        kind,
        "|".join(context),
        user,
        assistant,
    )

    return {
        "id":
            record_id,

        "source":
            source,

        "split":
            split,

        "language":
            language,

        "kind":
            kind,

        "context":
            context[-6:],

        "user":
            user,

        "assistant":
            assistant,

        "grounded":
            bool(grounded),

        "knowledge_authority":
            bool(
                knowledge_authority
            ),

        "weight":
            float(weight),

        "metadata":
            metadata or {},
    }


# ---------------------------------------------------------
# DAILYDIALOG
# ---------------------------------------------------------

QUOTED_STRING_RE = re.compile(
    r"""
    '(?:\\.|[^'\\])*'
    |
    "(?:\\.|[^"\\])*"
    """,
    re.VERBOSE
    | re.DOTALL,
)


def parse_dailydialog_dialog(
    raw,
):
    raw = str(
        raw or ""
    )

    tokens = (
        QUOTED_STRING_RE
        .findall(raw)
    )

    turns = []

    for token in tokens:
        try:
            value = (
                ast.literal_eval(
                    token
                )
            )

        except Exception:
            value = (
                token[1:-1]
            )

        value = clean_text(
            value
        )

        if value:
            turns.append(
                value
            )

    return turns


def load_dailydialog():
    root = (
        EXTERNAL_DIR
        / "dailydialog"
    )

    split_files = {
        "train":
            root
            / "train.csv",

        "validation":
            root
            / "validation.csv",

        "test":
            root
            / "test.csv",
    }

    records = []

    for (
        split,
        path,
    ) in split_files.items():

        if not path.exists():
            print(
                "DailyDialog missing:",
                path,
            )

            continue

        with path.open(
            "r",
            encoding="utf-8",
            errors="replace",
            newline="",
        ) as f:

            reader = csv.DictReader(
                f
            )

            for row_index, row in (
                enumerate(reader)
            ):
                turns = (
                    parse_dailydialog_dialog(
                        row.get(
                            "dialog",
                            "",
                        )
                    )
                )

                if len(turns) < 2:
                    continue

                for turn_index in range(
                    1,
                    len(turns),
                ):
                    user = turns[
                        turn_index - 1
                    ]

                    assistant = turns[
                        turn_index
                    ]

                    context_start = max(
                        0,
                        turn_index - 3,
                    )

                    context = turns[
                        context_start:
                        turn_index - 1
                    ]

                    record = (
                        make_record(
                            source=
                                "dailydialog",

                            split=
                                split,

                            language=
                                "en",

                            kind=
                                "conversation_style",

                            user=
                                user,

                            assistant=
                                assistant,

                            context=
                                context,

                            grounded=
                                False,

                            knowledge_authority=
                                False,

                            weight=
                                0.35,

                            metadata={
                                "dialog_row":
                                    row_index,

                                "turn_index":
                                    turn_index,
                            },
                        )
                    )

                    if record:
                        records.append(
                            record
                        )

    # Limit it so generic conversation does not
    # completely overwhelm the Vedic dataset.
    train = [
        row
        for row in records
        if row["split"]
        == "train"
    ]

    validation = [
        row
        for row in records
        if row["split"]
        == "validation"
    ]

    test = [
        row
        for row in records
        if row["split"]
        == "test"
    ]

    RNG.shuffle(
        train
    )

    train = train[
        :MAX_DAILYDIALOG
    ]

    return (
        train
        + validation
        + test
    )


# ---------------------------------------------------------
# OPENASSISTANT
# ---------------------------------------------------------

def read_oasst_csv(path):
    if not path.exists():
        return []

    # Some assistant responses are long.
    csv.field_size_limit(
        10_000_000
    )

    rows = []

    with path.open(
        "r",
        encoding="utf-8",
        errors="replace",
        newline="",
    ) as f:

        reader = csv.DictReader(
            f
        )

        for row in reader:
            message_id = clean_text(
                row.get(
                    "message_id"
                )
            )

            text = clean_text(
                row.get(
                    "text"
                )
            )

            if (
                not message_id
                or not text
            ):
                continue

            if truthy(
                row.get(
                    "deleted"
                )
            ):
                continue

            # Keep reviewed examples where available.
            review = str(
                row.get(
                    "review_result",
                    "",
                )
            ).strip()

            if (
                review
                and review.casefold()
                == "false"
            ):
                continue

            rows.append(
                row
            )

    return rows


def oasst_lineage(
    message,
    messages_by_id,
    max_items=5,
):
    context = []

    parent_id = clean_text(
        message.get(
            "parent_id"
        )
    )

    visited = set()

    while (
        parent_id
        and parent_id
        not in visited
        and len(context)
        < max_items
    ):
        visited.add(
            parent_id
        )

        parent = (
            messages_by_id.get(
                parent_id
            )
        )

        if not parent:
            break

        text = clean_text(
            parent.get(
                "text"
            )
        )

        if text:
            context.append(
                text
            )

        parent_id = clean_text(
            parent.get(
                "parent_id"
            )
        )

    context.reverse()

    return context


def load_openassistant():
    root = (
        EXTERNAL_DIR
        / "openassistant"
    )

    split_files = {
        "train":
            root
            / "oasst1_train.csv",

        "validation":
            root
            / "oasst1_validation.csv",
    }

    all_records = []

    for (
        split,
        path,
    ) in split_files.items():

        rows = (
            read_oasst_csv(
                path
            )
        )

        messages = {
            clean_text(
                row.get(
                    "message_id"
                )
            ):
            row

            for row in rows
        }

        split_records = []

        for row in rows:
            role = clean_text(
                row.get(
                    "role"
                )
            ).casefold()

            if role != "assistant":
                continue

            language = clean_text(
                row.get(
                    "lang"
                )
            ).casefold()

            if language not in {
                "en",
                "fr",
            }:
                continue

            parent_id = clean_text(
                row.get(
                    "parent_id"
                )
            )

            parent = (
                messages.get(
                    parent_id
                )
            )

            if not parent:
                continue

            parent_role = (
                clean_text(
                    parent.get(
                        "role"
                    )
                )
                .casefold()
            )

            if (
                parent_role
                != "prompter"
            ):
                continue

            user = clean_text(
                parent.get(
                    "text"
                )
            )

            assistant = clean_text(
                row.get(
                    "text"
                )
            )

            if (
                not user
                or not assistant
            ):
                continue

            # Avoid huge responses dominating training.
            if len(
                assistant
            ) > 4000:
                continue

            rank_text = clean_text(
                row.get(
                    "rank"
                )
            )

            try:
                rank = float(
                    rank_text
                )

            except Exception:
                rank = 0.0

            # Prefer highly ranked responses.
            if rank > 1.0:
                continue

            lineage = (
                oasst_lineage(
                    parent,
                    messages,
                    max_items=4,
                )
            )

            # Last lineage item is generally the
            # current user message, so do not repeat it.
            if (
                lineage
                and lineage[-1]
                == user
            ):
                lineage = (
                    lineage[:-1]
                )

            record = (
                make_record(
                    source=
                        "openassistant",

                    split=
                        split,

                    language=
                        language,

                    kind=
                        "conversation_style",

                    user=
                        user,

                    assistant=
                        assistant,

                    context=
                        lineage,

                    grounded=
                        False,

                    knowledge_authority=
                        False,

                    weight=
                        0.25,

                    metadata={
                        "message_id":
                            clean_text(
                                row.get(
                                    "message_id"
                                )
                            ),

                        "parent_id":
                            parent_id,

                        "rank":
                            rank,
                    },
                )
            )

            if record:
                split_records.append(
                    record
                )

        if split == "train":
            en_rows = [
                row
                for row
                in split_records
                if row["language"]
                == "en"
            ]

            fr_rows = [
                row
                for row
                in split_records
                if row["language"]
                == "fr"
            ]

            RNG.shuffle(
                en_rows
            )

            RNG.shuffle(
                fr_rows
            )

            split_records = (
                en_rows[
                    :MAX_OASST_EN
                ]
                +
                fr_rows[
                    :MAX_OASST_FR
                ]
            )

        all_records.extend(
            split_records
        )

    return all_records


# ---------------------------------------------------------
# JFLEG
# ---------------------------------------------------------

def load_jfleg():
    root = (
        EXTERNAL_DIR
        / "grammar_errors"
    )

    split_files = {
        # JFLEG does not give us a normal training
        # split here. We use validation as our
        # training source and keep official test
        # held out.
        "train":
            root
            / "jfleg_validation.jsonl",

        "test":
            root
            / "jfleg_test.jsonl",
    }

    records = []

    for (
        split,
        path,
    ) in split_files.items():

        rows = read_jsonl(
            path
        )

        for index, row in (
            enumerate(rows)
        ):
            noisy = clean_text(
                row.get(
                    "sentence"
                )
            )

            corrections = (
                row.get(
                    "corrections"
                )
                or []
            )

            corrections = [
                clean_text(
                    value
                )
                for value
                in corrections
                if clean_text(
                    value
                )
            ]

            if (
                not noisy
                or not corrections
            ):
                continue

            # Keep every correction as a possible
            # normalisation target.
            for correction_index, correction in (
                enumerate(corrections)
            ):
                record = {
                    "id":
                        stable_id(
                            "jfleg",
                            split,
                            noisy,
                            correction,
                        ),

                    "source":
                        "jfleg",

                    "split":
                        split,

                    "language":
                        "en",

                    "kind":
                        "input_normalization",

                    "noisy_text":
                        noisy,

                    "clean_text":
                        correction,

                    "weight":
                        0.65,

                    "metadata": {
                        "row":
                            index,

                        "correction_index":
                            correction_index,
                    },
                }

                records.append(
                    record
                )

    return records


# ---------------------------------------------------------
# VEDABOT GROUND-TRUTH QA
# ---------------------------------------------------------

def extract_qa_pairs(
    row,
    split,
):
    messages = (
        row.get(
            "messages"
        )
        or []
    )

    records = []

    conversation_context = []

    previous_user = None

    for message in messages:
        role = clean_text(
            message.get(
                "role"
            )
        ).casefold()

        content = clean_text(
            message.get(
                "content"
            )
        )

        if not content:
            continue

        if role == "user":
            previous_user = (
                content
            )

        elif (
            role == "assistant"
            and previous_user
        ):
            record = (
                make_record(
                    source=
                        "vedic_qa",

                    split=
                        split,

                    language=
                        "en",

                    kind=
                        "grounded_vedic",

                    user=
                        previous_user,

                    assistant=
                        content,

                    context=
                        conversation_context[
                            -4:
                        ],

                    grounded=
                        True,

                    knowledge_authority=
                        True,

                    weight=
                        4.0,

                    metadata={
                        "subtype":
                            row.get(
                                "subtype"
                            ),

                        "record_id":
                            row.get(
                                "record_id"
                            ),

                        "source_id":
                            row.get(
                                "source_id"
                            ),
                    },
                )
            )

            if record:
                records.append(
                    record
                )

            conversation_context.extend([
                previous_user,
                content,
            ])

            previous_user = None

    return records


def load_vedic_qa():
    split_files = {
        "train":
            PROCESSED_DIR
            / "qa_train.jsonl",

        "validation":
            PROCESSED_DIR
            / "qa_validation.jsonl",

        "test":
            PROCESSED_DIR
            / "qa_test.jsonl",
    }

    records = []

    for (
        split,
        path,
    ) in split_files.items():

        rows = read_jsonl(
            path
        )

        for row in rows:
            records.extend(
                extract_qa_pairs(
                    row,
                    split,
                )
            )

    return records


# ---------------------------------------------------------
# DEDUPLICATION
# ---------------------------------------------------------

def deduplicate(
    rows,
    key_fields,
):
    seen = set()

    output = []

    for row in rows:
        key = tuple(
            clean_text(
                row.get(field)
            )
            for field
            in key_fields
        )

        if key in seen:
            continue

        seen.add(
            key
        )

        output.append(
            row
        )

    return output


# ---------------------------------------------------------
# MANIFEST
# ---------------------------------------------------------

def build_manifest(
    style_rows,
    grounded_rows,
    normalization_rows,
):
    manifest = {
        "version":
            "3.0",

        "design": {
            "external_datasets":
                (
                    "Conversation behaviour "
                    "and language robustness only."
                ),

            "vedic_qa":
                (
                    "Authoritative grounded "
                    "Vedic response data."
                ),

            "rule":
                (
                    "External conversational "
                    "datasets must never be "
                    "treated as Vedic factual "
                    "authority."
                ),
        },

        "counts": {
            "style":
                len(style_rows),

            "grounded":
                len(
                    grounded_rows
                ),

            "normalization":
                len(
                    normalization_rows
                ),
        },

        "style_by_source":
            dict(
                Counter(
                    row["source"]
                    for row
                    in style_rows
                )
            ),

        "style_by_language":
            dict(
                Counter(
                    row["language"]
                    for row
                    in style_rows
                )
            ),

        "style_by_split":
            dict(
                Counter(
                    row["split"]
                    for row
                    in style_rows
                )
            ),

        "grounded_by_split":
            dict(
                Counter(
                    row["split"]
                    for row
                    in grounded_rows
                )
            ),

        "normalization_by_split":
            dict(
                Counter(
                    row["split"]
                    for row
                    in normalization_rows
                )
            ),
    }

    return manifest


# ---------------------------------------------------------
# MAIN
# ---------------------------------------------------------

def main():
    print(
        "Building VedaBot "
        "conversation dataset..."
    )

    print()

    print(
        "Loading DailyDialog..."
    )

    daily = (
        load_dailydialog()
    )

    print(
        "DailyDialog:",
        len(daily),
    )

    print(
        "Loading OpenAssistant..."
    )

    oasst = (
        load_openassistant()
    )

    print(
        "OpenAssistant:",
        len(oasst),
    )

    print(
        "Loading JFLEG..."
    )

    jfleg = (
        load_jfleg()
    )

    print(
        "JFLEG:",
        len(jfleg),
    )

    print(
        "Loading grounded "
        "VedaBot QA..."
    )

    vedic = (
        load_vedic_qa()
    )

    print(
        "Vedic QA:",
        len(vedic),
    )

    style_rows = (
        daily
        + oasst
    )

    style_rows = (
        deduplicate(
            style_rows,
            [
                "language",
                "user",
                "assistant",
            ],
        )
    )

    grounded_rows = (
        deduplicate(
            vedic,
            [
                "user",
                "assistant",
            ],
        )
    )

    normalization_rows = (
        deduplicate(
            jfleg,
            [
                "noisy_text",
                "clean_text",
            ],
        )
    )

    # ---------------------------------------------
    # WRITE MASTER FILES
    # ---------------------------------------------

    write_jsonl(
        OUTPUT_DIR
        / "style_all.jsonl",
        style_rows,
    )

    write_jsonl(
        OUTPUT_DIR
        / "grounded_all.jsonl",
        grounded_rows,
    )

    write_jsonl(
        OUTPUT_DIR
        / "normalization_all.jsonl",
        normalization_rows,
    )

    # ---------------------------------------------
    # WRITE SPLITS
    # ---------------------------------------------

    for split in [
        "train",
        "validation",
        "test",
    ]:
        style_split = [
            row
            for row
            in style_rows
            if row["split"]
            == split
        ]

        grounded_split = [
            row
            for row
            in grounded_rows
            if row["split"]
            == split
        ]

        normalization_split = [
            row
            for row
            in normalization_rows
            if row["split"]
            == split
        ]

        write_jsonl(
            OUTPUT_DIR
            / f"style_{split}.jsonl",
            style_split,
        )

        write_jsonl(
            OUTPUT_DIR
            / f"grounded_{split}.jsonl",
            grounded_split,
        )

        write_jsonl(
            OUTPUT_DIR
            / (
                "normalization_"
                f"{split}.jsonl"
            ),
            normalization_split,
        )

    manifest = (
        build_manifest(
            style_rows,
            grounded_rows,
            normalization_rows,
        )
    )

    with (
        OUTPUT_DIR
        / "manifest.json"
    ).open(
        "w",
        encoding="utf-8",
    ) as f:

        json.dump(
            manifest,
            f,
            ensure_ascii=False,
            indent=2,
        )

    # ---------------------------------------------
    # OUTPUT
    # ---------------------------------------------

    print()

    print(
        "=" * 65
    )

    print(
        "VEDABOT CONVERSATION "
        "DATASET COMPLETE"
    )

    print(
        "=" * 65
    )

    print()

    print(
        "STYLE RECORDS:",
        len(style_rows),
    )

    print(
        "GROUNDED VEDIC RECORDS:",
        len(grounded_rows),
    )

    print(
        "NORMALIZATION RECORDS:",
        len(normalization_rows),
    )

    print()

    print(
        "STYLE BY SOURCE"
    )

    for key, value in sorted(
        Counter(
            row["source"]
            for row
            in style_rows
        ).items()
    ):
        print(
            f"  {key}: {value}"
        )

    print()

    print(
        "STYLE BY LANGUAGE"
    )

    for key, value in sorted(
        Counter(
            row["language"]
            for row
            in style_rows
        ).items()
    ):
        print(
            f"  {key}: {value}"
        )

    print()

    print(
        "STYLE BY SPLIT"
    )

    for key, value in sorted(
        Counter(
            row["split"]
            for row
            in style_rows
        ).items()
    ):
        print(
            f"  {key}: {value}"
        )

    print()

    print(
        "GROUNDED BY SPLIT"
    )

    for key, value in sorted(
        Counter(
            row["split"]
            for row
            in grounded_rows
        ).items()
    ):
        print(
            f"  {key}: {value}"
        )

    print()

    print(
        "NORMALIZATION BY SPLIT"
    )

    for key, value in sorted(
        Counter(
            row["split"]
            for row
            in normalization_rows
        ).items()
    ):
        print(
            f"  {key}: {value}"
        )

    print()

    print(
        "Output folder:"
    )

    print(
        OUTPUT_DIR
    )

    print()

    print(
        "IMPORTANT:"
    )

    print(
        "DailyDialog and OpenAssistant "
        "are marked knowledge_authority=False."
    )

    print(
        "Only grounded Vedic QA is marked "
        "knowledge_authority=True."
    )


if __name__ == "__main__":
    main()