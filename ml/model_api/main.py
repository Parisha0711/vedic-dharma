import json
import io
import os
import re
import unicodedata
import uuid
from dataclasses import dataclass
from difflib import SequenceMatcher
from pathlib import Path
from typing import Any

import firebase_admin
import joblib
import pytesseract
from docx import Document
from fastapi import FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from firebase_admin import auth, firestore, storage
from google.auth.transport import requests as google_auth_requests
from google.cloud import tasks_v2
from google.oauth2 import id_token as google_id_token
from pdf2image import convert_from_bytes
from PIL import Image
from pydantic import BaseModel
from pypdf import PdfReader
from sklearn.metrics.pairwise import cosine_similarity


PROJECT_ID = os.getenv("PROJECT_ID", "vedic-dharma-8fbf3")
BUCKET_NAME = os.getenv("FIREBASE_STORAGE_BUCKET", "")

CONTENT_ROUTER_PATH = Path("models/vedic_content_router.joblib")
LANGUAGE_PROFILE_PATH = Path("models/language_profile_classifier.joblib")
SOURCE_RETRIEVER_PATH = Path("models/vedic_source_retriever.joblib")

MAX_FILE_BYTES = 25 * 1024 * 1024
MAX_PDF_PAGES = 200
SOURCE_CONFIRMATION_THRESHOLD = 0.62
LANGUAGE_CONFIDENCE_THRESHOLD = 0.72

# PDF imports are queued so a 160-page book never has to stay inside one
# mobile HTTP request. One task handles only a small range of pages.
TASKS_LOCATION = os.getenv("TASKS_LOCATION", "us-east1")
TASKS_QUEUE = os.getenv("TASKS_QUEUE", "vedic-imports")
SERVICE_URL = os.getenv("SERVICE_URL", "").rstrip("/")
TASK_SERVICE_ACCOUNT = os.getenv("TASK_SERVICE_ACCOUNT", "")
PDF_WORKER_PAGE_BATCH = max(1, int(os.getenv("PDF_WORKER_PAGE_BATCH", "4")))
MAX_PASTED_TEXT_BYTES = 800_000

# A prayer-book entry often begins with a visible number, for example
# "1. आचमन मन्त्र – Āchaman mantra:".  We split on this before language
# classification so one mantra's text cannot be merged into the next one.
NUMBERED_ENTRY_START = re.compile(
    r"(?m)^\s*(?P<number>[0-9०-९]{1,3})\s*[.)।]\s*(?P<title>\S.*?)\s*$",
)

# Notes in brackets are common in printed prayer books.  The first unlabelled
# note below a title is a practice instruction; later notes are explanations.
BRACKETED_NOTE = re.compile(r"^\s*[\[(]\s*(?P<note>.+?)\s*[\])]\s*$")
EXPLANATION_NOTE = re.compile(
    r"(?ix)^\s*(?:"
    r"meaning|explanation|significance|commentary|notes?|"
    r"भावार्थ|व्याख्या"
    r")(?:\s+(?:of|for|in)\s+[^:\-–—]+)?\s*[:\-–—]\s*(?P<value>.*)$",
)

# A citation attached to a transliteration belongs in source, not in the text
# that a learner reads or listens to.
VEDIC_SOURCE_SUFFIX = re.compile(
    r"(?ix)\s*(?:(?:source|reference)\s*[:\-–—]?\s*|[-–—]\s*)?"
    r"(?P<source>(?:rigveda|ṛgveda|rgveda|yajurveda|yajur\s+veda|"
    r"samaveda|sāmaveda|sama\s+veda|atharvaveda|atharva\s+veda)"
    r"(?:\s+(?:mandala|maṇḍala|kanda|kāṇḍa|chapter|adhyaya|adhyāya))?"
    r"(?:\s+\d+(?:[.:]\d+){0,4})?)\.?\s*$",
)

# Printed books also contain unnumbered headings such as "Shanti Path" and
# a closing line such as "Iti Sandhyopasanavidhih" between prayer entries.
# They are document structure, not mantra content, translations, or notes.
RITUAL_CLOSING_MARKER = re.compile(
    r"(?ix)^\s*[（(]?\s*(?:इति|iti)\b.*\s*[)）]?\s*$",
)

ATHA_GROUP_MARKER = re.compile(
    r"(?ix)^\s*(?:अथ|atha|athha)\s*[:\-–—]?\s*(?P<title>.*?)\s*$",
)

GROUP_HEADING_MARKERS = (
    "vachan",
    "vidhi",
    "path",
    "paath",
    "sukta",
    "suktam",
    "prarthana",
    "prayer",
    "hawan",
    "havan",
    "sandhya",
    "anushthan",
    "kram",
    "वचन",
    "विधि",
    "सूक्त",
    "प्रार्थना",
    "हवन",
    "संध्या",
)


@dataclass(frozen=True)
class ImportSection:
    """One importable record, optionally linked to a detected prayer group."""

    text: str
    group_draft: dict[str, Any] | None = None

# Some printed sources are not one of the four Vedas.  They must still be
# retained exactly as printed, rather than being misclassified as Roman text.
OTHER_SOURCE_NAME = re.compile(
    r"(?ix)(?:shat(?:a)?path(?:a)?\s+brahman[a]?|"
    r"sat(?:a)?path(?:a)?\s+brahman[a]?|"
    r"satyarth\s*prakash|satyarthaprakash)",
)

if not BUCKET_NAME:
    raise RuntimeError("FIREBASE_STORAGE_BUCKET is required.")

for model_path in [
    CONTENT_ROUTER_PATH,
    LANGUAGE_PROFILE_PATH,
    SOURCE_RETRIEVER_PATH,
]:
    if not model_path.exists():
        raise RuntimeError(f"Missing model file: {model_path}")

if not firebase_admin._apps:
    firebase_admin.initialize_app(
        options={
            "projectId": PROJECT_ID,
            "storageBucket": BUCKET_NAME,
        }
    )

db = firestore.client()
bucket = storage.bucket(BUCKET_NAME)

content_router = joblib.load(CONTENT_ROUTER_PATH)
language_profile_model = joblib.load(LANGUAGE_PROFILE_PATH)
source_retriever = joblib.load(SOURCE_RETRIEVER_PATH)

source_vectorizer = source_retriever["vectorizer"]
source_matrix = source_retriever["matrix"]
source_items = source_retriever["items"]

app = FastAPI(title="Vedic Dharma Import Intelligence")

app.add_middleware(
    CORSMiddleware,
    allow_origins=os.getenv("ALLOWED_ORIGINS", "*").split(","),
    allow_credentials=False,
    allow_methods=["GET", "POST", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type"],
)


class AnalyseRequest(BaseModel):
    text: str | None = None
    storagePath: str | None = None
    fileName: str | None = None
    sourceLabel: str | None = None


class ImportWorkerRequest(BaseModel):
    """Payload delivered only by Cloud Tasks to the private worker route."""

    jobId: str
    kind: str
    startPage: int | None = None
    endPage: int | None = None


def require_admin(authorization: str | None) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing Firebase token")

    try:
        token = authorization.removeprefix("Bearer ").strip()
        decoded = auth.verify_id_token(token)
    except Exception as error:
        raise HTTPException(status_code=401, detail="Invalid Firebase token") from error

    uid = decoded["uid"]
    user_data = db.collection("users").document(uid).get().to_dict() or {}

    if user_data.get("role") != "admin" and user_data.get("admin") is not True:
        raise HTTPException(status_code=403, detail="Admin access required")

    return uid


def require_worker(authorization: str | None) -> None:
    """Accept only the Cloud Tasks OIDC identity on the worker endpoint."""
    if not SERVICE_URL or not TASK_SERVICE_ACCOUNT:
        raise HTTPException(
            status_code=500,
            detail="Cloud Tasks worker environment is not configured",
        )

    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Missing worker token")

    try:
        token = authorization.removeprefix("Bearer ").strip()
        claims = google_id_token.verify_oauth2_token(
            token,
            google_auth_requests.Request(),
            SERVICE_URL,
        )
    except Exception as error:
        raise HTTPException(status_code=401, detail="Invalid worker token") from error

    if (
        claims.get("email") != TASK_SERVICE_ACCOUNT
        or claims.get("email_verified") is not True
    ):
        raise HTTPException(status_code=403, detail="Unexpected worker identity")


def require_tasks_configuration() -> None:
    if not SERVICE_URL or not TASK_SERVICE_ACCOUNT:
        raise HTTPException(
            status_code=500,
            detail="Cloud Tasks is not configured on the import model service",
        )


def slugify(value: str) -> str:
    ascii_value = unicodedata.normalize("NFKD", value).encode(
        "ascii",
        "ignore",
    ).decode("ascii")
    slug = re.sub(r"[^a-z0-9]+", "-", ascii_value.lower()).strip("-")
    return slug[:100] or uuid.uuid5(uuid.NAMESPACE_URL, value).hex


def first_useful_line(text: str) -> str:
    for line in text.splitlines():
        line = line.strip()

        if not line:
            continue

        if re.fullmatch(r"(page\s*)?\d+", line, flags=re.IGNORECASE):
            continue

        if len(line) > 2:
            return line[:160]

    return "Untitled import"


def clean_bilingual_title(title: str) -> str:
    """Keep one bilingual title when OCR repeats the heading twice."""
    cleaned = re.sub(r"\s+", " ", title).strip().rstrip(":：")
    title_marker = re.compile(
        r"(?i)(mantra|bhajan|prayer|stotra|shloka|मन्त्र|मंत्र|भजन|स्तोत्र)",
    )
    parts = [part.strip() for part in re.split(r"\s*:\s*", cleaned) if part.strip()]
    title_parts = [part for part in parts if title_marker.search(part)]

    if len(title_parts) >= 2:
        # OCR often prints a rough title then repeats a clearer version after
        # a colon.  Prefer the longest candidate and the later one on a tie.
        _, cleaned = max(
            enumerate(title_parts),
            key=lambda item: (len(re.sub(r"\s+", "", item[1])), item[0]),
        )

    return re.sub(r"\s*[-–—]\s*", " — ", cleaned).strip()


def prayer_heading_title(line: str) -> str | None:
    """Return a visible prayer-book heading without treating body text as one."""
    numbered_match = NUMBERED_ENTRY_START.match(line)

    if numbered_match is not None:
        return numbered_match.group("title").strip()

    compact = re.sub(r"\s+", " ", line).strip(" :-–—")

    if not compact or len(compact) > 90:
        return None

    # A verse, transliteration, or translation normally ends in punctuation.
    # Short standalone headings such as "Shanti Path" do not.
    if re.search(r"[.!?।॥]", compact):
        return None

    ascii_compact = unicodedata.normalize("NFKD", compact).encode(
        "ascii",
        "ignore",
    ).decode().lower()

    latin_markers = (
        "mantra",
        "bhajan",
        "prayer",
        "path",
        "paath",
        "stotra",
        "shloka",
    )
    devanagari_markers = (
        "मन्त्र",
        "मंत्र",
        "भजन",
        "स्तोत्र",
        "पाठ",
    )

    if any(marker in ascii_compact for marker in latin_markers):
        return compact

    if any(marker in compact for marker in devanagari_markers):
        return compact

    return None


def is_ritual_closing_marker(line: str) -> bool:
    """Identify a standalone closing label such as 'Iti Sandhyopasanavidhih'."""
    compact = line.strip().strip("()（） ").lower()
    ascii_compact = unicodedata.normalize("NFKD", compact).encode(
        "ascii",
        "ignore",
    ).decode().lower()

    return compact.startswith("इति") or ascii_compact.startswith("iti")


def numbered_entry_title(line: str) -> str | None:
    """Return a numbered entry title, while rejecting citation-only lines."""
    match = NUMBERED_ENTRY_START.match(line)

    if match is None:
        return None

    title = match.group("title").strip()

    # A source like "14/3/1/30 - Satyarthaprakash" is not a new item.
    if re.fullmatch(r"\d+(?:\s*[/.:]\s*\d+)+\s*[-–—]?.*", title):
        return None

    return title


def group_heading_for_line(lines: list[str], index: int) -> str | None:
    """Find a named prayer group heading immediately before numbered entries."""
    line = lines[index]
    atha_match = ATHA_GROUP_MARKER.match(line)

    if atha_match is not None:
        title = clean_bilingual_title(atha_match.group("title"))
        if title:
            return title

    heading = prayer_heading_title(line)

    if heading is None:
        compact_line = re.sub(r"\s+", " ", line).strip(" :-–—")

        if (
            not compact_line
            or len(compact_line) > 100
            or re.search(r"[.!?।॥]", compact_line)
        ):
            return None

        heading = compact_line

    compact = heading.lower()
    is_group_label = any(marker in compact for marker in GROUP_HEADING_MARKERS)

    if not is_group_label:
        return None

    # A label is only a group if a numbered member starts shortly below it.
    for next_line in lines[index + 1 : index + 5]:
        if numbered_entry_title(next_line) is not None:
            return clean_bilingual_title(heading)

    return None


def split_prayer_book_sections(cleaned: str) -> list[ImportSection]:
    """Split a ritual page while retaining only reliable named group structure.

    - A named heading followed by numbered members becomes group metadata.
    - Each numbered member remains its own Mantra candidate.
    - Standalone 'Iti ...' lines close a group and are not stored as content.
    - Numbered entries without a named group remain separate, ungrouped items.
    """
    lines = [line.strip() for line in cleaned.splitlines() if line.strip()]
    entries: list[ImportSection] = []
    current_lines: list[str] = []
    active_group: dict[str, Any] | None = None
    current_group_order: int | None = None
    found_boundary = False

    def finish_current() -> None:
        nonlocal current_lines
        entry = "\n".join(current_lines).strip()

        if len(entry) >= 40:
            group_draft = None

            if active_group is not None and current_group_order is not None:
                group_draft = {
                    "key": active_group["key"],
                    "title": active_group["title"],
                    "order": current_group_order,
                    "method": "named_heading_with_numbered_members",
                }

            entries.append(ImportSection(text=entry, group_draft=group_draft))

        current_lines = []

    for index, line in enumerate(lines):
        if is_ritual_closing_marker(line):
            finish_current()
            active_group = None
            current_group_order = None
            found_boundary = True
            continue

        group_title = group_heading_for_line(lines, index)

        if group_title is not None:
            finish_current()
            active_group = {
                "key": slugify(f"{group_title}-{index}"),
                "title": group_title,
                "nextOrder": 1,
            }
            current_group_order = None
            found_boundary = True
            continue

        if numbered_entry_title(line) is not None:
            finish_current()
            current_lines = [line]
            current_group_order = None

            if active_group is not None:
                current_group_order = active_group["nextOrder"]
                active_group["nextOrder"] += 1

            found_boundary = True
            continue

        # A non-group heading begins a standalone verse and prevents text from
        # a previous group leaking into it. Inside an active Atha/Iti section,
        # that visible heading is instead the next unnumbered group member.
        if prayer_heading_title(line) is not None:
            finish_current()
            current_lines = [line]

            if active_group is not None:
                current_group_order = active_group["nextOrder"]
                active_group["nextOrder"] += 1
            else:
                current_group_order = None

            found_boundary = True
            continue

        # An Atha group can contain unnumbered body text. The next actual text
        # becomes its first member and stays in the group until an Iti marker.
        if active_group is not None and not current_lines:
            current_group_order = active_group["nextOrder"]
            active_group["nextOrder"] += 1

        current_lines.append(line)

    finish_current()

    return entries if found_boundary else []


def split_prayer_book_entries(cleaned: str) -> list[str]:
    """Compatibility helper for callers that need strings only."""
    return [section.text for section in split_prayer_book_sections(cleaned)]

    return entries if found_boundary else []


def extract_other_source_reference(line: str) -> tuple[str, str]:
    """Return a printed non-Vedic reference and the line without that reference."""
    stripped = line.strip()

    match = OTHER_SOURCE_NAME.search(stripped)

    if match is None:
        return "", stripped

    before = stripped[: match.start()].rstrip(" -–—|")
    reference = stripped[match.start() :].strip()

    # A line such as "14/3/1/30 - Satyarthaprakash chapter 7" is wholly a
    # reference, while a Sanskrit line followed by "Shatpath Brahman" keeps
    # its verse and sends only the trailing source to the source field.
    numeric_reference_prefix = re.fullmatch(
        r"\d+(?:\s*[/.:]\s*\d+)+\s*[-–—]?",
        before,
    )

    if not before or numeric_reference_prefix:
        return stripped.rstrip(". "), ""

    return reference.rstrip(". "), before


def inferred_mantra_title(roman_text: str, sanskrit_text: str) -> str:
    """Give an unheaded verse a reviewable title from its first transliterated phrase."""
    seed = roman_text or sanskrit_text

    if not seed:
        return "Untitled mantra"

    first_line = next(
        (line.strip() for line in seed.splitlines() if line.strip()),
        seed.strip(),
    )
    phrase = re.split(r"[.!?।॥]", first_line, maxsplit=1)[0].strip()
    phrase = re.sub(r"(?i)^(?:a?um|om|o3m)\s+", "", phrase)
    words = phrase.split()
    candidate = " ".join(words[:6]).strip()

    if re.search(r"[A-Za-z]", candidate):
        return candidate.title()[:80] or "Untitled mantra"

    return candidate[:80] or "Untitled mantra"


def is_usable_digital_pdf_text(text: str) -> bool:
    """Reject PDF text that is technically non-empty but broken into glyphs."""
    compact = re.sub(r"\s+", "", text)

    if len(compact) < 80:
        return False

    # Null characters and replacement characters are strong signs that a PDF
    # font cannot be decoded safely by the embedded-text extractor.
    if "\x00" in text or "\ufffd" in text:
        return False

    lines = [line.strip() for line in text.splitlines() if line.strip()]

    if len(lines) < 12:
        return True

    short_lines = sum(
        1
        for line in lines
        if len(re.sub(r"\s+", "", line)) <= 2
    )
    short_line_ratio = short_lines / len(lines)
    line_density = len(lines) / max(len(compact), 1)

    # Normal verses can have short lines, but a page made mostly of one- or
    # two-character lines is a broken font extraction and needs OCR.
    return not (short_line_ratio >= 0.45 and line_density >= 0.08)


def open_pdf_reader(data: bytes) -> PdfReader:
    reader = PdfReader(io.BytesIO(data))

    if reader.is_encrypted:
        reader.decrypt("")

    return reader


def ocr_pdf_page(data: bytes, page_number: int) -> str:
    """OCR one page only, rather than rendering an entire book at once."""
    images = convert_from_bytes(
        data,
        dpi=300,
        grayscale=True,
        first_page=page_number,
        last_page=page_number,
    )

    if not images:
        return ""

    return pytesseract.image_to_string(
        images[0],
        lang="eng+hin",
        config="--oem 1 --psm 3",
    ).strip()


def extract_pdf_page_text(
    data: bytes,
    reader: PdfReader,
    page_number: int,
) -> tuple[str, str]:
    """Prefer a PDF text layer and OCR only an individual broken page."""
    if page_number < 1 or page_number > len(reader.pages):
        raise HTTPException(status_code=400, detail="Invalid PDF page number")

    digital_text = reader.pages[page_number - 1].extract_text() or ""

    if is_usable_digital_pdf_text(digital_text):
        return digital_text.strip(), "digital"

    return ocr_pdf_page(data, page_number), "ocr"


def extract_pdf_text(data: bytes) -> str:
    """Compatibility helper for local scripts; imports use page workers."""
    reader = open_pdf_reader(data)
    pages = []

    for page_number in range(1, min(len(reader.pages), MAX_PDF_PAGES) + 1):
        page_text, _ = extract_pdf_page_text(data, reader, page_number)
        pages.append(page_text)

    return "\n\n".join(page for page in pages if page).strip()


def extract_uploaded_text(data: bytes, file_name: str) -> str:
    extension = Path(file_name).suffix.lower()

    if extension in {".txt", ".md"}:
        return data.decode("utf-8", errors="replace").strip()

    if extension == ".docx":
        document = Document(io.BytesIO(data))
        return "\n".join(
            paragraph.text.strip()
            for paragraph in document.paragraphs
            if paragraph.text.strip()
        )

    if extension == ".pdf":
        return extract_pdf_text(data)

    if extension in {".jpg", ".jpeg", ".png", ".webp"}:
        image = Image.open(io.BytesIO(data)).convert("RGB")
        return pytesseract.image_to_string(image, lang="eng+hin").strip()

    raise HTTPException(
        status_code=400,
        detail="Supported files are PDF, DOCX, TXT, PNG, JPG, and WEBP.",
    )


def load_storage_bytes(uid: str, storage_path: str) -> bytes:
    allowed_admin_upload = storage_path.startswith(f"admin_imports/{uid}/")
    allowed_resource_upload = storage_path.startswith("pdf_resources/")

    if not allowed_admin_upload and not allowed_resource_upload:
        raise HTTPException(status_code=403, detail="Invalid Storage location")

    blob = bucket.blob(storage_path)

    if not blob.exists():
        raise HTTPException(status_code=404, detail="Uploaded file was not found")

    if blob.size and blob.size > MAX_FILE_BYTES:
        raise HTTPException(status_code=400, detail="File is larger than 25 MB")

    return blob.download_as_bytes()


def normalise_import_text(text: str) -> str:
    cleaned = text.replace("\r\n", "\n").replace("\r", "\n")
    cleaned = re.sub(r"(?m)^\s*(page\s*)?\d+\s*$", "", cleaned)
    return re.sub(r"\n{3,}", "\n\n", cleaned).strip()


def split_numbered_prayer_entries(cleaned: str) -> list[str]:
    matches = list(NUMBERED_ENTRY_START.finditer(cleaned))

    if not matches:
        return []

    entries = []

    for index, match in enumerate(matches):
        end = matches[index + 1].start() if index + 1 < len(matches) else len(cleaned)
        entry = cleaned[match.start() : end].strip()

        if len(entry) >= 40:
            entries.append(entry)

    return entries


def _generic_chunks(cleaned: str) -> list[str]:
    """Create paragraph chunks when a page has no prayer-book structure."""
    numbered_entries = split_numbered_prayer_entries(cleaned)

    if numbered_entries:
        return numbered_entries[:200]

    blocks = [
        block.strip()
        for block in re.split(r"\n\s*\n+", cleaned)
        if len(block.strip()) >= 40
    ]

    if not blocks:
        blocks = [cleaned]

    chunks = []

    for block in blocks:
        lines = [line.strip() for line in block.splitlines() if line.strip()]
        current_lines = []
        current_length = 0

        for line in lines:
            if current_lines and current_length + len(line) + 1 > 700:
                chunks.append("\n".join(current_lines))
                current_lines = [line]
                current_length = len(line)
            else:
                current_lines.append(line)
                current_length += len(line) + 1

        if current_lines:
            chunks.append("\n".join(current_lines))

    return [chunk for chunk in chunks if len(chunk.strip()) >= 40][:200]



# VD_IMPORT_STRUCTURED_ADMIN_V2
# Deterministic parsing for admin-prepared import files.
#
# This path runs BEFORE the probabilistic prayer-book/model path.
# Explicit labels must never be reinterpreted as content.

_STRUCTURED_LABEL_ALIASES = {
    "TITLE": "title",
    "CONTENT TYPE": "content_type",
    "TYPE": "content_type",
    "SANSKRIT": "sanskrit",
    "SANSKRIT TEXT": "sanskrit",
    "LYRICS": "lyrics",
    "ROMAN": "roman",
    "ROMAN TRANSLITERATION": "roman",
    "TRANSLITERATION": "roman",
    "HINDI": "hindi",
    "HINDI TRANSLATION": "hindi",
    "HINDI MEANING": "hindi_meaning",
    "ENGLISH": "english_translation",
    "ENGLISH TRANSLATION": "english_translation",
    "MEANING": "meaning",
    "EXPLANATION": "explanation",
    "PRACTICE INSTRUCTION": "practice_instruction",
    "SCRIPTURAL SOURCE": "scriptural_source",
    "BOOK SOURCE": "book_source",
    "SOURCE": "source",
    "CATEGORY": "category",
    "DESCRIPTION": "description",
    "TAGS": "tags",
    "AUDIO URL": "audio_url",
    "DURATION SECONDS": "duration_seconds",
    "FEATURED": "is_featured",
    "IS FEATURED": "is_featured",
    "ENGLISH HEADING IN BOOK": "english_heading",
}

_STRUCTURED_RECORD_MARKERS = {
    "MANTRA",
    "BHAJAN",
    "PRAYER SET",
    "PRAYERSET",
}


def _structured_header(
    line: str,
) -> tuple[str, str] | None:
    match = re.match(
        r"^\s*([A-Za-z][A-Za-z0-9 /&_-]{1,50})\s*:\s*(.*)$",
        line,
    )

    if match is None:
        return None

    label = re.sub(
        r"\s+",
        " ",
        match.group(1).strip().upper(),
    )

    return label, match.group(2).strip()


def _clean_structured_value(value: str) -> str:
    value = value.strip()

    lowered = value.lower()

    if (
        "keep empty" in lowered
        or "do not generate" in lowered
        or lowered in {"none", "n/a", "null", "-"}
    ):
        return ""

    return value


def _parse_structured_candidate_data(
    text: str,
) -> dict[str, str]:
    values: dict[str, list[str]] = {}
    active_key: str | None = None

    lines = text.splitlines()

    for index, raw_line in enumerate(lines):
        line = raw_line.strip()

        if not line:
            continue

        if index == 0:
            numbered = re.match(
                r"^\s*\d+\.\s+(.+?)\s*$",
                line,
            )

            if numbered is not None:
                values.setdefault(
                    "title",
                    [],
                ).append(
                    numbered.group(1).strip()
                )
                continue

        header = _structured_header(line)

        if header is not None:
            label, inline_value = header

            key = _STRUCTURED_LABEL_ALIASES.get(label)

            if key is not None:
                active_key = key
                values.setdefault(key, [])

                if inline_value:
                    values[key].append(
                        inline_value
                    )

                continue

        if active_key is not None:
            values.setdefault(
                active_key,
                [],
            ).append(line)

    result: dict[str, str] = {}

    for key, parts in values.items():
        value = "\n".join(
            part.strip()
            for part in parts
            if part.strip()
        ).strip()

        result[key] = (
            _clean_structured_value(value)
        )

    return result


def _looks_like_structured_admin_text(
    cleaned: str,
) -> bool:
    labelled_count = 0
    marker_count = 0

    for raw_line in cleaned.splitlines():
        line = raw_line.strip()

        if not line:
            continue

        upper = line.upper()

        if upper in _STRUCTURED_RECORD_MARKERS:
            marker_count += 1
            continue

        header = _structured_header(line)

        if header is None:
            continue

        label, _ = header

        if label == "MANTRA GROUP":
            return True

        if label in _STRUCTURED_LABEL_ALIASES:
            labelled_count += 1

    return (
        labelled_count >= 2
        or (
            marker_count >= 1
            and labelled_count >= 1
        )
    )


def split_structured_admin_sections(
    cleaned: str,
) -> list[ImportSection]:
    """
    Split explicitly labelled admin input deterministically.

    MANTRA GROUP is metadata only.
    BHAJAN/MANTRA markers are record separators only.
    Scripture citations can never become group titles.
    """
    if not _looks_like_structured_admin_text(
        cleaned
    ):
        return []

    lines = cleaned.splitlines()
    entries: list[ImportSection] = []

    active_group: dict[str, Any] | None = None
    current_group_order: int | None = None
    current_lines: list[str] = []
    reading_group_metadata = False

    def finish_current() -> None:
        nonlocal current_lines
        nonlocal current_group_order

        payload_lines = list(current_lines)

        if (
            active_group is not None
            and current_group_order is not None
            and active_group.get("category")
        ):
            already_has_category = any(
                (
                    _structured_header(line)
                    or ("", "")
                )[0]
                == "CATEGORY"
                for line in payload_lines
            )

            if not already_has_category:
                payload_lines.append(
                    "CATEGORY: "
                    + str(
                        active_group[
                            "category"
                        ]
                    )
                )

        payload = "\n".join(
            payload_lines
        ).strip()

        data = (
            _parse_structured_candidate_data(
                payload
            )
            if payload
            else {}
        )

        has_content = bool(
            data.get("title")
            or data.get("sanskrit")
            or data.get("lyrics")
            or data.get("roman")
            or data.get("english_translation")
        )

        if payload and has_content:
            group_draft = None

            if (
                active_group is not None
                and current_group_order
                is not None
            ):
                group_draft = {
                    "key":
                        active_group["key"],
                    "title":
                        active_group["title"],
                    "order":
                        current_group_order,
                    "method":
                        "structured_admin_labels",
                    "category":
                        active_group.get(
                            "category",
                            "",
                        ),
                    "description":
                        active_group.get(
                            "description",
                            "",
                        ),
                }

            entries.append(
                ImportSection(
                    text=payload,
                    group_draft=group_draft,
                )
            )

        current_lines = []
        current_group_order = None

    for raw_line in lines:
        line = raw_line.strip()

        if not line:
            if current_lines:
                current_lines.append("")
            continue

        header = _structured_header(line)

        if (
            header is not None
            and header[0] == "MANTRA GROUP"
        ):
            finish_current()

            title = header[1].strip()

            active_group = {
                "key": slugify(
                    "structured-group-"
                    + title
                ),
                "title": title,
                "nextOrder": 1,
                "category": "",
                "description": "",
            }

            reading_group_metadata = True
            continue

        upper = line.upper()

        if upper in _STRUCTURED_RECORD_MARKERS:
            finish_current()
            active_group = None
            reading_group_metadata = False
            continue

        if (
            active_group is not None
            and reading_group_metadata
            and header is not None
            and header[0]
            in {
                "CATEGORY",
                "DESCRIPTION",
            }
        ):
            if header[0] == "CATEGORY":
                active_group[
                    "category"
                ] = header[1].strip()
            else:
                active_group[
                    "description"
                ] = header[1].strip()

            continue

        numbered = re.match(
            r"^\s*\d+\.\s+(.+?)\s*$",
            line,
        )

        if (
            active_group is not None
            and numbered is not None
        ):
            finish_current()

            reading_group_metadata = False

            current_group_order = (
                active_group["nextOrder"]
            )

            active_group["nextOrder"] += 1

            current_lines = [line]
            continue

        current_lines.append(line)

    finish_current()

    return entries


def structured_content_type(
    text: str,
) -> str | None:
    data = _parse_structured_candidate_data(
        text
    )

    explicit = (
        data.get(
            "content_type",
            "",
        )
        .strip()
        .lower()
        .replace(" ", "")
    )

    mapping = {
        "mantra": "mantra",
        "bhajan": "bhajan",
        "prayerset": "prayerset",
        "mantragroup": "mantragroup",
    }

    if explicit in mapping:
        return mapping[explicit]

    if data.get("lyrics"):
        return "bhajan"

    if (
        data.get("sanskrit")
        or data.get("scriptural_source")
    ):
        return "mantra"

    return None


def _source_name_key(value: str) -> str:
    value = unicodedata.normalize(
        "NFKD",
        value,
    ).encode(
        "ascii",
        "ignore",
    ).decode(
        "ascii"
    ).lower()

    value = value.replace("pages", "page")

    return re.sub(
        r"[^a-z0-9]+",
        " ",
        value,
    ).strip()


def explicit_or_retrieved_source_evidence(
    text: str,
) -> dict[str, Any]:
    data = _parse_structured_candidate_data(
        text
    )

    requested = (
        data.get("book_source", "")
        .strip()
    )

    explicit_source = (
        data.get("source", "")
        .strip()
    )

    if (
        not requested
        and "vedkijyoti"
        in explicit_source.lower()
    ):
        requested = explicit_source

    if requested:
        requested_key = (
            _source_name_key(
                requested
            )
        )

        for item in source_items:
            source = str(
                item.get(
                    "source",
                    "",
                )
            ).strip()

            if (
                _source_name_key(source)
                == requested_key
            ):
                return {
                    "suggestedSource":
                        source,
                    "confidence":
                        1.0,
                    "confirmed":
                        True,
                    "matches": [
                        {
                            "source":
                                source,
                            "contentType":
                                item.get(
                                    "contentType",
                                    "",
                                ),
                            "score":
                                1.0,
                            "preview":
                                item.get(
                                    "preview",
                                    "",
                                ),
                        }
                    ],
                    "method":
                        "explicit_book_source_exact",
                }

    result = find_source_evidence(text)

    if requested:
        result = dict(result)
        result["requestedSource"] = requested
        result["method"] = (
            "explicit_book_source_semantic_check"
        )

    return result


def extract_structured_candidate_fields(
    text: str,
    content_type: str,
    source_label: str,
    source_evidence: dict[str, Any],
) -> tuple[
    dict[str, Any],
    dict[str, Any],
] | None:
    data = _parse_structured_candidate_data(
        text
    )

    if not any(
        data.get(key)
        for key in (
            "title",
            "sanskrit",
            "lyrics",
            "roman",
            "english_translation",
        )
    ):
        return None

    language_text = "\n".join(
        value
        for key, value in data.items()
        if key
        in {
            "sanskrit",
            "lyrics",
            "roman",
            "hindi",
            "hindi_meaning",
            "english_translation",
            "meaning",
            "explanation",
        }
        and value
    )

    language_data = analyse_languages(
        language_text
    )

    explicit_source = (
        data.get(
            "scriptural_source",
            "",
        ).strip()
        or data.get(
            "source",
            "",
        ).strip()
    )

    source = explicit_source

    # A structured BOOK SOURCE / SOURCE label is authoritative metadata.
    # Keep it on the saved record even when semantic source verification is
    # represented separately through sourceEvidence.
    if not source:
        source = str(
            source_evidence.get(
                "requestedSource",
                "",
            )
            or ""
        ).strip()

    if (
        not source
        and source_evidence.get(
            "confirmed"
        )
    ):
        source = str(
            source_evidence.get(
                "suggestedSource",
                "",
            )
            or ""
        ).strip()

    category = (
        data.get(
            "category",
            "",
        ).strip()
        or content_type
    )

    tags_value = data.get(
        "tags",
        "",
    )

    tags = [
        tag.strip()
        for tag in tags_value.split(",")
        if tag.strip()
    ]

    featured_value = (
        data.get(
            "is_featured",
            "",
        )
        .strip()
        .lower()
    )

    is_featured = (
        featured_value
        in {
            "true",
            "yes",
            "1",
        }
    )

    try:
        duration_seconds = int(
            data.get(
                "duration_seconds",
                "",
            )
            or 0
        )
    except ValueError:
        duration_seconds = 0

    audio_url = (
        data.get(
            "audio_url",
            "",
        ).strip()
        or None
    )

    common = {
        "title":
            data.get(
                "title",
                "",
            ).strip(),
        "category":
            category,
        "source":
            source,
        "tags":
            tags,
        "isFeatured":
            is_featured,
    }

    if content_type == "mantra":
        fields = {
            **common,
            "sanskritText":
                data.get(
                    "sanskrit",
                    "",
                ).strip(),
            "romanTransliteration":
                data.get(
                    "roman",
                    "",
                ).strip(),
            "hindiTranslation":
                data.get(
                    "hindi",
                    "",
                ).strip(),
            "englishTranslation":
                data.get(
                    "english_translation",
                    "",
                ).strip(),
            "explanation":
                data.get(
                    "explanation",
                    "",
                ).strip(),
            "practiceInstruction":
                data.get(
                    "practice_instruction",
                    "",
                ).strip(),
            "audioUrl":
                audio_url,
            "durationSeconds":
                duration_seconds,
        }

    elif content_type == "bhajan":
        fields = {
            **common,
            "lyrics":
                data.get(
                    "lyrics",
                    "",
                ).strip(),
            "romanTransliteration":
                data.get(
                    "roman",
                    "",
                ).strip(),
            "hindiMeaning":
                (
                    data.get(
                        "hindi_meaning",
                        "",
                    ).strip()
                    or data.get(
                        "hindi",
                        "",
                    ).strip()
                ),
            "meaning":
                (
                    data.get(
                        "meaning",
                        "",
                    ).strip()
                    or data.get(
                        "english_translation",
                        "",
                    ).strip()
                ),
            "audioUrl":
                audio_url,
            "durationSeconds":
                duration_seconds,
        }

    elif content_type == "prayerset":
        fields = {
            **common,
            "description":
                data.get(
                    "description",
                    "",
                ).strip(),
            "items": [],
        }

    elif content_type == "mantragroup":
        fields = {
            **common,
            "description":
                data.get(
                    "description",
                    "",
                ).strip(),
            "mantraIds": [],
        }

    else:
        return None

    return fields, language_data


def build_import_sections(text: str) -> list[ImportSection]:
    """Return review candidates, preferring exact admin labels when present."""
    cleaned = normalise_import_text(text)

    structured_sections = split_structured_admin_sections(
        cleaned
    )

    if structured_sections:
        return structured_sections[:200]

    prayer_sections = split_prayer_book_sections(
        cleaned
    )

    if prayer_sections:
        return prayer_sections[:200]

    return [
        ImportSection(text=chunk)
        for chunk in _generic_chunks(cleaned)
    ][:200]

def chunk_text(text: str) -> list[str]:
    """Compatibility helper used by scripts that expect plain text chunks."""
    return [section.text for section in build_import_sections(text)]


def heuristic_type(text: str) -> tuple[str, float] | None:
    lower_text = text.lower()

    if "bhajan" in lower_text or "भजन" in text or "refrain" in lower_text:
        return "bhajan", 0.95

    if any(word in lower_text for word in ["festival", "purnima", "jayanti"]):
        return "festival", 0.92

    if any(word in lower_text for word in ["prayer set", "hawan mode", "sequence"]):
        return "prayerset", 0.90

    if any(word in lower_text for word in ["instruction", "guidance", "step", "how to"]):
        return "instruction", 0.90

    return None


def detect_type(text: str) -> tuple[str, float, str]:
    detected_heuristic = heuristic_type(text)

    if detected_heuristic is not None:
        return detected_heuristic[0], detected_heuristic[1], "rule"

    probabilities = content_router.predict_proba([text])[0]
    index = int(probabilities.argmax())

    return (
        str(content_router.classes_[index]),
        round(float(probabilities[index]), 4),
        "vedic_content_router_v1",
    )


def profile_line(line: str) -> dict[str, Any]:
    has_devanagari = bool(re.search(r"[\u0900-\u097F]", line))
    has_latin = bool(re.search(r"[A-Za-z]", line))
    has_iast = bool(re.search(r"[āīūṛṝḷṅñṭḍṇśṣṃḥ]", line.lower()))

    if has_devanagari and has_latin:
        return {
            "text": line,
            "label": "mixed",
            "script": "mixed",
            "confidence": 1.0,
            "requiresReview": True,
        }

    if not has_devanagari and not has_latin:
        return {
            "text": line,
            "label": "unknown",
            "script": "unknown",
            "confidence": 0.0,
            "requiresReview": True,
        }

    probabilities = language_profile_model.predict_proba([line])[0]
    index = int(probabilities.argmax())
    label = str(language_profile_model.classes_[index])
    confidence = round(float(probabilities[index]), 4)

    if has_devanagari:
        allowed_labels = {"sanskrit_devanagari", "hindi_devanagari"}
    else:
        allowed_labels = {"english", "roman_hindi", "roman_sanskrit"}

    if label not in allowed_labels:
        label = "unknown"
        confidence = 0.0

    return {
        "text": line,
        "label": label,
        "script": "devanagari" if has_devanagari else "latin",
        "confidence": confidence,
        "requiresReview": confidence < LANGUAGE_CONFIDENCE_THRESHOLD,
    }


def extract_devanagari_from_mixed_line(line: str) -> str:
    """Keep Devanagari text when OCR inserts short Latin fragments into it."""
    cleaned = re.sub(
        r"(?<=[\u0900-\u097F])\d+(?=[\u0900-\u097F])",
        "",
        line,
    )
    cleaned = re.sub(
        r"(?<=[\u0900-\u097F])\s*[A-Za-z]{1,4}\s*[:;]?\s*(?=[\u0900-\u097F])",
        " ",
        cleaned,
    )
    cleaned = re.sub(
        r"\b[A-Za-z]{1,4}\s*[:;]?\s*(?=[\u0900-\u097F])",
        "",
        cleaned,
    )

    segments = re.findall(r"[\u0900-\u097F]+", cleaned)
    return " ".join(segments).strip()


def analyse_languages(text: str) -> dict[str, Any]:
    buckets = {
        "sanskrit_devanagari": [],
        "hindi_devanagari": [],
        "roman_sanskrit": [],
        "roman_hindi": [],
        "english": [],
    }

    profiles = []

    for line in text.splitlines():
        line = line.strip()

        if len(line) < 3:
            continue

        profile = profile_line(line)
        profiles.append(profile)

        if profile["label"] == "mixed":
            salvaged_sanskrit = extract_devanagari_from_mixed_line(line)

            if len(salvaged_sanskrit) >= 3:
                buckets["sanskrit_devanagari"].append(salvaged_sanskrit)

            continue

        # Preserve text even when confidence is low.  The candidate remains
        # flagged for admin review, but blank fields are worse than visible
        # text that a reviewer can correct.
        if profile["label"] in buckets:
            buckets[profile["label"]].append(line)

    review_count = sum(
        1 for profile in profiles if profile["requiresReview"]
    )

    return {
        "buckets": buckets,
        "summary": {
            "lineCount": len(profiles),
            "reviewLineCount": review_count,
            "labels": {
                label: len(lines)
                for label, lines in buckets.items()
            },
        },
        "requiresReview": review_count > 0,
    }


def heading_for_line(line: str) -> str | None:
    compact = re.sub(r"\s+", " ", line.lower()).strip(" :-")

    if len(compact) > 80:
        return None

    if compact in {
        "sanskrit",
        "sanskrit text",
        "original text",
        "mantra text",
        "devanagari",
    } or line.strip() in {"संस्कृत", "मंत्र", "मन्त्र"}:
        return "sanskrit"

    if compact in {
        "roman",
        "roman text",
        "roman transliteration",
        "transliteration",
        "pronunciation",
    }:
        return "roman"

    if compact in {
        "hindi",
        "hindi translation",
        "hindi meaning",
        "meaning in hindi",
    } or line.strip() in {
        "हिंदी",
        "हिन्दी",
        "हिंदी अनुवाद",
        "हिन्दी अनुवाद",
    }:
        return "hindi"

    if compact in {
        "english",
        "translation",
        "english translation",
        "english meaning",
        "meaning in english",
    }:
        return "english_translation"

    if compact in {
        "explanation",
        "english explanation",
        "meaning",
        "interpretation",
        "significance",
        "commentary",
        "notes",
    } or line.strip() in {"व्याख्या", "भावार्थ"}:
        return "explanation"

    return None


def extract_labelled_sections(
    text: str,
) -> tuple[dict[str, list[str]], set[str]]:
    sections = {
        "sanskrit": [],
        "roman": [],
        "hindi": [],
        "english_translation": [],
        "explanation": [],
    }

    heading_lines = set()
    active_section: str | None = None

    for raw_line in text.splitlines():
        line = raw_line.strip()

        if not line:
            continue

        heading = heading_for_line(line)

        if heading is not None:
            active_section = heading
            heading_lines.add(line)
            continue

        if active_section is not None:
            sections[active_section].append(line)

    return sections, heading_lines


def split_unlabelled_english(
    lines: list[str],
) -> tuple[list[str], list[str]]:
    translation_lines = []
    explanation_lines = []
    active_target = "translation"

    explanation_pattern = re.compile(
        r"\b("
        r"this (mantra|verse|prayer|bhajan)|"
        r"is a prayer|"
        r"means that|"
        r"signifies|"
        r"represents|"
        r"teaches|"
        r"explains|"
        r"guides us|"
        r"reminds us|"
        r"refers to"
        r")\b",
        flags=re.IGNORECASE,
    )

    for line in lines:
        if explanation_pattern.search(line):
            active_target = "explanation"

        if active_target == "explanation":
            explanation_lines.append(line)
        else:
            translation_lines.append(line)

    return translation_lines, explanation_lines


def find_source_evidence(text: str) -> dict[str, Any]:
    query_matrix = source_vectorizer.transform([text])
    scores = cosine_similarity(query_matrix, source_matrix).ravel()
    ordered_indexes = scores.argsort()[::-1]

    matches = []
    seen_sources = set()

    for index in ordered_indexes:
        score = float(scores[index])

        if score <= 0:
            break

        item = source_items[int(index)]
        source = item["source"]

        if source in seen_sources:
            continue

        seen_sources.add(source)

        matches.append(
            {
                "source": source,
                "contentType": item["contentType"],
                "score": round(score, 4),
                "preview": item["preview"],
            }
        )

        if len(matches) == 3:
            break

    top_score = matches[0]["score"] if matches else 0.0
    suggested_source = matches[0]["source"] if matches else None

    return {
        "suggestedSource": suggested_source,
        "confidence": top_score,
        "confirmed": top_score >= SOURCE_CONFIRMATION_THRESHOLD,
        "matches": matches,
    }


def join_lines(lines: list[str]) -> str:
    return "\n".join(lines).strip()


def extract_prayer_entry_metadata(text: str) -> tuple[dict[str, Any], str]:
    """Separate headings, notes, and printed citations from body text."""
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    metadata: dict[str, Any] = {
        "title": "",
        "practiceInstruction": "",
        "explanationNotes": [],
        "source": "",
        "sourceParts": [],
    }

    if lines:
        heading_title = prayer_heading_title(lines[0])

        if heading_title is not None:
            metadata["title"] = clean_bilingual_title(heading_title)
            lines = lines[1:]

    body_lines = []
    has_body_content = False

    for line in lines:
        # Do not show a ritual closing label as an explanation.  The complete
        # imported source is still kept in rawText for the reviewer.
        if is_ritual_closing_marker(line):
            continue

        bracket_match = BRACKETED_NOTE.match(line)

        if bracket_match is not None:
            note = bracket_match.group("note").strip()
            explanation_match = EXPLANATION_NOTE.match(note)

            if explanation_match is not None:
                value = explanation_match.group("value").strip() or note
                metadata["explanationNotes"].append(value)
                continue

            if not metadata["practiceInstruction"] and not has_body_content:
                metadata["practiceInstruction"] = note
                continue

            # A later unlabelled note normally explains the verse rather than
            # describing the physical action at the start of the ritual.
            metadata["explanationNotes"].append(note)
            continue

        source_match = VEDIC_SOURCE_SUFFIX.search(line)

        if source_match is not None:
            source = source_match.group("source").strip()

            if source not in metadata["sourceParts"]:
                metadata["sourceParts"].append(source)

            line = line[: source_match.start()].rstrip(" -–—")

        other_source, line = extract_other_source_reference(line)

        if other_source and other_source not in metadata["sourceParts"]:
            metadata["sourceParts"].append(other_source)

        if line:
            body_lines.append(line)
            has_body_content = True

    metadata["source"] = " | ".join(metadata["sourceParts"])
    return metadata, "\n".join(body_lines).strip()


def extract_fields(
    text: str,
    content_type: str,
    source_label: str,
    source_evidence: dict[str, Any],
) -> tuple[dict[str, Any], dict[str, Any]]:
    structured_result = extract_structured_candidate_fields(
        text=text,
        content_type=content_type,
        source_label=source_label,
        source_evidence=source_evidence,
    )

    if structured_result is not None:
        return structured_result

    entry_metadata, body_text = extract_prayer_entry_metadata(text)
    language_data = analyse_languages(body_text)
    buckets = language_data["buckets"]

    labelled_sections, heading_lines = extract_labelled_sections(body_text)

    consumed_lines = set(heading_lines)

    for section_lines in labelled_sections.values():
        consumed_lines.update(section_lines)

    unlabelled_english = [
        line
        for line in buckets["english"]
        if line not in consumed_lines
    ]

    fallback_translation, fallback_explanation = split_unlabelled_english(
        unlabelled_english,
    )

    sanskrit_text = (
        join_lines(labelled_sections["sanskrit"])
        or join_lines(buckets["sanskrit_devanagari"])
    )

    # The language profile can reasonably confuse Roman Sanskrit and Roman
    # Hindi.  Inside a mantra candidate, both are still safer in the editable
    # Roman field than silently dropping the line; the candidate stays marked
    # for review.
    roman_bucket_lines = list(buckets["roman_sanskrit"])

    if content_type == "mantra":
        roman_bucket_lines.extend(buckets["roman_hindi"])

    roman_text = (
        join_lines(labelled_sections["roman"])
        or join_lines(roman_bucket_lines)
    )

    hindi_text = (
        join_lines(labelled_sections["hindi"])
        or join_lines(buckets["hindi_devanagari"])
    )

    english_translation = (
        join_lines(labelled_sections["english_translation"])
        or join_lines(fallback_translation)
    )

    explanation = (
        join_lines(labelled_sections["explanation"])
        or join_lines(fallback_explanation)
    )

    # An explicit citation in the book wins.  A source-retrieval result is
    # used only when its evidence is strong.  A file name is never a source.
    source = entry_metadata["source"] or (
        source_evidence["suggestedSource"]
        if source_evidence["confirmed"]
        else ""
    )

    explanation = join_lines(
        [
            *entry_metadata["explanationNotes"],
            explanation,
        ],
    )

    # Do not invent a title for an unheaded mantra. Its source text is enough
    # for the admin reviewer and the Flutter app has a display-only fallback
    # for library rows. Other content types still need a named container.
    fallback_title = ""

    if content_type != "mantra":
        fallback_title = first_useful_line(body_text)

    common = {
        "title": entry_metadata["title"] or fallback_title,
        "category": content_type,
        "source": source,
        "tags": [],
        "isFeatured": False,
    }

    if content_type == "mantra":
        fields = {
            **common,
            "sanskritText": sanskrit_text,
            "romanTransliteration": roman_text,
            "hindiTranslation": hindi_text,
            "englishTranslation": english_translation,
            "explanation": explanation,
            "practiceInstruction": entry_metadata["practiceInstruction"],
            "audioUrl": None,
            "durationSeconds": 0,
        }
    elif content_type == "bhajan":
        fields = {
            **common,
            "lyrics": text,
            "romanTransliteration": (
                roman_text
                or join_lines(
                    buckets["roman_hindi"] + buckets["roman_sanskrit"],
                )
            ),
            "hindiMeaning": hindi_text,
            "meaning": join_lines(
                [
                    value
                    for value in [english_translation, explanation]
                    if value
                ],
            ),
            "audioUrl": None,
            "durationSeconds": 0,
        }
    elif content_type == "festival":
        date_match = re.search(
            r"\b\d{4}-\d{2}-\d{2}\b|\b\d{1,2}[/-]\d{1,2}[/-]\d{2,4}\b",
            text,
        )

        fields = {
            **common,
            "date": date_match.group(0) if date_match else "",
            "description": text,
            "preparationNotes": "",
        }
    elif content_type == "instruction":
        fields = {
            **common,
            "text": text,
            "description": text,
            "order": 0,
        }
    elif content_type == "prayerset":
        fields = {
            **common,
            "description": text,
            "items": [],
        }
    elif content_type == "mantragroup":
        fields = {
            **common,
            "description": text,
            "mantraIds": [],
        }
    else:
        fields = {
            **common,
            "description": text,
        }

    return fields, language_data


def collection_for(content_type: str) -> str:
    return {
        "mantra": "mantras",
        "bhajan": "bhajans",
        "festival": "festivals",
        "instruction": "instructions",
        "prayerset": "prayer_sets",
        "mantragroup": "mantra_groups",
    }.get(content_type, "import_candidates")


MAX_DUPLICATE_SCAN_DOCUMENTS = 1500
NEAR_DUPLICATE_SIMILARITY = 0.96


def normalise_duplicate_value(value: Any) -> str:
    """Normalise punctuation, spacing, and Unicode without losing scripts."""
    if not isinstance(value, str):
        return ""

    normalised = unicodedata.normalize("NFKC", value).casefold()
    return "".join(
        character
        for character in normalised
        if unicodedata.category(character)[0] in {"L", "N", "M"}
    )


def duplicate_text_values(fields: dict[str, Any]) -> list[str]:
    """Return the learner-facing text that identifies one content record."""
    values: list[str] = []

    for key in ["sanskritText", "romanTransliteration", "lyrics", "text"]:
        value = normalise_duplicate_value(fields.get(key))

        # Very short phrases such as "Om" are too common to identify a record.
        if len(value) >= 12 and value not in values:
            values.append(value)

    return values


def duplicate_title_value(fields: dict[str, Any]) -> str:
    return normalise_duplicate_value(fields.get("title"))


def duplicate_record(
    *,
    document_id: str | None,
    candidate_id: str | None,
    reason: str,
    severity: str,
    similarity: float = 1.0,
    matched_title: str = "",
) -> dict[str, Any]:
    """Describe a duplicate for the admin review screen without hiding it."""
    return {
        "documentId": document_id,
        "candidateId": candidate_id,
        "reason": reason,
        "severity": severity,
        "similarity": round(similarity, 4),
        "matchedTitle": matched_title,
    }


def cached_collection_records(
    collection_path: str,
    cache: dict[str, list[dict[str, Any]]],
) -> list[dict[str, Any]]:
    """Load each collection once per import instead of once per PDF row."""
    if collection_path in cache:
        return cache[collection_path]

    records: list[dict[str, Any]] = []
    snapshots = db.collection(collection_path).limit(
        MAX_DUPLICATE_SCAN_DOCUMENTS,
    ).stream()

    for snapshot in snapshots:
        data = snapshot.to_dict() or {}
        records.append(
            {
                "documentId": snapshot.id,
                "title": data.get("title", ""),
                "titleValue": duplicate_title_value(data),
                "textValues": duplicate_text_values(data),
            }
        )

    cache[collection_path] = records
    return records


def find_duplicate(
    collection_path: str,
    document_id: str,
    fields: dict[str, Any],
    cache: dict[str, list[dict[str, Any]]],
) -> dict[str, Any] | None:
    """Find exact and near duplicates, even when titles have changed."""
    collection = db.collection(collection_path)
    candidate_title = duplicate_title_value(fields)
    candidate_texts = duplicate_text_values(fields)

    # A generated id collision is not automatically proof of duplicate text.
    # It can happen when two different prayers share a common printed title.
    id_snapshot = collection.document(document_id).get()
    if id_snapshot.exists:
        existing_data = id_snapshot.to_dict() or {}
        existing_texts = duplicate_text_values(existing_data)

        if set(candidate_texts).intersection(existing_texts):
            return duplicate_record(
                document_id=document_id,
                candidate_id=None,
                reason="Same content is already stored under this document id",
                severity="exact",
                matched_title=str(existing_data.get("title", "")),
            )

        return duplicate_record(
            document_id=document_id,
            candidate_id=None,
            reason="The suggested document id is already used by a different record",
            severity="possible",
            matched_title=str(existing_data.get("title", "")),
        )

    nearest_match: dict[str, Any] | None = None

    for existing in cached_collection_records(collection_path, cache):
        existing_texts = existing["textValues"]

        if set(candidate_texts).intersection(existing_texts):
            return duplicate_record(
                document_id=existing["documentId"],
                candidate_id=None,
                reason="Same Sanskrit, Roman, lyrics, or instruction text already exists",
                severity="exact",
                matched_title=str(existing["title"]),
            )

        for candidate_text in candidate_texts:
            for existing_text in existing_texts:
                if min(len(candidate_text), len(existing_text)) < 80:
                    continue

                similarity = SequenceMatcher(
                    None,
                    candidate_text,
                    existing_text,
                ).ratio()

                if similarity >= NEAR_DUPLICATE_SIMILARITY:
                    return duplicate_record(
                        document_id=existing["documentId"],
                        candidate_id=None,
                        reason="Text is almost identical to an existing record",
                        severity="possible",
                        similarity=similarity,
                        matched_title=str(existing["title"]),
                    )

        if candidate_title and candidate_title == existing["titleValue"]:
            nearest_match = duplicate_record(
                document_id=existing["documentId"],
                candidate_id=None,
                reason="Same normalised title found; compare the text before saving",
                severity="possible",
                matched_title=str(existing["title"]),
            )

    return nearest_match


def import_duplicate_key(
    collection_path: str,
    fields: dict[str, Any],
) -> tuple[str, str] | None:
    """Return a deterministic key for repeated rows inside one uploaded file."""
    text_values = duplicate_text_values(fields)

    if text_values:
        return ("content", f"{collection_path}:{text_values[0]}")

    title_value = duplicate_title_value(fields)
    if title_value:
        return ("title", f"{collection_path}:{title_value}")

    return None


@app.get("/health")
def health() -> dict[str, Any]:
    return {
        "status": "healthy",
        "models": {
            "contentRouter": "vedic-content-router-v1-local",
            "languageProfile": "language-profile-v1-local",
            "sourceRetriever": "vedic-source-retriever-v1-local",
        },
        "contentLabels": [
            str(label) for label in content_router.classes_
        ],
        "languageLabels": [
            str(label) for label in language_profile_model.classes_
        ],
        "indexedSources": len(
            {item["source"] for item in source_items}
        ),
        "importWorker": {
            "mode": "cloud-tasks-page-batches-v1",
            "pageBatchSize": PDF_WORKER_PAGE_BATCH,
            "configured": bool(SERVICE_URL and TASK_SERVICE_ACCOUNT),
        },
    }


def model_versions() -> dict[str, str]:
    return {
        "contentRouter": "vedic-content-router-v1-local",
        "languageProfile": "language-profile-v1-local",
        "sourceRetriever": "vedic-source-retriever-v1-local",
    }


def task_queue_parent(client: tasks_v2.CloudTasksClient) -> str:
    return client.queue_path(PROJECT_ID, TASKS_LOCATION, TASKS_QUEUE)


def enqueue_worker_task(
    job_id: str,
    kind: str,
    start_page: int | None = None,
    end_page: int | None = None,
) -> None:
    """Schedule one authenticated, retryable Cloud Tasks worker request."""
    require_tasks_configuration()

    payload: dict[str, Any] = {"jobId": job_id, "kind": kind}

    if start_page is not None:
        payload["startPage"] = start_page

    if end_page is not None:
        payload["endPage"] = end_page

    client = tasks_v2.CloudTasksClient()
    task = tasks_v2.Task(
        http_request=tasks_v2.HttpRequest(
            http_method=tasks_v2.HttpMethod.POST,
            url=f"{SERVICE_URL}/v1/imports/process",
            headers={"Content-Type": "application/json"},
            body=json.dumps(payload).encode("utf-8"),
            oidc_token=tasks_v2.OidcToken(
                service_account_email=TASK_SERVICE_ACCOUNT,
                audience=SERVICE_URL,
            ),
        ),
    )

    client.create_task(parent=task_queue_parent(client), task=task)


def candidate_payload(
    section: ImportSection,
    position: int,
    source_label: str,
    duplicate_cache: dict[str, list[dict[str, Any]]],
) -> dict[str, Any]:
    """Turn one extracted section into an admin-review candidate."""
    section_text = section.text

    # Explicit admin labels are deterministic. Named group members are
    # always Mantras; other labelled records use their structured fields.
    structured_type = structured_content_type(
        section_text
    )

    if section.group_draft is not None:
        content_type, confidence, type_method = (
            "mantra",
            1.0,
            "structured_group_member",
        )
    elif structured_type is not None:
        content_type, confidence, type_method = (
            structured_type,
            1.0,
            "structured_admin_labels",
        )
    else:
        content_type, confidence, type_method = detect_type(
            section_text
        )

    source_evidence = explicit_or_retrieved_source_evidence(
        section_text
    )
    fields, language_data = extract_fields(
        text=section_text,
        content_type=content_type,
        source_label=source_label,
        source_evidence=source_evidence,
    )

    # An unheaded mantra still needs a stable Firestore id, without inventing
    # a title that was not present in the source book.
    document_id = slugify(fields["title"] or section_text)
    collection_path = collection_for(content_type)

    return {
        "position": position,
        "status": "pending_review",
        "rawText": section_text,
        "detectedType": content_type,
        "confidence": confidence,
        "contentTypeMethod": type_method,
        "fields": fields,
        "collectionPath": collection_path,
        "suggestedDocumentId": document_id,
        "duplicate": find_duplicate(
            collection_path,
            document_id,
            fields,
            duplicate_cache,
        ),
        "sourceEvidence": source_evidence,
        "languageProfile": language_data["summary"],
        "groupDraft": section.group_draft,
        "requiresAdminReview": True,
    }


def write_review_candidates(
    job_reference: Any,
    sections: list[ImportSection],
    source_label: str,
) -> int:
    """Write deterministic candidate ids in batches below Firestore's limit."""
    if not sections:
        raise HTTPException(
            status_code=400,
            detail="No reviewable sections were found in this import.",
        )

    duplicate_cache: dict[str, list[dict[str, Any]]] = {}
    seen_import_rows: dict[str, dict[str, str]] = {}
    batch = db.batch()
    writes_in_batch = 0

    for position, section in enumerate(sections):
        candidate_reference = job_reference.collection("candidates").document(
            f"candidate-{position:04d}",
        )
        payload = candidate_payload(
            section,
            position,
            source_label,
            duplicate_cache,
        )
        duplicate_key = import_duplicate_key(
            payload["collectionPath"],
            payload["fields"],
        )

        if duplicate_key is not None:
            key_kind, key_value = duplicate_key
            earlier_row = seen_import_rows.get(key_value)

            if earlier_row is not None and payload["duplicate"] is None:
                payload["duplicate"] = duplicate_record(
                    document_id=None,
                    candidate_id=earlier_row["candidateId"],
                    reason=(
                        "Same content appears earlier in this import"
                        if key_kind == "content"
                        else "Same title appears earlier in this import"
                    ),
                    severity="exact" if key_kind == "content" else "possible",
                    matched_title=earlier_row["title"],
                )
            else:
                seen_import_rows[key_value] = {
                    "candidateId": candidate_reference.id,
                    "title": str(payload["fields"].get("title", "")),
                }

        batch.set(candidate_reference, payload)
        writes_in_batch += 1

        if writes_in_batch >= 400:
            batch.commit()
            batch = db.batch()
            writes_in_batch = 0

    if writes_in_batch:
        batch.commit()

    return len(sections)


def finish_job_from_text(
    job_reference: Any,
    text: str,
    source_label: str,
) -> int:
    if len(text.strip()) < 40:
        raise HTTPException(
            status_code=400,
            detail="No readable text was found in this import.",
        )

    candidate_count = write_review_candidates(
        job_reference,
        build_import_sections(text),
        source_label,
    )
    job_reference.set(
        {
            "status": "ready_for_review",
            "candidateCount": candidate_count,
            "progressMessage": "Review candidates are ready.",
            "completedAt": firestore.SERVER_TIMESTAMP,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )
    return candidate_count


def complete_pdf_chunk(
    job_reference: Any,
    chunk_reference: Any,
    page_count: int,
    digital_pages: int,
    ocr_pages: int,
) -> bool:
    """Count a chunk exactly once, even if Cloud Tasks retries it."""
    transaction = db.transaction()

    @firestore.transactional
    def update_progress(transaction: Any) -> bool:
        chunk_snapshot = chunk_reference.get(transaction=transaction)
        chunk_data = chunk_snapshot.to_dict() or {}

        if chunk_data.get("status") == "completed":
            return False

        transaction.set(
            chunk_reference,
            {
                "status": "completed",
                "completedAt": firestore.SERVER_TIMESTAMP,
                "digitalPages": digital_pages,
                "ocrPages": ocr_pages,
            },
            merge=True,
        )
        transaction.set(
            job_reference,
            {
                "status": "extracting_pages",
                "processedPages": firestore.Increment(page_count),
                "completedBatches": firestore.Increment(1),
                "digitalPages": firestore.Increment(digital_pages),
                "ocrPages": firestore.Increment(ocr_pages),
                "progressMessage": "Reading and classifying PDF pages...",
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            merge=True,
        )
        return True

    return update_progress(transaction)


def queue_finalisation_if_ready(job_reference: Any) -> None:
    """Queue the one final text-joining pass after every page batch finishes."""
    transaction = db.transaction()

    @firestore.transactional
    def reserve_finalisation(transaction: Any) -> bool:
        job_snapshot = job_reference.get(transaction=transaction)
        job = job_snapshot.to_dict() or {}

        if (
            job.get("finalisationQueued") is True
            or job.get("status") in {"failed", "ready_for_review"}
            or (job.get("completedBatches") or 0) < (job.get("totalBatches") or 0)
        ):
            return False

        transaction.set(
            job_reference,
            {
                "status": "finalising",
                "finalisationQueued": True,
                "progressMessage": "Joining pages and preparing review candidates...",
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            merge=True,
        )
        return True

    if reserve_finalisation(transaction):
        try:
            enqueue_worker_task(job_reference.id, "finalise_pdf")
        except Exception:
            job_reference.set(
                {"finalisationQueued": False},
                merge=True,
            )
            raise


def process_pdf_page_batch(
    job_reference: Any,
    job: dict[str, Any],
    start_page: int,
    end_page: int,
) -> None:
    """Extract a tiny range so long PDFs survive normal Cloud Run limits."""
    total_pages = int(job.get("totalPages") or 0)

    if start_page < 1 or end_page < start_page or end_page > total_pages:
        raise HTTPException(status_code=400, detail="Invalid queued PDF page range")

    chunk_reference = job_reference.collection("chunks").document(
        f"pages-{start_page:04d}-{end_page:04d}",
    )
    chunk_data = chunk_reference.get().to_dict() or {}

    if chunk_data.get("status") == "completed":
        return

    chunk_reference.set(
        {
            "status": "processing",
            "startedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )
    job_reference.set(
        {
            "status": "extracting_pages",
            "progressMessage": f"Reading pages {start_page}-{end_page} of {total_pages}...",
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )

    data = load_storage_bytes(
        uid=str(job["createdBy"]),
        storage_path=str(job["storagePath"]),
    )
    reader = open_pdf_reader(data)

    if end_page > len(reader.pages):
        raise HTTPException(status_code=400, detail="PDF changed after import began")

    batch = db.batch()
    digital_pages = 0
    ocr_pages = 0

    for page_number in range(start_page, end_page + 1):
        page_text, extraction_method = extract_pdf_page_text(
            data,
            reader,
            page_number,
        )

        if extraction_method == "ocr":
            ocr_pages += 1
        else:
            digital_pages += 1

        batch.set(
            job_reference.collection("pages").document(f"page-{page_number:04d}"),
            {
                "pageNumber": page_number,
                "text": page_text,
                "extractionMethod": extraction_method,
                "createdAt": firestore.SERVER_TIMESTAMP,
            },
        )

    batch.commit()

    if complete_pdf_chunk(
        job_reference,
        chunk_reference,
        end_page - start_page + 1,
        digital_pages,
        ocr_pages,
    ):
        queue_finalisation_if_ready(job_reference)


def finalise_pdf_job(
    job_reference: Any,
    job: dict[str, Any],
) -> int:
    """Keep page text private, then build review rows from the full book order."""
    total_pages = int(job.get("totalPages") or 0)
    processed_pages = int(job.get("processedPages") or 0)

    if processed_pages < total_pages:
        raise HTTPException(
            status_code=409,
            detail="PDF pages are still being extracted",
        )

    page_documents = list(
        job_reference.collection("pages").order_by("pageNumber").stream(),
    )
    text = "\n\n".join(
        (document.to_dict() or {}).get("text", "").strip()
        for document in page_documents
        if (document.to_dict() or {}).get("text", "").strip()
    )

    return finish_job_from_text(
        job_reference,
        text,
        str(job.get("sourceLabel") or "Admin import"),
    )


def process_non_pdf_job(
    job_reference: Any,
    job: dict[str, Any],
) -> int:
    if job.get("inputKind") == "text":
        text = str(job.get("inputText") or "")
    else:
        data = load_storage_bytes(
            uid=str(job["createdBy"]),
            storage_path=str(job["storagePath"]),
        )
        text = extract_uploaded_text(data, str(job.get("fileName") or ""))

    return finish_job_from_text(
        job_reference,
        text,
        str(job.get("sourceLabel") or "Admin import"),
    )


def mark_job_failed(
    job_reference: Any,
    message: str,
) -> None:
    job_reference.set(
        {
            "status": "failed",
            "error": message[:1000],
            "completedAt": firestore.SERVER_TIMESTAMP,
            "updatedAt": firestore.SERVER_TIMESTAMP,
        },
        merge=True,
    )


@app.post("/v1/imports/analyse")
def analyse_import(
    request: AnalyseRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    """Create a job quickly; Cloud Tasks performs the expensive work later."""
    uid = require_admin(authorization)
    require_tasks_configuration()
    text = (request.text or "").strip()
    storage_path = (request.storagePath or "").strip()

    if bool(text) == bool(storage_path):
        raise HTTPException(
            status_code=400,
            detail="Send exactly one of text or storagePath.",
        )

    job_reference = db.collection("import_jobs").document()
    source_label = request.sourceLabel or request.fileName or "Admin import"
    file_name = request.fileName or ""

    job_reference.set(
        {
            "status": "queued",
            "createdBy": uid,
            "createdAt": firestore.SERVER_TIMESTAMP,
            "sourceLabel": source_label,
            "storagePath": storage_path or None,
            "fileName": file_name or None,
            "candidateCount": 0,
            "processedPages": 0,
            "totalPages": 0,
            "digitalPages": 0,
            "ocrPages": 0,
            "completedBatches": 0,
            "totalBatches": 0,
            "progressMessage": "Import queued. The model will begin shortly.",
            "modelVersions": model_versions(),
        }
    )

    try:
        if text:
            if len(text.encode("utf-8")) > MAX_PASTED_TEXT_BYTES:
                raise HTTPException(
                    status_code=400,
                    detail="Pasted text is too large. Upload it as a text file instead.",
                )

            job_reference.set(
                {
                    "inputKind": "text",
                    "inputText": text,
                    "progressMessage": "Queued pasted content for analysis...",
                },
                merge=True,
            )
            enqueue_worker_task(job_reference.id, "document")
        else:
            data = load_storage_bytes(uid, storage_path)
            extension = Path(file_name or storage_path).suffix.lower()

            if extension != ".pdf":
                job_reference.set(
                    {
                        "inputKind": "document",
                        "progressMessage": "Queued uploaded document for analysis...",
                    },
                    merge=True,
                )
                enqueue_worker_task(job_reference.id, "document")
            else:
                reader = open_pdf_reader(data)
                source_page_count = len(reader.pages)
                total_pages = min(source_page_count, MAX_PDF_PAGES)

                if total_pages < 1:
                    raise HTTPException(
                        status_code=400,
                        detail="This PDF does not contain any pages.",
                    )

                page_ranges = [
                    (start_page, min(start_page + PDF_WORKER_PAGE_BATCH - 1, total_pages))
                    for start_page in range(1, total_pages + 1, PDF_WORKER_PAGE_BATCH)
                ]
                chunk_batch = db.batch()

                for start_page, end_page in page_ranges:
                    chunk_batch.set(
                        job_reference.collection("chunks").document(
                            f"pages-{start_page:04d}-{end_page:04d}",
                        ),
                        {
                            "status": "queued",
                            "startPage": start_page,
                            "endPage": end_page,
                        },
                    )

                chunk_batch.commit()
                job_reference.set(
                    {
                        "inputKind": "pdf",
                        "totalPages": total_pages,
                        "sourcePageCount": source_page_count,
                        "pageLimitApplied": source_page_count > total_pages,
                        "totalBatches": len(page_ranges),
                        "progressMessage": f"Queued {total_pages} PDF pages for reading...",
                    },
                    merge=True,
                )

                for start_page, end_page in page_ranges:
                    enqueue_worker_task(
                        job_reference.id,
                        "pdf_pages",
                        start_page,
                        end_page,
                    )

        return {
            "jobId": job_reference.id,
            "status": "queued",
        }

    except HTTPException as error:
        mark_job_failed(job_reference, error.detail)
        raise
    except Exception as error:
        mark_job_failed(job_reference, str(error))
        raise HTTPException(
            status_code=500,
            detail="Could not queue the import",
        ) from error


@app.post("/v1/imports/process")
def process_import(
    request: ImportWorkerRequest,
    authorization: str | None = Header(default=None),
) -> dict[str, Any]:
    """Cloud Tasks worker endpoint. It is not callable by Flutter clients."""
    require_worker(authorization)
    job_reference = db.collection("import_jobs").document(request.jobId)
    job_snapshot = job_reference.get()

    if not job_snapshot.exists:
        raise HTTPException(status_code=404, detail="Import job was not found")

    job = job_snapshot.to_dict() or {}

    if job.get("status") in {"failed", "ready_for_review"}:
        return {"status": str(job.get("status"))}

    try:
        if request.kind == "pdf_pages":
            if request.startPage is None or request.endPage is None:
                raise HTTPException(
                    status_code=400,
                    detail="PDF worker request is missing its page range",
                )
            process_pdf_page_batch(
                job_reference,
                job,
                request.startPage,
                request.endPage,
            )
            return {"status": "page_batch_complete"}

        if request.kind == "finalise_pdf":
            candidate_count = finalise_pdf_job(job_reference, job)
            return {
                "status": "ready_for_review",
                "candidateCount": candidate_count,
            }

        if request.kind == "document":
            candidate_count = process_non_pdf_job(job_reference, job)
            return {
                "status": "ready_for_review",
                "candidateCount": candidate_count,
            }

        raise HTTPException(status_code=400, detail="Unknown import worker task")

    except HTTPException as error:
        # Invalid files do not improve with a retry. Show the admin the real
        # reason instead of leaving the job in an endless queued state.
        if error.status_code < 500:
            mark_job_failed(job_reference, str(error.detail))
            return {"status": "failed", "error": str(error.detail)}
        raise
    except Exception as error:
        # A 500 response tells Cloud Tasks to retry transient storage, OCR, or
        # networking failures. The visible job remains resumable in Firestore.
        job_reference.set(
            {
                "status": "retrying",
                "lastError": str(error)[:1000],
                "updatedAt": firestore.SERVER_TIMESTAMP,
            },
            merge=True,
        )
        raise HTTPException(
            status_code=500,
            detail="Import worker will retry",
        ) from error
