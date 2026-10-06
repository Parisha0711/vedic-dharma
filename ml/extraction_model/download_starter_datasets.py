import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path

from datasets import load_dataset
from huggingface_hub import hf_hub_download


BASE_DIR = Path(__file__).resolve().parent
RAW_DIR = BASE_DIR / "data" / "raw"
AKSHARANTAR_DIR = RAW_DIR / "aksharantar"
SAAMAYIK_DIR = RAW_DIR / "saamayik"
MANIFEST_FILE = RAW_DIR / "starter_dataset_manifest.json"


def sha256(file_path):
    digest = hashlib.sha256()

    with file_path.open("rb") as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(chunk)

    return digest.hexdigest()


def write_jsonl(file_path, rows):
    with file_path.open("w", encoding="utf-8") as file:
        for row in rows:
            file.write(json.dumps(row, ensure_ascii=False) + "\n")


def download_aksharantar(file_name):
    return Path(
        hf_hub_download(
            repo_id="ai4bharat/Aksharantar",
            repo_type="dataset",
            filename=file_name,
            local_dir=str(AKSHARANTAR_DIR),
        )
    )


def export_saamayik():
    dataset = load_dataset("acomquest/Saamayik")
    summary = {}

    for split_name, split_rows in dataset.items():
        rows = []

        for index, item in enumerate(split_rows):
            translation = item.get("translation", {})

            sanskrit = str(translation.get("sa", "")).strip()
            english = str(translation.get("en", "")).strip()

            if not sanskrit or not english:
                continue

            rows.append(
                {
                    "id": f"saamayik-{split_name}-{index}",
                    "source": "saamayik",
                    "split": split_name,
                    "sanskritDevanagari": sanskrit,
                    "english": english,
                }
            )

        output_file = SAAMAYIK_DIR / f"{split_name}.jsonl"
        write_jsonl(output_file, rows)
        summary[split_name] = len(rows)

    return summary


def main():
    AKSHARANTAR_DIR.mkdir(parents=True, exist_ok=True)
    SAAMAYIK_DIR.mkdir(parents=True, exist_ok=True)

    print("Downloading Sanskrit transliteration pairs...")
    sanskrit_zip = download_aksharantar("san.zip")

    print("Downloading Hindi transliteration pairs...")
    hindi_zip = download_aksharantar("hin.zip")

    print("Downloading Sanskrit-English translation pairs...")
    saamayik_splits = export_saamayik()

    manifest = {
        "createdAt": datetime.now(timezone.utc).isoformat(),
        "datasets": [
            {
                "id": "aksharantar-sanskrit",
                "purpose": [
                    "sanskrit_devanagari_detection",
                    "roman_sanskrit_detection",
                    "sanskrit_transliteration",
                ],
                "file": str(sanskrit_zip.relative_to(BASE_DIR)),
                "sha256": sha256(sanskrit_zip),
                "licence": "CC-BY / CC0 by source subset; retain attribution",
            },
            {
                "id": "aksharantar-hindi",
                "purpose": [
                    "hindi_devanagari_detection",
                    "roman_hindi_detection",
                    "hindi_transliteration",
                ],
                "file": str(hindi_zip.relative_to(BASE_DIR)),
                "sha256": sha256(hindi_zip),
                "licence": "CC-BY / CC0 by source subset; retain attribution",
            },
            {
                "id": "saamayik",
                "purpose": [
                    "sanskrit_devanagari_detection",
                    "english_detection",
                    "sanskrit_english_translation_drafts",
                ],
                "folder": str(SAAMAYIK_DIR.relative_to(BASE_DIR)),
                "splits": saamayik_splits,
                "licence": "MIT",
            },
        ],
    }

    MANIFEST_FILE.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )

    print()
    print("Starter datasets downloaded successfully.")
    print(f"Sanskrit transliteration: {sanskrit_zip}")
    print(f"Hindi transliteration: {hindi_zip}")
    print(f"Saamayik splits: {saamayik_splits}")
    print(f"Manifest: {MANIFEST_FILE}")


if __name__ == "__main__":
    main()