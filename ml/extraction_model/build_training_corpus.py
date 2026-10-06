import hashlib
import json
import re
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path


BASE_DIR = Path(__file__).parent
DATA_DIR = BASE_DIR / "data"
LEGACY_FILE = DATA_DIR / "training_examples.jsonl"
CURATED_DIR = DATA_DIR / "curated"
PROCESSED_DIR = DATA_DIR / "processed"
EVALUATION_DIR = DATA_DIR / "evaluation"

TYPE_ALIASES = {
    "mantra": "mantra",
    "bhajan": "bhajan",
    "instruction": "instruction",
    "festival": "festival",
    "prayerset": "prayerset",
    "prayersets": "prayerset",
    "mantragroup": "mantragroup",
    "mantragroups": "mantragroup",
}

FIELD_LANGUAGE_MAP = {
    "sanskritText": "sanskrit",
    "romanTransliteration": "sanskrit_roman",
    "romanIAST": "sanskrit_roman",
    "hindiTranslation": "hindi",
    "hindiMeaning": "hindi",
    "englishTranslation": "english",
    "meaning": "english",
}

STRUCTURED_FIELDS = set(FIELD_LANGUAGE_MAP.keys())


def clean_text(value):
    return str(value or "").replace("\r\n", "\n").replace("\r", "\n").strip()


def normalise_text(value):
    return re.sub(r"\s+", " ", clean_text(value)).lower()


def content_hash(value):
    return hashlib.sha256(normalise_text(value).encode("utf-8")).hexdigest()


def clean_content_type(value):
    key = re.sub(r"[^a-z]", "", clean_text(value).lower())
    return TYPE_ALIASES.get(key)


def detect_script(value):
    text = clean_text(value)
    devanagari_count = len(re.findall(r"[\u0900-\u097F]", text))
    latin_count = len(re.findall(r"[A-Za-z]", text))

    if devanagari_count and latin_count:
        return "mixed"
    if devanagari_count:
        return "devanagari"
    if latin_count:
        return "latin"
    return "unknown"


def clean_fields(record):
    fields = record.get("correctedData") or record.get("fields") or {}

    if not isinstance(fields, dict):
        fields = {}

    # Also supports manually prepared records with fields at top level.
    for field_name in FIELD_LANGUAGE_MAP:
        if field_name in record and field_name not in fields:
            fields[field_name] = record[field_name]

    cleaned = {}

    for key, value in fields.items():
        if value is None:
            cleaned[key] = ""
        elif isinstance(value, list):
            cleaned[key] = [clean_text(item) for item in value if clean_text(item)]
        elif isinstance(value, (bool, int, float)):
            cleaned[key] = value
        else:
            cleaned[key] = clean_text(value)

    return cleaned


def field_annotations(fields):
    annotations = {}

    for field_name, language in FIELD_LANGUAGE_MAP.items():
        value = clean_text(fields.get(field_name))

        if value:
            annotations[field_name] = {
                "language": language,
                "script": detect_script(value),
            }

    return annotations


def input_files():
    if LEGACY_FILE.exists():
        yield LEGACY_FILE

    if CURATED_DIR.exists():
        for file_path in sorted(CURATED_DIR.glob("*.jsonl")):
            yield file_path


def read_jsonl(file_path):
    with file_path.open("r", encoding="utf-8") as file:
        for line_number, line in enumerate(file, start=1):
            line = line.strip()

            if not line:
                continue

            try:
                record = json.loads(line)
            except json.JSONDecodeError:
                yield None, f"{file_path.name}:{line_number} is not valid JSON"
                continue

            if not isinstance(record, dict):
                yield None, f"{file_path.name}:{line_number} is not an object"
                continue

            yield record, None


def normalise_record(record, source_file):
    raw_text = clean_text(record.get("rawText") or record.get("text"))
    content_type = clean_content_type(
        record.get("correctedType")
        or record.get("contentType")
        or record.get("detectedType")
    )

    if len(raw_text) < 40:
        return None, "Text is shorter than 40 characters"

    if content_type is None:
        return None, "Content type is missing or unsupported"

    fields = clean_fields(record)
    source = clean_text(record.get("source") or record.get("sourceLabel"))
    text_id = clean_text(record.get("id")) or content_hash(raw_text)[:20]
    text_fingerprint = content_hash(raw_text)

    return {
        "id": text_id,
        "rawText": raw_text,
        "contentType": content_type,
        "correctedType": content_type,
        "fields": fields,
        "fieldAnnotations": field_annotations(fields),
        "source": source,
        "provenance": source_file.stem,
        "rawTextHash": text_fingerprint,
        "script": detect_script(raw_text),
    }, None


def split_for(fingerprint):
    bucket = int(fingerprint[:8], 16) % 100

    if bucket < 80:
        return "train"
    if bucket < 90:
        return "validation"
    return "test"


def write_jsonl(file_path, rows):
    with file_path.open("w", encoding="utf-8") as file:
        for row in rows:
            file.write(json.dumps(row, ensure_ascii=False) + "\n")


def main():
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
    EVALUATION_DIR.mkdir(parents=True, exist_ok=True)

    seen_hashes = set()
    classification_rows = []
    structured_rows = []
    source_rows = []
    rejected = []
    source_paths = list(input_files())

    for source_file in source_paths:
        for raw_record, error in read_jsonl(source_file):
            if error:
                rejected.append(error)
                continue

            record, error = normalise_record(raw_record, source_file)

            if error:
                rejected.append(f"{source_file.name}: {error}")
                continue

            if record["rawTextHash"] in seen_hashes:
                continue

            seen_hashes.add(record["rawTextHash"])
            record["split"] = split_for(record["rawTextHash"])
            classification_rows.append(record)

            has_structured_fields = any(
                clean_text(record["fields"].get(field_name))
                for field_name in STRUCTURED_FIELDS
            )

            if has_structured_fields:
                structured_rows.append(record)

            if record["source"]:
                source_rows.append(record)

    classification_rows.sort(key=lambda row: (row["contentType"], row["id"]))
    structured_rows.sort(key=lambda row: (row["contentType"], row["id"]))
    source_rows.sort(key=lambda row: (row["source"], row["id"]))

    write_jsonl(
        PROCESSED_DIR / "content_type_examples.jsonl",
        classification_rows,
    )
    write_jsonl(
        PROCESSED_DIR / "structured_extraction_examples.jsonl",
        structured_rows,
    )
    write_jsonl(
        PROCESSED_DIR / "source_matching_examples.jsonl",
        source_rows,
    )
    write_jsonl(
        EVALUATION_DIR / "held_out_examples.jsonl",
        [row for row in classification_rows if row["split"] == "test"],
    )

    report = {
        "createdAt": datetime.now(timezone.utc).isoformat(),
        "sourceFiles": [str(path.relative_to(BASE_DIR)) for path in source_paths],
        "classificationExamples": len(classification_rows),
        "structuredExamples": len(structured_rows),
        "sourceExamples": len(source_rows),
        "heldOutExamples": sum(
            row["split"] == "test" for row in classification_rows
        ),
        "typeCounts": dict(
            sorted(Counter(row["contentType"] for row in classification_rows).items())
        ),
        "splitCounts": dict(
            sorted(Counter(row["split"] for row in classification_rows).items())
        ),
        "rejectedRows": rejected,
    }

    (PROCESSED_DIR / "corpus_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    print(f"Built {len(classification_rows)} classification examples")
    print(f"Built {len(structured_rows)} structured extraction examples")
    print(f"Built {len(source_rows)} source matching examples")
    print(f"Rejected {len(rejected)} invalid rows")
    print(f"Report: {PROCESSED_DIR / 'corpus_report.json'}")


if __name__ == "__main__":
    main()
