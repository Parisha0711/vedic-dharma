import json
from collections import Counter
from pathlib import Path


ROOT = Path(__file__).parent

SOURCE_DIR = (
    ROOT
    / "data"
    / "processed"
    / "conversation_v3"
)

OUTPUT_DIR = (
    ROOT
    / "data"
    / "processed"
    / "conversation_v3_clean"
)

OUTPUT_DIR.mkdir(
    parents=True,
    exist_ok=True,
)


# ---------------------------------------------------------
# KNOWN CONTAMINATION
# ---------------------------------------------------------

BLOCKED_SOURCE_IDS = {
    "assignment1feedbackdraft",
    "2026_8_7_ljn",
}


# ---------------------------------------------------------
# SUBJECT-LEVEL SPLIT
#
# We keep every subtype belonging to the same subject
# entirely inside one split.
#
# This prevents:
#
# Gayatri meaning -> train
# Gayatri original -> validation
#
# which would leak the same subject across evaluation.
# ---------------------------------------------------------

VALIDATION_SOURCE_IDS = {
    "marjan-mantra",
}

TEST_SOURCE_IDS = {
    "pranayama-mantra",
    "2026_8_7_guru_purnima",
}


# Deliberately distribute abstention examples.
VALIDATION_ABSTENTIONS = {
    "abstention-6",
    "abstention-7",
}

TEST_ABSTENTIONS = {
    "abstention-8",
    "abstention-9",
}


# ---------------------------------------------------------
# HELPERS
# ---------------------------------------------------------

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

            rows.append(
                json.loads(line)
            )

    return rows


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


def source_id_of(row):
    metadata = (
        row.get("metadata")
        or {}
    )

    return str(
        metadata.get(
            "source_id"
        )
        or ""
    )


# ---------------------------------------------------------
# LOAD ALL PREVIOUS SPLITS
# ---------------------------------------------------------

def load_all():
    rows = []

    for split in [
        "train",
        "validation",
        "test",
    ]:
        path = (
            SOURCE_DIR
            / f"grounded_{split}.jsonl"
        )

        for row in read_jsonl(
            path
        ):
            row = dict(row)

            row[
                "previous_split"
            ] = split

            rows.append(
                row
            )

    return rows


# ---------------------------------------------------------
# CLEAN
# ---------------------------------------------------------

def remove_contamination(
    rows,
):
    output = []

    removed = []

    seen_ids = set()

    for row in rows:
        source_id = (
            source_id_of(
                row
            )
        )

        if (
            source_id
            in BLOCKED_SOURCE_IDS
        ):
            removed.append(
                row
            )

            continue

        record_id = str(
            row.get("id")
            or ""
        )

        if (
            record_id
            and record_id
            in seen_ids
        ):
            continue

        if record_id:
            seen_ids.add(
                record_id
            )

        output.append(
            row
        )

    return (
        output,
        removed,
    )


# ---------------------------------------------------------
# NEW SPLIT
# ---------------------------------------------------------

def choose_split(row):
    source_id = (
        source_id_of(
            row
        )
    )

    if (
        source_id
        in VALIDATION_SOURCE_IDS
    ):
        return "validation"

    if (
        source_id
        in TEST_SOURCE_IDS
    ):
        return "test"

    if (
        source_id
        in VALIDATION_ABSTENTIONS
    ):
        return "validation"

    if (
        source_id
        in TEST_ABSTENTIONS
    ):
        return "test"

    return "train"


def repartition(rows):
    splits = {
        "train": [],
        "validation": [],
        "test": [],
    }

    for row in rows:
        new_split = (
            choose_split(
                row
            )
        )

        new_row = dict(
            row
        )

        new_row.pop(
            "previous_split",
            None,
        )

        new_row[
            "split"
        ] = new_split

        splits[
            new_split
        ].append(
            new_row
        )

    return splits


# ---------------------------------------------------------
# VALIDATION
# ---------------------------------------------------------

def validate_no_subject_leakage(
    splits,
):
    memberships = {}

    for split, rows in (
        splits.items()
    ):
        for row in rows:
            source_id = (
                source_id_of(
                    row
                )
            )

            if not source_id:
                continue

            memberships.setdefault(
                source_id,
                set(),
            ).add(
                split
            )

    leaked = {
        source_id:
            split_names

        for (
            source_id,
            split_names,
        ) in memberships.items()

        if (
            len(split_names)
            > 1
        )
    }

    if leaked:
        raise RuntimeError(
            "Subject leakage detected: "
            f"{leaked}"
        )

    return memberships


# ---------------------------------------------------------
# MANIFEST
# ---------------------------------------------------------

def create_manifest(
    clean_rows,
    removed_rows,
    splits,
    memberships,
):
    return {
        "version":
            "conversation_v3_clean_1",

        "design":
            (
                "Contaminated non-Vedic "
                "records removed and "
                "evaluation repartitioned "
                "at source/subject level."
            ),

        "blocked_source_ids":
            sorted(
                BLOCKED_SOURCE_IDS
            ),

        "removed_records":
            len(
                removed_rows
            ),

        "clean_records":
            len(
                clean_rows
            ),

        "split_counts": {
            split:
                len(rows)

            for (
                split,
                rows,
            ) in splits.items()
        },

        "source_membership": {
            source_id:
                sorted(
                    split_names
                )

            for (
                source_id,
                split_names,
            ) in sorted(
                memberships.items()
            )
        },

        "validation_subjects":
            sorted(
                VALIDATION_SOURCE_IDS
            ),

        "test_subjects":
            sorted(
                TEST_SOURCE_IDS
            ),

        "important_note":
            (
                "The new test split must "
                "remain untouched during "
                "ranker development."
            ),
    }


# ---------------------------------------------------------
# DISPLAY
# ---------------------------------------------------------

def print_split(
    name,
    rows,
):
    print()

    print(
        name.upper(),
        "=" * 50,
    )

    print(
        "Records:",
        len(rows),
    )

    counts = Counter(
        source_id_of(row)
        for row in rows
    )

    for (
        source_id,
        count,
    ) in sorted(
        counts.items()
    ):
        print(
            f"  {source_id}: "
            f"{count}"
        )


# ---------------------------------------------------------
# MAIN
# ---------------------------------------------------------

def main():
    print(
        "VEDABOT GROUNDED "
        "DATA CLEANUP"
    )

    print(
        "=" * 60
    )

    original = (
        load_all()
    )

    print(
        "Original records:",
        len(original),
    )

    (
        clean_rows,
        removed_rows,
    ) = (
        remove_contamination(
            original
        )
    )

    print(
        "Removed contaminated:",
        len(
            removed_rows
        ),
    )

    print(
        "Clean records:",
        len(
            clean_rows
        ),
    )

    print()

    print(
        "REMOVED SOURCE IDS"
    )

    print(
        "-" * 60
    )

    removed_counts = (
        Counter(
            source_id_of(row)
            for row
            in removed_rows
        )
    )

    for (
        source_id,
        count,
    ) in sorted(
        removed_counts.items()
    ):
        print(
            f"{source_id}: "
            f"{count}"
        )

    splits = (
        repartition(
            clean_rows
        )
    )

    memberships = (
        validate_no_subject_leakage(
            splits
        )
    )

    for split in [
        "train",
        "validation",
        "test",
    ]:
        write_jsonl(
            OUTPUT_DIR
            / f"grounded_{split}.jsonl",

            splits[
                split
            ],
        )

        print_split(
            split,
            splits[
                split
            ],
        )

    manifest = (
        create_manifest(
            clean_rows,
            removed_rows,
            splits,
            memberships,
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

    print()

    print(
        "=" * 60
    )

    print(
        "CLEAN DATASET COMPLETE"
    )

    print(
        "=" * 60
    )

    print(
        "Output:",
        OUTPUT_DIR,
    )

    print()

    print(
        "The TEST split is now "
        "subject-held-out."
    )

    print(
        "Do not use it during "
        "training or tuning."
    )


if __name__ == "__main__":
    main()