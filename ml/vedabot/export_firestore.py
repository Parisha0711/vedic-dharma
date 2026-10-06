import json
from datetime import datetime
from pathlib import Path

import firebase_admin
from firebase_admin import credentials, firestore


ROOT = Path(__file__).resolve().parents[2]

SERVICE_ACCOUNT = (
    ROOT
    / "ml"
    / "extraction_model"
    / "service-account.json"
)

OUT_DIR = (
    ROOT
    / "ml"
    / "vedabot"
    / "data"
    / "raw"
)

OUT_DIR.mkdir(parents=True, exist_ok=True)

COLLECTIONS = [
    "mantras",
    "bhajans",
    "mantra_groups",
    "festivals",
    "prayer_sets",
    "pdf_resources",
    "instructions",
]

def json_safe(value):
    if isinstance(value, datetime):
        return value.isoformat()

    if isinstance(value, dict):
        return {
            str(key): json_safe(item)
            for key, item in value.items()
        }

    if isinstance(value, list):
        return [json_safe(item) for item in value]

    # Firestore GeoPoint
    if hasattr(value, "latitude") and hasattr(value, "longitude"):
        return {
            "latitude": value.latitude,
            "longitude": value.longitude,
        }

    # Firestore DocumentReference
    if hasattr(value, "path"):
        return value.path

    try:
        json.dumps(value)
        return value
    except TypeError:
        return str(value)


def initialise_firestore():
    if not SERVICE_ACCOUNT.exists():
        raise FileNotFoundError(
            f"Service account not found: {SERVICE_ACCOUNT}"
        )

    if not firebase_admin._apps:
        cred = credentials.Certificate(
            str(SERVICE_ACCOUNT)
        )

        firebase_admin.initialize_app(cred)

    return firestore.client()


def export_collection(db, collection_name):
    rows = []

    docs = db.collection(collection_name).stream()

    for doc in docs:
        data = doc.to_dict() or {}

        # Explicitly rejected/unapproved data is excluded.
        if data.get("approved") is False:
            continue

        row = {
            "id": doc.id,
            **json_safe(data),
        }

        rows.append(row)

    output_file = (
        OUT_DIR
        / f"{collection_name}.json"
    )

    with output_file.open(
        "w",
        encoding="utf-8",
    ) as f:
        json.dump(
            rows,
            f,
            ensure_ascii=False,
            indent=2,
        )

    return len(rows), output_file


def main():
    print()
    print("VEDABOT FIRESTORE EXPORT")
    print("------------------------")

    db = initialise_firestore()

    total = 0

    for collection_name in COLLECTIONS:
        count, path = export_collection(
            db,
            collection_name,
        )

        total += count

        print(
            f"{collection_name:<15} "
            f"{count:>4} documents"
        )

        print(
            f"  -> {path}"
        )

    print()
    print(f"Total exported: {total}")
    print()
    print(
        "Firestore was READ ONLY. "
        "No documents were modified."
    )


if __name__ == "__main__":
    main()
