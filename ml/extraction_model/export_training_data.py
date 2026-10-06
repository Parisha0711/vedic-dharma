import json
from pathlib import Path

import firebase_admin
from firebase_admin import credentials, firestore


PROJECT_ID = "vedic-dharma-8fbf3"
OUTPUT_DIR = Path(__file__).parent / "data"
OUTPUT_FILE = OUTPUT_DIR / "training_examples.jsonl"


def initialise_firebase():
    # Uses GOOGLE_APPLICATION_CREDENTIALS if you set it.
    # That file must be your Firebase service account JSON.
    if not firebase_admin._apps:
        firebase_admin.initialize_app(
            credential=credentials.ApplicationDefault(),
            options={"projectId": PROJECT_ID},
        )


def main():
    initialise_firebase()
    db = firestore.client()

    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    examples = db.collection("import_training_examples").stream()
    count = 0

    with OUTPUT_FILE.open("w", encoding="utf-8") as file:
        for document in examples:
            data = document.to_dict()

            raw_text = str(data.get("rawText", "")).strip()
            corrected_type = str(data.get("correctedType", "")).strip()

            if not raw_text or not corrected_type:
                continue

            row = {
                "id": document.id,
                "rawText": raw_text,
                "predictedType": data.get("predictedType", ""),
                "correctedType": corrected_type,
                "correctedData": data.get("correctedData", {}),
                "source": data.get("source", ""),
            }

            file.write(json.dumps(row, ensure_ascii=False) + "\n")
            count += 1

    print(f"Exported {count} training examples to {OUTPUT_FILE}")


if __name__ == "__main__":
    main()