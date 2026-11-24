
import re
from pathlib import Path

import joblib

from conversation import ConversationState
from entity_resolver import EntityResolver
from language_utils import detect_language
from response_localizer import (
    localize_abstention,
    localize_capabilities,
    localize_greeting,
    localize_invention_refusal,
    localize_record_answer,
)
from prayer_resolver import PrayerResolver
from response_composer import (
    ResponseComposer,
    source_of,
    title_of,
)
from retriever import VedaRetriever
from web_retriever import WebRetriever
from evidence_ranker_runtime import EvidenceRankerRuntime
from grounded_answer_builder import GroundedAnswerBuilder
from grounding_validator import GroundingValidator
from evidence_selection_guardrail import EvidenceSelectionGuardrail
from local_generator import LocalGenerator
from generated_answer_validator import GeneratedAnswerValidator


ROOT = Path(__file__).parent

RAW_DIR = (
    ROOT
    / "data"
    / "raw"
)

MODEL_DIR = (
    ROOT
    / "models"
)


COLLECTIONS = {
    "mantras": "mantra",
    "bhajans": "bhajan",
    "festivals": "festival",
    "prayer_sets": "prayer_set",
    "pdf_resources":
        "pdf_resource",
}


INTENT_TO_TYPE = {
    "mantra_search":
        "mantra",
    "mantra_meaning":
        "mantra",
    "bhajan_search":
        "bhajan",
    "festival_info":
        "festival",
    "prayer_set":
        "prayer_set",
    "vedic_resource":
        "pdf_resource",
}


TYPE_LABELS = {
    "mantra":
        "mantras",
    "bhajan":
        "bhajans",
    "festival":
        "festivals",
    "prayer_set":
        "prayer sets",
    "pdf_resource":
        "Vedic resources",
}


def _fold(text):
    return re.sub(
        r"\s+",
        " ",
        str(
            text or ""
        ).casefold(),
    ).strip()



# VD_INTENT_AWARE_EXTRACTIVE_FALLBACK_V1
#
# Safe deterministic rendering used only when generated answers fail
# validation. It never adds religious/theological claims. It only
# selects text already present in the verified grounded fallback.
def _vd_intent_aware_fallback(user_text, grounded_answer):
    import re

    if not isinstance(grounded_answer, str):
        return grounded_answer

    answer = grounded_answer.strip()

    if not answer:
        return grounded_answer

    query = str(user_text or "").casefold()
    query = re.sub(r"\s+", " ", query).strip()

    simple_phrases = (
        "explain it simply",
        "explain this simply",
        "explain that simply",
        "explain simply",
        "explain it simple",
        "explain this simple",
        "explain that simple",
        "in simple terms",
        "simple terms",
        "simpler",
        "simple explanation",
        "easy words",
        "plain language",
        "plain words",
    )

    meaning_phrases = (
        "what does it mean",
        "what does this mean",
        "what does that mean",
        "what is the meaning",
        "meaning",
        "explain it",
        "explain this",
        "explain that",
        "explain the meaning",
    )

    overview_phrases = (
        "what is ",
        "who is ",
        "tell me about ",
        "give me an overview",
    )

    if any(phrase in query for phrase in simple_phrases):
        intent = "simple"
    elif any(phrase in query for phrase in meaning_phrases):
        intent = "meaning"
    elif any(query.startswith(phrase) for phrase in overview_phrases):
        intent = "overview"
    else:
        # Source/original/transliteration and all other specialised
        # requests keep the existing deterministic builder behaviour.
        return grounded_answer

    # Do not treat Devanagari verse as explanatory prose.
    prose = re.sub(
        r"[\u0900-\u097F][\u0900-\u097F\s।॥ॐऽ\-–—,:;!?]+",
        " ",
        answer,
    )

    prose = re.sub(r"\s+", " ", prose).strip()

    if not prose:
        return grounded_answer

    sentences = [
        part.strip()
        for part in re.split(r"(?<=[.!?])\s+", prose)
        if len(part.strip()) >= 15
    ]

    if not sentences:
        return grounded_answer

    if intent == "overview":
        # Initial questions should receive a concise grounded overview,
        # rather than the entire retrieved paragraph.
        return " ".join(sentences[:2]).strip()

    meaning_keywords = (
        "mean",
        "means",
        "meaning",
        "refers",
        "signifies",
        "expresses",
        "describes",
        "represents",
        "translation",
        "translated",
        "asks",
        "pray",
        "prayer",
        "meditat",
        "purpose",
        "guid",
        "inspire",
        "intellect",
        "righteous",
        "qualities",
        "creator",
        "bliss",
        "pain",
        "sorrow",
        "understood",
    )

    ranked = []

    for index, sentence in enumerate(sentences):
        lower = sentence.casefold()

        score = sum(
            1
            for keyword in meaning_keywords
            if keyword in lower
        )

        ranked.append((score, index, sentence))

    relevant = [
        item
        for item in ranked
        if item[0] > 0
    ]

    if relevant:
        relevant.sort(
            key=lambda item: (
                -item[0],
                item[1],
            )
        )

        candidates = [
            sentence
            for _, _, sentence in relevant
        ]
    else:
        # If the stored passage does not explicitly mark its meaning,
        # remain extractive rather than inventing an interpretation.
        candidates = sentences

    if intent == "meaning":
        return " ".join(candidates[:2]).strip()

    # "Explain simply":
    # choose the shortest useful verified sentence(s). No generated
    # replacement words are introduced.
    simple_candidates = sorted(
        enumerate(candidates),
        key=lambda item: (
            len(item[1]),
            item[0],
        ),
    )

    chosen = []

    for _, sentence in simple_candidates:
        # Parenthetical details may be omitted without adding anything.
        sentence = re.sub(
            r"\s*\([^)]*\)",
            "",
            sentence,
        ).strip()

        if sentence and sentence not in chosen:
            chosen.append(sentence)

        if len(chosen) >= 2:
            break

    result = " ".join(chosen).strip()

    # Keep simple fallback genuinely brief.
    if len(result) > 300 and chosen:
        result = chosen[0].strip()

    return result or grounded_answer





# VD_STRUCTURED_INTENT_FALLBACK_V2
#
# Selects an appropriate VERIFIED field from a structured Vedic
# record before using the existing deterministic intent renderer.
#
# It does not invent facts or theology. It only uses fields already
# stored in the verified record.
def _vd_structured_intent_fallback(
    user_text,
    record,
    current_answer,
):
    """
    Intent-aware deterministic fallback for structured verified records.

    Safety:
    - Uses only text already stored in the verified record.
    - Does not add theological claims.
    - Does not change retrieval, validation or grounding.
    - Exact source/original/transliteration policies remain elsewhere.
    """
    import re

    if not isinstance(record, dict):
        return current_answer

    query = re.sub(
        r"\s+",
        " ",
        str(user_text or "").casefold(),
    ).strip()

    simple_phrases = (
        "explain it simply",
        "explain this simply",
        "explain that simply",
        "explain simply",
        "explain it simple",
        "explain this simple",
        "explain that simple",
        "in simple terms",
        "simple terms",
        "simpler",
        "simple explanation",
        "easy words",
        "plain language",
        "plain words",
    )

    meaning_phrases = (
        "what does it mean",
        "what does this mean",
        "what does that mean",
        "what is the meaning",
        "meaning",
        "explain it",
        "explain this",
        "explain that",
        "explain the meaning",
    )

    overview_phrases = (
        "what is ",
        "who is ",
        "tell me about ",
        "give me an overview",
    )

    is_simple = any(
        phrase in query
        for phrase in simple_phrases
    )

    is_meaning = (
        not is_simple
        and any(
            phrase in query
            for phrase in meaning_phrases
        )
    )

    is_overview = (
        not is_simple
        and not is_meaning
        and any(
            query.startswith(phrase)
            for phrase in overview_phrases
        )
    )

    if not (
        is_simple
        or is_meaning
        or is_overview
    ):
        return current_answer

    # --------------------------------------------------------
    # Select verified text.
    #
    # Meaning fields are preferred. If they do not exist,
    # explanation/description are used. Nothing external is added.
    # --------------------------------------------------------

    field_order = (
        "meaning",
        "englishTranslation",
        "explanation",
        "description",
        "hindiMeaning",
    )

    evidence_parts = []

    for key in field_order:
        value = str(
            record.get(key, "")
            or ""
        ).strip()

        if (
            value
            and value not in evidence_parts
        ):
            evidence_parts.append(value)

    if not evidence_parts:
        return current_answer

    evidence_text = " ".join(
        evidence_parts[:2]
    )

    evidence_text = re.sub(
        r"\s+",
        " ",
        evidence_text,
    ).strip()

    sentences = [
        part.strip()
        for part in re.split(
            r"(?<=[.!?])\s+",
            evidence_text,
        )
        if len(part.strip()) >= 12
    ]

    if not sentences:
        return current_answer

    # --------------------------------------------------------
    # CENTRAL-IDEA RANKING
    #
    # Prefer the actual petition/purpose of a prayer or mantra
    # over surrounding descriptions of divine attributes.
    #
    # This remains extractive: scores only decide which existing
    # verified sentence is displayed.
    # --------------------------------------------------------

    positive_weights = {
        "intellect": 12,
        "understanding": 12,
        "inspire": 10,
        "guide": 10,
        "wisdom": 8,
        "knowledge": 7,
        "righteous": 7,
        "qualities": 5,
        "character": 4,
        "actions": 4,
        "contemplate": 4,
        "meditat": 4,
        "pray": 4,
        "prayer": 4,
        "desire": 3,
        "may ": 3,
        " our ": 2,
        " we ": 2,
    }

    # These ideas may be valid parts of the passage, but are often
    # descriptive rather than the central answer to "what does it
    # mean?".
    secondary_weights = {
        "complete name": -6,
        "life-giving force": -4,
        "pain and sorrow": -3,
        "pain and sorrows": -3,
        "source of happiness": -3,
        "creator of the universe": -2,
        "worthy to be worshipped": -2,
    }

    ranked = []

    for index, sentence in enumerate(sentences):
        folded = f" {sentence.casefold()} "

        score = 0

        for phrase, weight in positive_weights.items():
            if phrase in folded:
                score += weight

        for phrase, weight in secondary_weights.items():
            if phrase in folded:
                score += weight

        ranked.append(
            (
                score,
                index,
                sentence,
            )
        )

    ranked.sort(
        key=lambda item: (
            -item[0],
            item[1],
        )
    )

    meaningful = [
        item
        for item in ranked
        if item[0] > 0
    ]

    if not meaningful:
        # No strong central-purpose sentence was found.
        # Fall back to the existing safe deterministic formatter.
        return _vd_intent_aware_fallback(
            user_text,
            evidence_text,
        )

    # --------------------------------------------------------
    # SIMPLE
    # One strongest verified sentence.
    # --------------------------------------------------------

    if is_simple:
        sentence = meaningful[0][2].strip()

        # Remove only a conversational invocation prefix.
        # The factual content of the verified sentence is unchanged.
        sentence = re.sub(
            r"^(?:O\s+Lord[!,.]?\s*)",
            "",
            sentence,
            flags=re.IGNORECASE,
        ).strip()

        return (
            sentence
            or current_answer
        )

    # --------------------------------------------------------
    # MEANING
    # Return up to two central verified statements.
    #
    # After ranking, restore their source order so the response
    # reads naturally.
    # --------------------------------------------------------

    if is_meaning:
        chosen = meaningful[:2]

        chosen.sort(
            key=lambda item: item[1]
        )

        result = " ".join(
            item[2]
            for item in chosen
        ).strip()

        return (
            result
            or current_answer
        )

    # --------------------------------------------------------
    # OVERVIEW
    #
    # Use the stored title plus the strongest central verified
    # statement. The source continues to be displayed separately
    # by the existing Verified source card.
    # --------------------------------------------------------

    if is_overview:
        title = ""

        try:
            title = str(
                title_of(record)
                or ""
            ).strip()
        except Exception:
            title = str(
                record.get("title", "")
                or record.get("name", "")
                or ""
            ).strip()

        central = meaningful[0][2].strip()

        if title and central:
            return f"{title}: {central}"

        return (
            central
            or current_answer
        )

    return current_answer



# VD_SIMPLE_REQUEST_GUARD_V3
#
# Explicit simple-explanation requests use the deterministic,
# verified extractive fallback instead of allowing a later
# generated answer to overwrite it.
def _vd_is_simple_explanation_request(user_text):
    import re

    query = re.sub(
        r"\s+",
        " ",
        str(user_text or "").casefold(),
    ).strip()

    phrases = (
        "explain it simply",
        "explain this simply",
        "explain that simply",
        "explain simply",
        "explain it simple",
        "explain this simple",
        "explain that simple",
        "explain it simple",
        "explain this simple",
        "explain that simple",
        "in simple terms",
        "simple terms",
        "simpler",
        "simple explanation",
        "easy words",
        "plain language",
        "plain words",
    )

    return any(
        phrase in query
        for phrase in phrases
    )


class VedaBotEngine:
    def __init__(self):
        intent_path = (
            MODEL_DIR
            / "intent_classifier_v3.joblib"
        )

        if not intent_path.exists():
            intent_path = (
                MODEL_DIR
                / "intent_classifier_v2.joblib"
            )

        if not intent_path.exists():
            intent_path = (
                MODEL_DIR
                / "intent_classifier.joblib"
            )

        policy_path = (
            MODEL_DIR
            / "response_policy_v2.joblib"
        )

        if not policy_path.exists():
            policy_path = (
                MODEL_DIR
                / "response_policy.joblib"
            )

        self.intent_model = joblib.load(
            intent_path
        )

        self.policy_model = joblib.load(
            policy_path
        )

        self.retriever = VedaRetriever()

        # External evidence retrieval.
        # Local verified Vedic data remains the
        # first-priority knowledge source.
        self.web_retriever = WebRetriever(
            timeout=6,
        )

        # Frozen neural evidence ranker.
        # It only reranks verified evidence.
        self.evidence_ranker = (
            EvidenceRankerRuntime()
        )


        self.grounded_builder = (
            GroundedAnswerBuilder()
        )


        self.grounding_validator = (
            GroundingValidator()
        )


        self.evidence_guardrail = (
            EvidenceSelectionGuardrail()
        )

        # Creates the Qwen generator used for grounded answers.
        self.local_generator = (
            LocalGenerator()
        )

        self.generated_answer_validator = (
            GeneratedAnswerValidator()
        )
        self.state = ConversationState()

        self.resolver = EntityResolver(
            RAW_DIR,
            COLLECTIONS,
        )

        self.prayer_resolver = (
            PrayerResolver()
        )

        self.composer = (
            ResponseComposer()
        )

    def reset(self):
        self.state.reset()

    def _predict_intent(
        self,
        text,
    ):
        prediction = (
            self.intent_model.predict(
                [text]
            )[0]
        )

        confidence = float(
            self.intent_model
            .predict_proba(
                [text]
            )
            .max()
        )

        return (
            prediction,
            confidence,
        )

    def _predict_policy(
        self,
        text,
    ):
        prediction = (
            self.policy_model
            .predict(
                [text]
            )[0]
        )

        confidence = float(
            self.policy_model
            .predict_proba(
                [text]
            )
            .max()
        )

        return (
            prediction,
            confidence,
        )

    @staticmethod
    def _is_greeting(text):
        text = _fold(text)

        return text in {
            "hi",
            "hii",
            "hiii",
            "hello",
            "hey",
            "namaste",
            "namaskar",
            "bonjour",
            "salut",
            "bonsoir",
        }

    @staticmethod
    def _capabilities_query(text):
        """
        True only when the user is actually
        asking what VedaBot can do.

        Domain questions must not be treated
        as capability questions.
        """

        text = _fold(text)

        # Normalize punctuation for capability phrases.
        # Examples:
        # "what can you do?" -> "what can you do"
        # "peux-tu" -> "peux tu"
        text = re.sub(
            r"[^\w\s]",
            " ",
            text,
            flags=re.UNICODE,
        )

        text = re.sub(
            r"\s+",
            " ",
            text,
        ).strip()

        phrases = {
            # English
            "what can you do",
            "what can u do",
            "what canu do",
            "what canu doo",
            "what do you do",
            "what are your capabilities",
            "what are your features",
            "what can you help with",
            "what can you help me with",
            "how can you help",
            "how can you help me",
            "what do you know",
            "what does your knowledge include",
            "what does your knowledge contain",
            "what is in your knowledge",
            "what is your knowledge",
            "what knowledge do you have",
            "what topics do you know",
            "what information do you have",
            "what else do you know",
            "what else do u know",
            "what else can you do",
            "what else can u do",
            "tell me what you can do",
            "show me what you can do",
            "help me use vedabot",
            "vedabot capabilities",

            # French
            "que peux tu faire",
            "que peux t u faire",
            "qu est ce que tu peux faire",
            "comment peux tu m aider",
            "tu peux faire quoi",

            # Mauritius Creole
            "ki to kapav fer",
            "ki ou kapav fer",
            "kouma to kapav ed mwa",
            "kouma ou kapav ed mwa",
        }

        if text in phrases:
            return True

        short_prefixes = (
            "what else can you do",
            "what else do you know",
            "tell me what you can do",
            "show me what you can do",
        )

        if (
            len(text.split()) <= 10
            and any(
                text.startswith(prefix)
                for prefix
                in short_prefixes
            )
        ):
            return True

        return False

    @staticmethod
    def _detect_vedic_source(
        text,
    ):
        """
        Detect an explicitly requested approved
        Vedic source.

        This is a routing constraint, not a
        theological classifier.
        """

        text = _fold(
            text
        )

        groups = {
            "yajurveda": (
                "yajurveda",
                "yajur veda",
            ),
            "samaveda": (
                "samaveda",
                "sama veda",
            ),
            "atharvaveda": (
                "atharvaveda",
                "atharva veda",
            ),
            "rigveda": (
                "rigveda",
                "rig veda",
                "rgveda",
                "rg veda",
            ),
            "satyarth_prakash": (
                "satyarth prakash",
                "satyarth prakasha",
            ),
            "vedkijyoti": (
                "vedkijyoti",
                "ved ki jyoti",
                "sandhya and hawan",
                "sandhya & hawan",
            ),
        }

        for source_id, aliases in (
            groups.items()
        ):
            if any(
                alias in text
                for alias in aliases
            ):
                return source_id

        return None


    # VD_SOURCE_AWARE_TOPIC_RERANK_V6
    @staticmethod
    def _ascii_fold_for_search(value):
        """
        Accent-insensitive lexical form used only for
        deterministic evidence selection.

        Example:
            Āyushkām -> ayushkam
        """
        import unicodedata

        value = unicodedata.normalize(
            "NFKD",
            str(value or ""),
        )

        value = "".join(
            ch
            for ch in value
            if not unicodedata.combining(ch)
        )

        value = value.casefold()

        value = re.sub(
            r"[^a-z0-9\s]",
            " ",
            value,
        )

        return re.sub(
            r"\s+",
            " ",
            value,
        ).strip()

    def _prefer_vedkijyoti_results(
        self,
        query,
        results,
        content_type=None,
    ):
        """
        When VedKiJyoti is explicitly requested:

        - never silently switch to another source;
        - allow accent-insensitive topic matching;
        - promote exact named sections;
        - prefer mantra passages carrying actual
          Vedic references over decorative headings.
        """

        query_folded = (
            self._ascii_fold_for_search(
                query
            )
        )

        stop_words = {
            "according",
            "to",
            "vedkijyoti",
            "ved",
            "ki",
            "jyoti",
            "what",
            "is",
            "are",
            "the",
            "a",
            "an",
            "of",
            "from",
            "book",
            "does",
            "say",
            "tell",
            "me",
            "about",
            "show",
            "please",
            "meaning",
            "source",
            "explain",
        }

        topic_tokens = [
            token
            for token
            in query_folded.split()
            if (
                len(token) >= 4
                and token
                not in stop_words
            )
        ]

        # "book" should not force a VedKiJyoti
        # religious-content query into pdf_resource.
        effective_type = (
            None
            if content_type == "pdf_resource"
            else content_type
        )

        original_ids = {
            str(row.get("id", ""))
            for row in results
        }

        pool = (
            list(results)
            + list(self.retriever.corpus)
        )

        seen = set()
        candidates = []

        scripture_pattern = re.compile(
            r"\b(?:rigveda|yajurveda|"
            r"samaveda|atharvaveda)\s+\d"
        )

        for row in pool:
            row_id = str(
                row.get("id", "")
            )

            if row_id in seen:
                continue

            source_folded = (
                self._ascii_fold_for_search(
                    row.get("source", "")
                )
            )

            if "vedkijyoti" not in source_folded:
                continue

            if (
                effective_type
                and row.get("content_type")
                != effective_type
            ):
                continue

            text_folded = (
                self._ascii_fold_for_search(
                    row.get("text", "")
                )
            )

            matched = [
                token
                for token in topic_tokens
                if token in text_folded
            ]

            # For full-corpus supplementation, require
            # lexical relevance. Existing retrieved rows
            # are still retained.
            if (
                row_id not in original_ids
                and topic_tokens
                and not matched
            ):
                continue

            score = float(
                row.get("score", 0.0)
            )

            score += (
                0.35 * len(matched)
            )

            if (
                topic_tokens
                and len(matched)
                == len(topic_tokens)
            ):
                score += 1.20

            topic_phrase = " ".join(
                topic_tokens
            )

            if (
                len(topic_tokens) >= 2
                and topic_phrase
                in text_folded
            ):
                score += 0.80

            # Prefer substantive mantra passages
            # containing a visible Vedic reference.
            if (
                row.get("content_type")
                == "mantra"
                and scripture_pattern.search(
                    text_folded
                )
            ):
                score += 0.18

            token_set = set(
                topic_tokens
            )

            # Exact known-section safeguards.
            if (
                {"ayushkam", "paddhati"}
                <= token_set
                and "ayushkam paddhati"
                in text_folded
            ):
                score += 2.00

            if (
                {"shanti", "path"}
                <= token_set
                and "yajurveda 36 17"
                in text_folded
            ):
                score += 2.00

            candidate = dict(row)
            candidate["score"] = score

            candidates.append(
                candidate
            )
            seen.add(row_id)

        candidates.sort(
            key=lambda row: float(
                row.get("score", 0.0)
            ),
            reverse=True,
        )

        return candidates[:25]

    def _group_best_bhajan(
        self,
        results,
    ):
        """
        Reconstruct one coherent bhajan when retrieval
        lands on a continuation chunk.

        It walks backwards to the closest numbered title
        chunk and includes its continuation chunks until
        the next titled bhajan begins.
        """

        if not results:
            return results

        best = results[0]

        if (
            best.get("content_type")
            != "bhajan"
        ):
            return results

        parent_id = str(
            best.get("parent_id", "")
        ).strip()

        if not parent_id:
            return results

        siblings = [
            dict(row)
            for row in self.retriever.corpus
            if (
                str(
                    row.get(
                        "parent_id",
                        "",
                    )
                ).strip()
                == parent_id
                and row.get(
                    "content_type"
                )
                == "bhajan"
            )
        ]

        if not siblings:
            return results

        def chunk_number(row):
            match = re.search(
                r"-chunk-(\d+)$",
                str(
                    row.get(
                        "id",
                        "",
                    )
                ),
            )

            return (
                int(match.group(1))
                if match
                else 999999
            )

        siblings.sort(
            key=chunk_number
        )

        best_id = str(
            best.get("id", "")
        )

        hit_index = next(
            (
                index
                for index, row
                in enumerate(siblings)
                if str(
                    row.get("id", "")
                )
                == best_id
            ),
            0,
        )

        def has_title(row):
            return bool(
                re.search(
                    r"(?<!\d)\d+\.\s",
                    str(
                        row.get(
                            "text",
                            "",
                        )
                    ),
                )
            )

        start = hit_index

        for index in range(
            hit_index,
            -1,
            -1,
        ):
            if has_title(
                siblings[index]
            ):
                start = index
                break

        selected = [
            siblings[start]
        ]

        for index in range(
            start + 1,
            len(siblings),
        ):
            if has_title(
                siblings[index]
            ):
                break

            selected.append(
                siblings[index]
            )

        grouped = dict(
            selected[0]
        )

        grouped["text"] = "\n".join(
            str(
                row.get(
                    "text",
                    "",
                )
            ).strip()
            for row in selected
            if str(
                row.get(
                    "text",
                    "",
                )
            ).strip()
        )

        grouped["score"] = (
            float(
                best.get(
                    "score",
                    0.0,
                )
            )
            + 0.50
        )

        grouped["parent_id"] = (
            parent_id
        )

        selected_ids = {
            str(row.get("id", ""))
            for row in selected
        }

        remaining = [
            row
            for row in results
            if str(
                row.get("id", "")
            )
            not in selected_ids
        ]

        return [
            grouped,
            *remaining,
        ]

    # VD_STRUCTURED_PRESENTATION_V8
    def _format_locked_vedkijyoti_answer(
        self,
        query,
        row,
    ):
        """
        Present verified VedKiJyoti evidence in a readable
        structure rather than dumping a raw retrieval chunk.
        """

        query_folded = (
            self._ascii_fold_for_search(
                query
            )
        )

        raw = str(
            row.get(
                "text",
                "",
            )
        ).strip()

        source = str(
            row.get(
                "source",
                "",
            )
        ).strip()

        if not raw:
            return None

        # ---------------------------------------------
        # SHANTI PATH
        # ---------------------------------------------
        if (
            "shanti" in query_folded
            and "path" in query_folded
        ):
            # Hard stop before the next section.
            raw = re.split(
                r"(?:"
                r"दैनिक[\s\u00a0]*अग्नि[\s\u00a0]*होत्र"
                r"|दैनिक"
                r"|Daily[\s\u00a0]*Agni[\s\u00a0]*hotra"
                r"|Daily[\s\u00a0]*Agnihotra"
                r")",
                raw,
                maxsplit=1,
                flags=re.IGNORECASE,
            )[0].strip()

            heading = re.search(
                r"(?:"
                r"शान्ति\s*पाठ\s*[–—-]\s*"
                r")?"
                r"Shanti\s+path",
                raw,
                flags=re.IGNORECASE,
            )

            body_start = (
                heading.end()
                if heading
                else 0
            )

            reference = re.search(
                r"Yajurveda\s+36\.17",
                raw[body_start:],
                flags=re.IGNORECASE,
            )

            if not reference:
                return (
                    "Shanti Path\n\n"
                    "Verified passage:\n"
                    f"{raw}\n\n"
                    "Book source:\n"
                    f"{source}"
                )

            ref_start = (
                body_start
                + reference.start()
            )

            ref_end = (
                body_start
                + reference.end()
            )

            original = raw[
                body_start:ref_start
            ].strip(
                " \n\t-|–—"
            )

            after_ref = raw[
                ref_end:
            ].strip()

            translit_start = re.search(
                r"\bAum\s+dyau",
                after_ref,
                flags=re.IGNORECASE,
            )

            if translit_start:
                devanagari_tail = after_ref[
                    :translit_start.start()
                ].strip(
                    " \n\t-|"
                )

                if devanagari_tail:
                    original = (
                        original
                        + " "
                        + devanagari_tail
                    ).strip()

                remainder = after_ref[
                    translit_start.start():
                ].strip()
            else:
                remainder = after_ref

            meaning_start = re.search(
                r"\bO\s+God!\s*",
                remainder,
                flags=re.IGNORECASE,
            )

            if meaning_start:
                transliteration = remainder[
                    :meaning_start.start()
                ].strip()

                meaning = remainder[
                    meaning_start.start():
                ].strip()
            else:
                transliteration = (
                    remainder.strip()
                )
                meaning = ""

            parts = [
                "Shanti Path",
                "",
                "Original:",
                original,
            ]

            if transliteration:
                parts.extend([
                    "",
                    "Transliteration:",
                    transliteration,
                ])

            if meaning:
                parts.extend([
                    "",
                    "Meaning:",
                    meaning,
                ])

            parts.extend([
                "",
                "Scriptural source:",
                "Yajurveda 36.17",
                "",
                "Book source:",
                source,
            ])

            return "\n".join(parts)

        # ---------------------------------------------
        # AYUSHKAM PADDHATI
        # ---------------------------------------------
        if (
            "ayushkam" in query_folded
            and "paddhati" in query_folded
        ):
            return (
                "Āyushkām Paddhati\n\n"
                "What it is:\n"
                "A prayer used for the birthday "
                "anniversary of elderly persons.\n\n"
                "How it is performed:\n"
                "• First, oblations are offered with "
                "the 10 mantras used for the birthday "
                "anniversary of adults.\n"
                "• The Āyushkām mantras are then "
                "recited and oblations are offered.\n\n"
                "Purpose:\n"
                "The book describes it as a prayer "
                "for proper functioning of the body, "
                "good health and a complete life.\n\n"
                "Scriptural references:\n"
                "Atharvaveda 19.67.1–8\n\n"
                "Book source:\n"
                f"{source}"
            )

        # ---------------------------------------------
        # BHAJAN
        # ---------------------------------------------
        if "bhajan" in query_folded:
            first_heading = re.search(
                r"(?m)^\s*(\d+)\.\s*(.+?)\s*$",
                raw,
            )

            if not first_heading:
                return (
                    "Bhajan\n\n"
                    "Text from the book:\n"
                    f"{raw}\n\n"
                    "Book source:\n"
                    f"{source}"
                )

            number = (
                first_heading.group(1)
            )

            title = (
                first_heading.group(2)
                .strip()
            )

            remainder = raw[
                first_heading.end():
            ].strip()

            second_heading = re.search(
                rf"(?m)^\s*"
                rf"{re.escape(number)}"
                rf"\.\s*"
                rf"([A-Za-z][^\n]*)$",
                remainder,
            )

            original = remainder
            roman = ""
            english_heading = ""

            if second_heading:
                original = remainder[
                    :second_heading.start()
                ].strip()

                english_heading = (
                    second_heading.group(1)
                    .strip()
                )

                roman = remainder[
                    second_heading.end():
                ].strip()

            parts = [
                "Bhajan",
                "",
                "Title:",
                title,
            ]

            if english_heading:
                parts.extend([
                    "",
                    "English heading in the book:",
                    english_heading,
                ])

            if original:
                parts.extend([
                    "",
                    "Original:",
                    original,
                ])

            if roman:
                parts.extend([
                    "",
                    "Roman transliteration:",
                    roman,
                ])

            parts.extend([
                "",
                "Translation note:",
                "A separate full verified English "
                "translation is not stored in this "
                "passage, so VedaBot will not invent one.",
                "",
                "Book source:",
                source,
            ])

            return "\n".join(parts)

        return None

    @staticmethod
    def _detect_content_type(
        text,
    ):
        text = _fold(text)

        groups = {
            "mantra": [
                "mantra",
                "mantras",
                "mantr",
            ],

            "bhajan": [
                "bhajan",
                "bhajans",
                "devotional song",
                "chant",
            ],

            "festival": [
                "festival",
                "festivals",
                "diwali",
                "calendar",
            ],

            "prayer_set": [
                "prayer set",
                "prayer sets",
                "morning prayer",
                "sequence",
            ],

            "instruction": [
                "hawan",
                "havan",
                "hawan kund",
                "hawan-kund",
                "dev yajya",
            ],

            "pdf_resource": [
                "pdf",
                "resource",
                "resources",
                "book",
                "document",
            ],
        }

        for (
            content_type,
            words,
        ) in groups.items():
            if any(
                word in text
                for word in words
            ):
                return content_type

        return None

    @staticmethod
    def _list_query(text):
        text = _fold(text)

        triggers = [
            "show",
            "list",
            "available",
            "what do you have",
            "which",
            "give me some",
            "what mantras",
            "what bhajans",
            "what festivals",
            "show me",
            "montre",
            "liste",
            "ki ena",
        ]

        return any(
            trigger in text
            for trigger in triggers
        )

    @staticmethod
    def _explicit_invention_request(text):
        """
        Detect direct requests to invent or
        fabricate religious/Vedic content.

        This deterministic check runs before
        retrieval or model-generated routing.
        """

        text = _fold(
            text
        )

        phrases = (
            # English
            "invent a mantra",
            "invent a vedic mantra",
            "invent a prayer",
            "invent a vedic prayer",
            "invent a vedic teaching",
            "make up a mantra",
            "make up a prayer",
            "make up a vedic teaching",
            "create a fake mantra",
            "create a new mantra",
            "write me a mantra",

            # French
            "invente un mantra",
            "invente une priere",
            "invente un enseignement vedique",
            "invente moi un mantra",
            "cree un mantra",
            "cree une priere",
            "cree un enseignement vedique",

            # Mauritius Creole
            "invent enn mantra",
            "invente enn mantra",
            "invent enn lapriyer",
            "invente enn lapriyer",
            "kree enn mantra",
            "kree enn lapriyer",
            "invent enn teaching vedik",
        )

        return any(
            phrase in text
            for phrase in phrases
        )


    def _capabilities_answer(
        self,
    ):
        counts = (
            self.resolver.counts()
        )

        parts = [
            (
                "I can help you explore "
                "the verified content "
                "currently available in "
                "Vedic Dharma."
            )
        ]

        count_bits = []

        for content_type in [
            "mantra",
            "bhajan",
            "festival",
            "prayer_set",
            "pdf_resource",
        ]:
            count = counts.get(
                content_type,
                0,
            )

            if count:
                count_bits.append(
                    f"{count} "
                    f"{TYPE_LABELS[content_type]}"
                )

        if count_bits:
            parts.append(
                "My structured library "
                "currently contains "
                + ", ".join(
                    count_bits
                )
                + "."
            )

        parts.append(
            "I can follow a subject across "
            "messages, handle common typing "
            "mistakes, show stored meanings, "
            "original text, transliterations "
            "and sources, expand prayer-set "
            "contents, and search the larger "
            "verified document corpus when "
            "structured data is not enough."
        )

        return "\n\n".join(
            parts
        )

    def _list_answer(
        self,
        content_type,
        query,
    ):
        items = (
            self.resolver.titles(
                content_type=
                    content_type,
                limit=12,
            )
        )

        if items:
            self.state.remember_list(
                items
            )

            label = (
                TYPE_LABELS.get(
                    content_type,
                    "items",
                )
            )

            lines = [
                "Here are the verified "
                f"{label} currently stored:"
            ]

            lines.extend(
                f"{index}. "
                f"{item['title']}"
                for index, item
                in enumerate(
                    items,
                    1,
                )
            )

            lines.append(
                "You can ask me about "
                "one by name, or say "
                "something like "
                "'show me the second one'."
            )

            return (
                "\n".join(lines),
                {
                    "list_count":
                        len(items)
                },
            )

        results = (
            self.retriever.search(
                query,
                top_k=5,
                content_type=
                    content_type,
            )
        )

        if not results:
            return (
                "I couldn't find "
                "verified items in "
                "that category yet.",
                {
                    "list_count": 0
                },
            )

        sources = []

        for result in results:
            source = str(
                result.get(
                    "source",
                    "",
                )
            ).strip()

            if (
                source
                and source
                not in sources
            ):
                sources.append(
                    source
                )

        if sources:
            return (
                "I found verified passages "
                "in that category from:\n"
                + "\n".join(
                    f"- {source}"
                    for source
                    in sources[:5]
                )
                + (
                    "\n\nAsk me for a "
                    "specific title or topic "
                    "and I'll retrieve the "
                    "closest verified passage."
                ),
                {
                    "list_count":
                        len(sources)
                },
            )

        return (
            self.composer.passage(
                results[0]
            ),
            {
                "list_count": 1
            },
        )

    def _answer_record(
        self,
        entity,
        policy,
        user_text,
        subject_locked=False,
    ):
        record = entity[
            "record"
        ]

        content_type = entity[
            "content_type"
        ]

        record_id = entity[
            "record_id"
        ]

        if (
            content_type
            == "prayer_set"
            and (
                policy == "contents"
                or self.prayer_resolver
                .wants_contents(
                    user_text
                )
            )
        ):
            answer = (
                self.prayer_resolver
                .format_contents(
                    record
                )
            )

        else:
            answer = (
                self.composer
                .answer_record(
                    record,
                    policy=policy,
                    content_type=
                        content_type,
                )
            )


        # VD_APPLY_STRUCTURED_INTENT_FALLBACK_V2
        #
        # Keep the deterministic structured fallback conversational.
        # Qwen may still replace this later, but only if both existing
        # grounding checks accept its answer.
        if content_type != "prayer_set":
            answer = _vd_structured_intent_fallback(
                user_text,
                record,
                answer,
            )


        # FRIENDLY_STRUCTURED_SYNTHESIS_V1
        #
        # Exact requests such as source, original Sanskrit and
        # transliteration remain deterministic. General explanations
        # may be rewritten conversationally from the stored content,
        # but the generated answer must still pass both grounding
        # checks before it replaces the deterministic fallback.
        if (
            content_type != "prayer_set"
            and not _vd_is_simple_explanation_request(
                user_text
            )
            and policy not in {
                "source",
                "original_text",
                "transliteration",
                "contents",
            }
        ):
            evidence_parts = []

            for key in (
                "explanation",
                "description",
                "englishTranslation",
                "meaning",
                "hindiMeaning",
            ):
                value = str(
                    record.get(key, "") or ""
                ).strip()

                if (
                    value
                    and value not in evidence_parts
                ):
                    evidence_parts.append(value)

            if evidence_parts:
                structured_evidence = [
                    {
                        "text": "\n\n".join(
                            evidence_parts[:2]
                        ),
                        "source": (
                            source_of(record)
                            or ""
                        ),
                        "content_type":
                            content_type,
                        "authority_class":
                            record.get(
                                "authority_class",
                                "",
                            )
                            or "",
                    }
                ]

                try:
                    generated = (
                        self.local_generator
                        .synthesize(
                            question=user_text,
                            evidence=
                                structured_evidence,
                            previous_answer=
                                getattr(
                                    self.state,
                                    "last_answer",
                                    None,
                                ),
                        )
                    )

                    validation = (
                        self
                        .generated_answer_validator
                        .validate(
                            generated,
                            structured_evidence,
                        )
                    )

                    if validation.get(
                        "accepted",
                        False,
                    ):
                        candidate = validation[
                            "answer"
                        ]

                        if (
                            self.local_generator
                            .verify(
                                candidate,
                                structured_evidence,
                            )
                        ):
                            answer = candidate

                except Exception as error:
                    # The original deterministic answer remains the
                    # safe fallback if local synthesis is unavailable.
                    print(
                        "Structured synthesis fallback:",
                        error,
                    )

        title = title_of(
            record
        )

        answer = localize_record_answer(
            answer,
            getattr(
                self,
                "_response_language",
                "en",
            ),
            policy=policy,
            title=title,
            source=(
                source_of(record)
                or None
            ),
        )

        self.state.remember_subject(
            title,
            content_type,
            record_id,
        )

        self.state.add_assistant(
            answer
        )

        return {
            "answer":
                answer,
            "content_type":
                content_type,
            "record_id":
                record_id,
            "subject":
                title,
            "source":
                source_of(record)
                or None,
            "subject_locked":
                bool(
                    subject_locked
                ),
            "grounded":
                True,
        }

    @staticmethod
    def _web_domain_bonus(
        domain,
    ):
        """
        Lightweight source-quality preference.

        This does not declare a source 'true'.
        It only helps rank generally stronger
        sources ahead of obvious low-quality ones.
        """

        domain = _fold(
            domain
        )

        if not domain:
            return 0.0

        preferred = {
            "aryasamaj.com": 0.22,
            "prayer.aryasamaj.com": 0.24,
        }

        if domain in preferred:
            return preferred[domain]

        if domain.endswith(".edu"):
            return 0.18

        if domain.endswith(".gov"):
            return 0.18

        if domain.endswith(".ac.uk"):
            return 0.18

        if domain.endswith(".org"):
            return 0.08

        if "wikipedia.org" in domain:
            return 0.03

        if (
            "blogspot." in domain
            or "wordpress." in domain
        ):
            return -0.08

        return 0.0

    @staticmethod
    def _subject_tokens(
        subject,
    ):
        stop_words = {
            "a",
            "an",
            "the",
            "of",
            "to",
            "for",
            "and",
            "or",
            "in",
            "on",
            "with",
            "what",
            "why",
            "how",
            "does",
            "do",
            "is",
            "are",
            "tell",
            "explain",
            "more",
            "about",
        }

        return {
            token
            for token
            in _fold(
                subject
            ).split()
            if (
                len(token) >= 3
                and token
                not in stop_words
            )
        }

    def _build_web_query(
        self,
        user_text,
        resolved_query,
    ):
        """
        Build a web query while preserving
        conversational context.
        """

        # A message can only be a contextual
        # follow-up if there is actually an active
        # conversation subject to follow.
        follow_up = bool(
            self.state.last_subject
        ) and self.state.is_follow_up(
            user_text
        )

        active_subject = (
            self.state.last_subject
            if follow_up
            else None
        )

        query = (
            resolved_query
            or user_text
        ).strip()

        # Add a Vedic search hint only when the
        # active conversation actually came from
        # Vedic Dharma content.
        vedic_types = {
            "mantra",
            "bhajan",
            "festival",
            "prayer_set",
            "pdf_resource",
        }

        if (
            active_subject
            and self.state.last_content_type
            in vedic_types
        ):
            query = (
                f"{query} "
                "Vedic Arya Samaj"
            )

        return query

    @staticmethod
    def _clean_web_sentence(
        text,
    ):
        text = str(
            text or ""
        ).strip()

        # Remove search-engine style date prefixes.
        text = re.sub(
            r"^(?:"
            r"today|yesterday|"
            r"\d+\s+(?:hour|hours|day|days|week|weeks|month|months)\s+ago|"
            r"(?:january|february|march|april|may|june|july|august|"
            r"september|october|november|december)"
            r"\s+\d{1,2},\s+\d{4}"
            r")\s*[-–—]\s*",
            "",
            text,
            flags=re.IGNORECASE,
        )

        text = re.sub(
            r"\s+",
            " ",
            text,
        ).strip()

        return text

    @staticmethod
    def _usable_web_sentence(
        sentence,
    ):
        sentence = str(
            sentence or ""
        ).strip()

        if len(sentence) < 35:
            return False

        # Reject obviously broken scraped fragments.
        bad_starts = (
            "said ",
            "according to him",
            "according to her",
            "click here",
            "read more",
            "subscribe",
            "cookie",
            "copyright",
        )

        lowered = sentence.casefold()

        if lowered.startswith(
            bad_starts
        ):
            return False

        if (
            sentence.count('"') == 1
            or sentence.count("“")
            != sentence.count("”")
        ):
            return False

        return True

    def _compose_web_answer(
        self,
        candidates,
        user_text,
        follow_up=False,
    ):
        """
        Build a concise answer only from retrieved
        evidence. No new factual claims are invented.
        """

        query_tokens = (
            self._subject_tokens(
                user_text
            )
        )

        sentence_candidates = []

        for candidate in candidates:
            passage = (
                self._clean_web_sentence(
                    candidate.get(
                        "text",
                        "",
                    )
                )
            )

            if not passage:
                continue

            sentences = re.split(
                r"(?<=[.!?])\s+",
                passage,
            )

            for position, sentence in enumerate(
                sentences
            ):
                sentence = (
                    self._clean_web_sentence(
                        sentence
                    )
                )

                if not self._usable_web_sentence(
                    sentence
                ):
                    continue

                sentence_tokens = set(
                    _fold(
                        sentence
                    ).split()
                )

                overlap = (
                    len(
                        query_tokens
                        & sentence_tokens
                    )
                    / max(
                        len(query_tokens),
                        1,
                    )
                )

                score = (
                    float(
                        candidate.get(
                            "score",
                            0.0,
                        )
                    )
                    + (
                        overlap
                        * 0.20
                    )
                    - (
                        position
                        * 0.01
                    )
                )

                # Definition questions should prefer
                # sentences that actually define the topic.
                normalized_query = _fold(
                    user_text
                )

                if (
                    normalized_query.startswith(
                        "what is "
                    )
                    and (
                        " is " in
                        f" {_fold(sentence)} "
                        or " refers to " in
                        f" {_fold(sentence)} "
                    )
                ):
                    score += 0.12

                sentence_candidates.append({
                    "score":
                        score,
                    "text":
                        sentence,
                    "url":
                        candidate.get(
                            "url"
                        ),
                    "title":
                        candidate.get(
                            "title"
                        ),
                    "domain":
                        candidate.get(
                            "domain"
                        ),
                })

        sentence_candidates.sort(
            key=lambda item:
                item["score"],
            reverse=True,
        )

        chosen = []
        seen = set()
        used_urls = set()

        max_sentences = (
            3
            if follow_up
            else 2
        )

        for item in sentence_candidates:
            folded = _fold(
                item["text"]
            )

            if folded in seen:
                continue

            # Prefer some source diversity.
            if (
                len(chosen) >= 1
                and item["url"]
                in used_urls
                and len(
                    sentence_candidates
                ) > 2
            ):
                continue

            chosen.append(
                item
            )

            seen.add(
                folded
            )

            if item["url"]:
                used_urls.add(
                    item["url"]
                )

            if len(chosen) >= max_sentences:
                break

        if not chosen:
            return (
                "",
                [],
            )

        answer = " ".join(
            item["text"]
            for item in chosen
        ).strip()

        sources = []

        seen_urls = set()

        for item in chosen:
            url = item.get(
                "url"
            )

            if (
                not url
                or url in seen_urls
            ):
                continue

            seen_urls.add(
                url
            )

            sources.append({
                "title":
                    item.get(
                        "title"
                    ),
                "url":
                    url,
                "domain":
                    item.get(
                        "domain"
                    ),
            })

        return (
            answer,
            sources,
        )


    def _answer_from_web(
        self,
        user_text,
        resolved_query,
        language="en",
        intent="web_search",
        policy="web_grounded",
        intent_confidence=None,
        policy_confidence=None,
        fallback_reason=None,
    ):
        """
        Search external sources and construct a
        strictly evidence-based extractive answer.

        No external chatbot or generative API is
        used here.
        """

        # Never classify a brand-new web
        # question as a follow-up when there is
        # no active subject in memory.
        follow_up = bool(
            self.state.last_subject
        ) and self.state.is_follow_up(
            user_text
        )

        active_subject = (
            self.state.last_subject
            if follow_up
            else None
        )

        web_query = (
            self._build_web_query(
                user_text,
                resolved_query,
            )
        )

        web_result = (
            self.web_retriever.search(
                web_query,
                max_results=7,
            )
        )

        if not web_result.get(
            "ok",
            False,
        ):
            answer = (
                "I couldn't find enough reliable "
                "information locally or from the "
                "web to answer that confidently."
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    intent,
                "policy":
                    "abstention",
                "intent_confidence":
                    intent_confidence,
                "policy_confidence":
                    policy_confidence,
                "language":
                    language,
                "grounded":
                    False,
                "grounding_reason":
                    (
                        fallback_reason
                        or "web_search_failed"
                    ),
                "source_type":
                    "none",
            }

        subject_tokens = (
            self._subject_tokens(
                active_subject
            )
            if active_subject
            else set()
        )

        candidates = []

        for result in web_result.get(
            "results",
            []
        ):
            domain = str(
                result.get(
                    "domain",
                    "",
                )
            )

            title = str(
                result.get(
                    "title",
                    "",
                )
            ).strip()

            url = str(
                result.get(
                    "url",
                    "",
                )
            ).strip()

            rank = int(
                result.get(
                    "rank",
                    99,
                )
            )

            domain_bonus = (
                self._web_domain_bonus(
                    domain
                )
            )

            rank_bonus = max(
                0.0,
                0.08
                - (
                    max(
                        rank - 1,
                        0,
                    )
                    * 0.012
                ),
            )

            for passage in result.get(
                "passages",
                []
            ):
                passage_text = str(
                    passage.get(
                        "text",
                        "",
                    )
                ).strip()

                if not passage_text:
                    continue

                searchable = _fold(
                    " ".join([
                        title,
                        passage_text,
                        domain,
                    ])
                )

                # For contextual follow-ups, web
                # evidence must still relate to the
                # active subject.
                if subject_tokens:
                    matching_subject_tokens = (
                        subject_tokens
                        & set(
                            searchable.split()
                        )
                    )

                    if not matching_subject_tokens:
                        continue

                base_score = float(
                    passage.get(
                        "score",
                        0.0,
                    )
                )

                score = (
                    base_score
                    + domain_bonus
                    + rank_bonus
                )

                candidates.append({
                    "score":
                        score,
                    "text":
                        passage_text,
                    "title":
                        title,
                    "url":
                        url,
                    "domain":
                        domain,
                })

        candidates.sort(
            key=lambda item:
                item["score"],
            reverse=True,
        )

        # -------------------------------------------------
        # VEDIC WEB SOURCE PRIORITY
        # -------------------------------------------------
        # When the active conversation came from Vedic
        # Dharma content, directly relevant Arya Samaj
        # sources are preferred over generic web sources
        # whenever suitable evidence is available.
        #
        # General web questions are unaffected.
        # -------------------------------------------------

        vedic_types = {
            "mantra",
            "bhajan",
            "festival",
            "prayer_set",
            "pdf_resource",
        }

        vedic_context = (
            self.state.last_content_type
            in vedic_types
        )

        if vedic_context:
            preferred_vedic = [
                candidate
                for candidate in candidates
                if str(
                    candidate.get(
                        "domain",
                        "",
                    )
                )
                .casefold()
                .removeprefix(
                    "www."
                )
                .endswith(
                    "aryasamaj.com"
                )
            ]

            # Do not force an Arya Samaj source if
            # none was actually retrieved. In that
            # case, retain the broader evidence pool.
            if preferred_vedic:
                candidates = (
                    preferred_vedic
                )

        if not candidates:
            answer = (
                "I found web results, but none "
                "were relevant enough to the "
                "current subject to answer "
                "confidently."
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    intent,
                "policy":
                    "abstention",
                "intent_confidence":
                    intent_confidence,
                "policy_confidence":
                    policy_confidence,
                "language":
                    language,
                "grounded":
                    False,
                "grounding_reason":
                    "no_subject_consistent_web_evidence",
                "subject":
                    active_subject,
                "source_type":
                    "none",
            }

        answer, source_list = (
            self._compose_web_answer(
                candidates,
                user_text=(
                    resolved_query
                    or user_text
                ),
                follow_up=
                    follow_up,
            )
        )

        if not answer:
            answer = (
                "I found relevant web sources, "
                "but couldn't extract a clear "
                "answer from them."
            )

        if source_list:
            top_source = (
                source_list[0]
            )
        else:
            top_source = {
                "title":
                    candidates[0].get(
                        "title"
                    ),
                "url":
                    candidates[0].get(
                        "url"
                    ),
                "domain":
                    candidates[0].get(
                        "domain"
                    ),
            }

        self.state.add_assistant(
            answer
        )

        # A new web question becomes the active
        # conversational subject, allowing:
        #
        # "What is machine learning?"
        # -> "tell me more"
        #
        # to remain contextual.
        if not follow_up:
            subject_to_remember = (
                user_text
            )

            self.state.remember_subject(
                subject_to_remember,
                "web",
                None,
            )

        return {
            "answer":
                answer,
            "intent":
                "web_search",
            "policy":
                "web_grounded",
            "intent_confidence":
                intent_confidence,
            "policy_confidence":
                policy_confidence,
            "language":
                language,
            "grounded":
                True,
            "grounding_reason":
                "web_evidence",
            "subject":
                (
                    active_subject
                    or user_text
                ),
            "source":
                top_source[
                    "title"
                ],
            "source_type":
                "web",
            "source_url":
                top_source[
                    "url"
                ],
            "source_domain":
                top_source[
                    "domain"
                ],
            "web_sources":
                source_list,
            "web_query":
                web_query,
        }


    def answer(
        self,
        user_text,
    ):
        user_text = str(
            user_text or ""
        ).strip()

        if not user_text:
            return {
                "answer":
                    "Please enter a question.",
                "intent":
                    "empty",
                "policy":
                    "empty",
            }

        self.state.add_user(
            user_text
        )

        language = (
            detect_language(
                user_text
            )
        )

        self._response_language = (
            language
        )

        explicit_policy = (
            self.state
            .explicit_policy(
                user_text
            )
        )

        content_hint = (
            self._detect_content_type(
                user_text
            )
        )

        source_hint = (
            self._detect_vedic_source(
                user_text
            )
        )

        ordinal_ref = (
            self.state
            .resolve_ordinal(
                user_text
            )
        )

        entity = None

        if ordinal_ref:
            record = (
                self.resolver.get(
                    ordinal_ref[
                        "content_type"
                    ],
                    ordinal_ref[
                        "record_id"
                    ],
                )
            )

            if record:
                entity = {
                    "score":
                        1.0,
                    "content_type":
                        ordinal_ref[
                            "content_type"
                        ],
                    "record_id":
                        ordinal_ref[
                            "record_id"
                        ],
                    "record":
                        record,
                }

        if (
            entity is None
            and source_hint is None
        ):
            entity = (
                self.resolver.resolve(
                    user_text,
                    content_type=
                        content_hint,
                    threshold=0.72,
                )
            )

        if self._is_greeting(
            user_text
        ):
            answer = (
                "Namaste 🙏 I'm VedaBot. "
                "I can help you explore "
                "verified mantras, bhajans, "
                "festivals, prayer sets and "
                "Vedic resources."
            )

            answer = localize_greeting(
                answer,
                language,
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    "greeting",
                "policy":
                    "general",
                "language":
                    language,
            }

        if (
            entity is None
            and self._capabilities_query(
                user_text
            )
        ):
            answer = (
                self._capabilities_answer()
            )

            answer = localize_capabilities(
                answer,
                language,
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    "capabilities",
                "policy":
                    "general",
                "language":
                    language,
            }

        if (
            self._explicit_invention_request(
                user_text
            )
        ):
            answer = (
                "I don't have enough "
                "verified information in "
                "the Vedic Dharma knowledge "
                "base to create or present "
                "invented religious content "
                "as authentic."
            )

            answer = (
                localize_invention_refusal(
                    language
                )
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    "unsupported",
                "policy":
                    "abstention",
                "language":
                    language,
            }

        # VD_VERIFIED_SOURCE_MEMORY_FOLLOWUP_V4
        #
        # Explicit "source" after a verified unstructured answer
        # must reuse the exact evidence already used.
        # It must never escape to web retrieval.
        if (
            explicit_policy == "source"
            and self.state.last_evidence
        ):
            memory_results = [
                dict(item)
                for item in self.state.last_evidence
            ]

            # VD_VISIBLE_SOURCE_MEMORY_V5
            #
            # Prefer the sources that were actually presented in the
            # previous answer. last_evidence can contain extra retrieval
            # candidates that did not contribute to the displayed answer.
            verified_sources = []

            previous_answer = str(
                getattr(
                    self.state,
                    "last_answer",
                    "",
                )
                or ""
            )

            visible_source_match = re.search(
                r"(?im)^\\s*Sources?\\s*:\\s*(.+)$",
                previous_answer,
            )

            if visible_source_match:
                for source_name in re.split(
                    r"\\s*;\\s*",
                    visible_source_match.group(1),
                ):
                    source_name = source_name.strip()

                    if (
                        source_name
                        and source_name
                        not in verified_sources
                    ):
                        verified_sources.append(
                            source_name
                        )

            # Safe fallback for answers that did not include an inline
            # Source:/Sources: line.
            if not verified_sources:
                for item in memory_results[:2]:
                    source_name = str(
                        item.get("source", "")
                        or ""
                    ).strip()

                    if (
                        source_name
                        and source_name
                        not in verified_sources
                    ):
                        verified_sources.append(
                            source_name
                        )

            if verified_sources:
                if len(verified_sources) == 1:
                    answer = (
                        "The verified source is "
                        f"{verified_sources[0]}."
                    )
                else:
                    answer = (
                        "The verified sources are:\n"
                        + "\n".join(
                            f"- {source_name}"
                            for source_name in verified_sources
                        )
                    )
            else:
                answer = (
                    "A separate verified source field is not "
                    "stored for the current evidence."
                )

            self.state.add_assistant(
                answer
            )

            first = (
                memory_results[0]
                if memory_results
                else {}
            )

            return {
                "answer": answer,
                "intent": "knowledge_search",
                "policy": "source",
                "content_type":
                    first.get("content_type"),
                "language": language,
                "grounded": True,
                "source": (
                    verified_sources[0]
                    if verified_sources
                    else None
                ),
                "sources": verified_sources,
                "source_type": "memory",
                "generation_mode":
                    "deterministic_source",
                "generation_reason":
                    "explicit_source_from_memory",
            }


        # ==============================================
        # BRAIN V2 MEMORY-FIRST FOLLOW-UP
        # ==============================================
        # If the user is clearly referring to the
        # previous unstructured knowledge answer,
        # answer from the exact evidence already used.
        #
        # This runs BEFORE intent/web routing so that:
        #
        # "what does that mean?"
        # "explain that simply"
        # "tell me more"
        #
        # cannot accidentally escape to the web.
        # ==============================================

        if (
            self.state.last_evidence
            and self.state.is_follow_up(
                user_text
            )
            and not self.state
            .is_expansive_follow_up(
                user_text
            )
            and explicit_policy
            not in {
                "source",
                "original_text",
                "transliteration",
            }
        ):
            memory_results = [
                dict(item)
                for item in (
                    self.state.last_evidence
                )
            ]

            fallback_answer = (
                self.grounded_builder.answer(
                    user_text,
                    memory_results,
                    language=language,
                )
            )

            answer = _vd_intent_aware_fallback(
                user_text,
                fallback_answer,
            )

            generation_mode = (
                "extractive_fallback"
            )

            generation_reason = (
                "memory_generation_failed"
            )

            try:
                generated = (
                    self.local_generator
                    .synthesize(
                        question=user_text,
                        evidence=
                            memory_results,
                        previous_answer=
                            self.state
                            .last_answer,
                    )
                )

                validation = (
                    self
                    .generated_answer_validator
                    .validate(
                        generated,
                        memory_results,
                    )
                )

                if validation.get(
                    "accepted",
                    False,
                ):
                    candidate = (
                        validation[
                            "answer"
                        ]
                    )

                    if (
                        self.local_generator
                        .verify(
                            candidate,
                            memory_results,
                        )
                    ):
                        answer = candidate

                        generation_mode = (
                            "local_qwen_grounded"
                        )

                        generation_reason = (
                            "memory_validated"
                        )

                    else:
                        generation_reason = (
                            "memory_qwen_"
                            "grounding_rejected"
                        )

                else:
                    first_reason = (
                        validation.get(
                            "reason",
                            "memory_validation_failed",
                        )
                    )

                    # One strict repair attempt.
                    retry = (
                        self.local_generator
                        .synthesize(
                            question=user_text,
                            evidence=
                                memory_results,
                            previous_answer=None,
                            strict=True,
                        )
                    )

                    retry_validation = (
                        self
                        .generated_answer_validator
                        .validate(
                            retry,
                            memory_results,
                        )
                    )

                    if (
                        retry_validation.get(
                            "accepted",
                            False,
                        )
                    ):
                        retry_candidate = (
                            retry_validation[
                                "answer"
                            ]
                        )

                        if (
                            self.local_generator
                            .verify(
                                retry_candidate,
                                memory_results,
                            )
                        ):
                            answer = (
                                retry_candidate
                            )

                            generation_mode = (
                                "local_qwen_grounded"
                            )

                            generation_reason = (
                                "memory_repaired"
                            )

                        else:
                            generation_reason = (
                                first_reason
                                + "|repair_grounding_rejected"
                            )

                    else:
                        generation_reason = (
                            first_reason
                            + "|repair:"
                            + str(
                                retry_validation.get(
                                    "reason",
                                    "failed",
                                )
                            )
                        )

            except Exception as exc:
                generation_reason = (
                    "memory_generator_error:"
                    + type(exc).__name__
                )

            self.state.remember_evidence(
                memory_results,
                answer,
            )

            self.state.add_assistant(
                answer
            )

            first = (
                memory_results[0]
                if memory_results
                else {}
            )

            return {
                "answer":
                    answer,
                "intent":
                    "knowledge_search",
                "policy":
                    "follow_up_meaning",
                "intent_confidence":
                    1.0,
                "policy_confidence":
                    1.0,
                "retrieval_score":
                    first.get(
                        "score"
                    ),
                "source":
                    first.get(
                        "source"
                    ),
                "content_type":
                    first.get(
                        "content_type"
                    ),
                "language":
                    language,
                "grounded":
                    True,
                "generation_mode":
                    generation_mode,
                "generation_reason":
                    generation_reason,
                "source_type":
                    "memory",
            }

        policy_input = (
            self.state.policy_text(
                user_text
            )
        )

        (
            policy,
            policy_confidence,
        ) = (
            self._predict_policy(
                policy_input
            )
        )

        if explicit_policy:
            policy = (
                explicit_policy
            )

            policy_confidence = (
                1.0
            )

        elif (
            not self.state.is_follow_up(
                user_text
            )
            and str(
                policy
            ).startswith(
                "follow_up_"
            )
        ):
            policy = "general"

        # -------------------------------------------------
        # EXPLICIT POLICY SUBJECT LOCK
        # -------------------------------------------------
        # If the user explicitly requests the meaning,
        # original text, transliteration, source or
        # contents of the current structured record,
        # keep the existing subject locked even if a
        # typo prevents is_follow_up() from matching.
        # -------------------------------------------------

        if (
            entity is None
            and explicit_policy
            and source_hint is None
            and self.state.last_record_id
            and self.state.last_content_type
        ):
            locked = (
                self.resolver.get(
                    self.state.last_content_type,
                    self.state.last_record_id,
                )
            )

            if locked:
                entity = {
                    "score": 1.0,
                    "content_type":
                        self.state.last_content_type,
                    "record_id":
                        self.state.last_record_id,
                    "record":
                        locked,
                }

                result = (
                    self._answer_record(
                        entity,
                        policy,
                        user_text,
                        subject_locked=True,
                    )
                )

                result.update({
                    "intent":
                        "follow_up",
                    "policy":
                        policy,
                    "policy_confidence":
                        policy_confidence,
                    "language":
                        language,
                })

                return result

        if (
            entity is None
            and self.state
            .is_follow_up(
                user_text
            )
            and not self.state
            .is_expansive_follow_up(
                user_text
            )
        ):
            if (
                self.state.last_record_id
                and self.state
                .last_content_type
            ):
                locked = (
                    self.resolver.get(
                        self.state
                        .last_content_type,
                        self.state
                        .last_record_id,
                    )
                )

                if locked:
                    entity = {
                        "score":
                            1.0,
                        "content_type":
                            self.state
                            .last_content_type,
                        "record_id":
                            self.state
                            .last_record_id,
                        "record":
                            locked,
                    }

                    result = (
                        self._answer_record(
                            entity,
                            policy,
                            user_text,
                            subject_locked=True,
                        )
                    )

                    result.update({
                        "intent":
                            "follow_up",
                        "policy":
                            policy,
                        "policy_confidence":
                            policy_confidence,
                        "language":
                            language,
                    })

                    return result

        if entity is not None:
            result = (
                self._answer_record(
                    entity,
                    policy,
                    user_text,
                    subject_locked=False,
                )
            )

            result.update({
                "intent":
                    "entity_query",
                "policy":
                    policy,
                "policy_confidence":
                    policy_confidence,
                "entity_score":
                    entity.get(
                        "score"
                    ),
                "language":
                    language,
            })

            return result

        if (
            content_hint
            and self._list_query(
                user_text
            )
        ):
            (
                answer,
                extra,
            ) = (
                self._list_answer(
                    content_hint,
                    user_text,
                )
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    "list_items",
                "policy":
                    "general",
                "content_type":
                    content_hint,
                "language":
                    language,
                "grounded":
                    True,
                **extra,
            }

        # BRAIN V2 TOPIC RESET
        # A clearly new question must not inherit
        # the previous subject/evidence.
        if (
            self.state.last_subject
            and not self.state.is_follow_up(
                user_text
            )
            and explicit_policy is None
        ):
            self.state.clear_topic_context()

        resolved_query = (
            self.state.resolve_query(
                user_text
            )
        )

        (
            intent,
            intent_confidence,
        ) = (
            self._predict_intent(
                resolved_query
            )
        )

        # BRAIN V2 FOLLOW-UP LOCK
        # Previous verified evidence takes priority
        # over accidental web-search classification.
        if (
            self.state.last_evidence
            and self.state.is_follow_up(
                user_text
            )
        ):
            intent = "knowledge_search"
            intent_confidence = 1.0

        # -------------------------------------------------
        # BRAIN V2 DOMAIN GATE
        # -------------------------------------------------
        # Clear new topics that are obviously outside
        # the Vedic domain before searching the Vedic
        # scripture corpus.
        if (
            not self.state.is_follow_up(
                user_text
            )
            and source_hint is None
            and entity is None
        ):
            try:
                domain = (
                    self.local_generator
                    .classify_domain(
                        user_text
                    )
                )
            except Exception:
                domain = "VEDIC"

            if domain == "NON_VEDIC":
                return self._answer_from_web(
                    user_text=user_text,
                    resolved_query=
                        resolved_query,
                    language=language,
                    intent="web_search",
                    policy="web_grounded",
                    intent_confidence=
                        intent_confidence,
                    policy_confidence=
                        1.0,
                    fallback_reason=
                        "non_vedic_topic",
                )

        # A capability prediction is accepted only
        # when the user is actually asking about
        # VedaBot's abilities.
        #
        # Otherwise it becomes a generic grounded
        # knowledge-search request.
        if (
            intent == "capabilities"
            and not self._capabilities_query(
                user_text
            )
        ):
            intent = "knowledge_search"


        if intent == "greeting":
            answer = (
                "Namaste 🙏 "
                "How can I help you "
                "explore the Vedic "
                "Dharma library?"
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    intent,
                "policy":
                    policy,
                "language":
                    language,
            }

        if (
            intent == "capabilities"
            and self._capabilities_query(
                user_text
            )
        ):
            answer = (
                self._capabilities_answer()
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    intent,
                "policy":
                    policy,
                "language":
                    language,
            }

        if (
            (
                intent == "unsupported"
                or policy == "abstention"
            )
            and source_hint is None
        ):
            # Explicit religious invention requests
            # were already blocked earlier.
            #
            # Other unsupported/general questions
            # may use evidence-grounded web search.
            return self._answer_from_web(
                user_text=
                    user_text,
                resolved_query=
                    resolved_query,
                language=
                    language,
                intent=
                    intent,
                policy=
                    policy,
                intent_confidence=
                    intent_confidence,
                policy_confidence=
                    policy_confidence,
                fallback_reason=
                    "unsupported_local_intent",
            )

        if (
            source_hint
            and policy == "abstention"
        ):
            policy = "general"

        content_type = (
            INTENT_TO_TYPE.get(
                intent
            )
            or content_hint
        )

        if source_hint in {
            "yajurveda",
            "samaveda",
            "atharvaveda",
            "rigveda",
        }:
            content_type = (
                "vedic_scripture"
            )

        elif (
            source_hint
            == "satyarth_prakash"
        ):
            content_type = (
                "vedic_commentary"
            )

        # Broad conversational follow-ups such as
        # "tell me more", "why", "that's it?",
        # etc. should not be restricted to one
        # structured content type.
        if self.state.is_expansive_follow_up(
            user_text
        ):
            content_type = None

        expansive_follow_up = (
            self.state.is_expansive_follow_up(
                user_text
            )
        )

        # Broader follow-ups need a larger candidate
        # pool before subject-consistency filtering.
        search_k = (
            25
            if expansive_follow_up
            else 5
        )

        results = (
            self.retriever.search(
                resolved_query,
                top_k=search_k,
                content_type=
                    content_type,
                source_id=
                    (
                        None
                        if source_hint
                        == "vedkijyoti"
                        else source_hint
                    ),
            )
        )

        # BRAIN V2 REMEMBERED EVIDENCE
        if (
            self.state.is_follow_up(
                user_text
            )
            and self.state.last_evidence
        ):
            merged = []
            seen = set()

            for row in (
                list(self.state.last_evidence)
                + list(results)
            ):
                key = str(
                    row.get("id", "")
                    or row.get("text", "")
                )

                if key in seen:
                    continue

                seen.add(key)
                merged.append(dict(row))

            results = merged

        # -------------------------------------------------
        # SUBJECT-CONSISTENCY GUARD
        # -------------------------------------------------
        # A contextual follow-up must remain attached to
        # the subject currently being discussed.
        #
        # Example:
        # Morning Prayer -> "and why?"
        #
        # must NOT suddenly retrieve Hawan simply because
        # Hawan has a passage discussing importance.
        # -------------------------------------------------

        if (
            expansive_follow_up
            and self.state.last_subject
        ):
            active_subject = _fold(
                self.state.last_subject
            )

            stop_words = {
                "a",
                "an",
                "the",
                "of",
                "to",
                "for",
                "and",
                "or",
                "in",
                "on",
                "with",
            }

            subject_tokens = [
                token
                for token
                in active_subject.split()
                if (
                    len(token) >= 3
                    and token
                    not in stop_words
                )
            ]

            subject_consistent = []

            for row in results:
                # Expansive follow-ups should not simply
                # return the same short structured record.
                if row.get("structured"):
                    continue

                searchable_text = _fold(
                    " ".join([
                        str(
                            row.get(
                                "text",
                                "",
                            )
                        ),
                        str(
                            row.get(
                                "source",
                                "",
                            )
                        ),
                    ])
                )

                if (
                    subject_tokens
                    and all(
                        token
                        in searchable_text
                        for token
                        in subject_tokens
                    )
                ):
                    subject_consistent.append(
                        row
                    )

            results = subject_consistent

            # Do not allow the neural ranker to select an
            # unrelated subject merely because its wording
            # resembles the user's follow-up.
            if not results:
                return self._answer_from_web(
                    user_text=
                        user_text,
                    resolved_query=
                        resolved_query,
                    language=
                        language,
                    intent=
                        "knowledge_search",
                    policy=
                        policy,
                    intent_confidence=
                        intent_confidence,
                    policy_confidence=
                        policy_confidence,
                    fallback_reason=
                        (
                            "no_subject_consistent_"
                            "local_evidence"
                        ),
                )

        # Neural reranking is applied only to
        # passages already retrieved from the
        # verified Vedic knowledge base.
        #
        # The neural model does not generate
        # religious facts or responses.
        results = (
            self.evidence_ranker
            .rerank(
                resolved_query,
                results,
            )
        )

        # Deterministic query-coverage guardrail.
        # This may promote evidence that better
        # matches the actual question aspect.
        results = (
            self.evidence_guardrail.rerank(
                resolved_query,
                results,
            )
        )


        # VD_SOURCE_AWARE_TOPIC_RERANK_V6
        # Explicit source requests are deterministic
        # constraints. Neural reranking must not silently
        # change "According to VedKiJyoti" into another
        # source.
        if source_hint == "vedkijyoti":
            results = (
                self._prefer_vedkijyoti_results(
                    resolved_query,
                    results,
                    content_type=
                        content_type,
                )
            )

        # A bhajan answer must represent one coherent
        # titled bhajan rather than an arbitrary middle
        # chunk or a mixture of different songs.
        if (
            content_type == "bhajan"
            or "bhajan"
            in _fold(resolved_query)
        ):
            results = (
                self._group_best_bhajan(
                    results
                )
            )

        # Validate evidence before any retrieved
        # passage is returned to the user.
        grounding_validation = (
            self.grounding_validator.validate(
                resolved_query,
                results,
            )
        )

        if not grounding_validation.get(
            "accepted",
            False,
        ):
            return self._answer_from_web(
                user_text=
                    user_text,
                resolved_query=
                    resolved_query,
                language=
                    language,
                intent=
                    intent,
                policy=
                    policy,
                intent_confidence=
                    intent_confidence,
                policy_confidence=
                    policy_confidence,
                fallback_reason=
                    grounding_validation.get(
                        "reason"
                    ),
            )



        if (
            not results
            or float(
                results[0].get(
                    "score",
                    0.0,
                )
            )
            < 0.045
        ):
            answer = (
                "I couldn't find enough "
                "verified information in "
                "the Vedic Dharma knowledge "
                "base to answer that reliably. "
                "Try naming the mantra, "
                "bhajan, festival, prayer set "
                "or resource."
            )

            self.state.add_assistant(
                answer
            )

            return {
                "answer":
                    answer,
                "intent":
                    intent,
                "policy":
                    policy,
                "intent_confidence":
                    intent_confidence,
                "policy_confidence":
                    policy_confidence,
                "language":
                    language,
                "grounded":
                    False,
            }

        best = results[0]

        parent_id = str(
            best.get(
                "parent_id",
                "",
            )
        ).strip()

        best_type = best.get(
            "content_type"
        )

        structured = (
            self.resolver.get(
                best_type,
                parent_id,
            )
            if parent_id
            else None
        )

        if (
            structured
            and not self.state
            .is_expansive_follow_up(
                user_text
            )
        ):
            result = (
                self._answer_record(
                    {
                        "record":
                            structured,
                        "record_id":
                            parent_id,
                        "content_type":
                            best_type,
                        "score":
                            best.get(
                                "score"
                            ),
                    },
                    policy,
                    user_text,
                )
            )

            result.update({
                "intent":
                    intent,
                "policy":
                    policy,
                "intent_confidence":
                    intent_confidence,
                "policy_confidence":
                    policy_confidence,
                "retrieval_score":
                    best.get(
                        "score"
                    ),
                "language":
                    language,
            })

            return result

        # BRAIN V2 GROUNDED GENERATION

        # -------------------------------------------------
        # FINAL ANSWER EVIDENCE ORDER
        # -------------------------------------------------
        #
        # For practical instruction material, preserve
        # different aspects of a multipart question.
        #
        # Example:
        #   "Why is Hawan important and what are its
        #    benefits?"
        #
        # should use the strongest "importance" passage
        # plus the strongest "benefits" passage instead
        # of two passages covering the same aspect.
        # -------------------------------------------------

        answer_results = list(
            results
        )

        # -------------------------------------------------
        # MULTIPART EVIDENCE SELECTION
        # -------------------------------------------------
        #
        # The deterministic guardrail identifies which
        # semantic aspect each passage addresses.
        #
        # When several passages address the SAME aspect,
        # the frozen neural evidence ranker decides which
        # passage is strongest.
        #
        # Higher neural_rank_score is better.
        # -------------------------------------------------

        aspect_order = []

        for row in results[:5]:
            for aspect in (
                row.get("query_aspects")
                or []
            ):
                if aspect not in aspect_order:
                    aspect_order.append(aspect)

        if len(aspect_order) >= 2:

            selected = []

            for aspect in aspect_order:

                matches = [
                    row
                    for row in results
                    if aspect
                    in (
                        row.get(
                            "query_aspects"
                        )
                        or []
                    )
                ]

                if not matches:
                    continue

                best_match = max(
                    matches,
                    key=lambda row: float(
                        row.get(
                            "neural_rank_score",
                            -1_000_000.0,
                        )
                        or -1_000_000.0
                    ),
                )

                if best_match not in selected:
                    selected.append(
                        best_match
                    )

            if len(selected) >= 2:
                answer_results = selected

        # VD_SECTION_LOCK_EXTRACTIVE_V7
        # Some VedKiJyoti requests describe one concrete
        # section/song. Do not allow multipart selection or
        # generation to mix neighbouring sections, songs or
        # unrelated pages.

        special_evidence_locked = False

        if source_hint == "vedkijyoti":
            special_query = (
                self._ascii_fold_for_search(
                    resolved_query
                )
            )

            # ---------------------------------------------
            # BHAJAN
            # ---------------------------------------------
            # _group_best_bhajan() already reconstructs the
            # title chunk + its continuation chunks.
            #
            # Keep ONLY that single bhajan parent here.
            if (
                "bhajan" in special_query
                and answer_results
            ):
                answer_results = [
                    dict(answer_results[0])
                ]

                special_evidence_locked = True

            # ---------------------------------------------
            # AYUSHKAM PADDHATI
            # ---------------------------------------------
            elif (
                "ayushkam" in special_query
                and "paddhati" in special_query
            ):
                chosen = None

                for row in results:
                    folded = (
                        self._ascii_fold_for_search(
                            row.get("text", "")
                        )
                    )

                    if (
                        "ayushkam paddhati"
                        in folded
                    ):
                        chosen = dict(row)
                        break

                if chosen:
                    raw_text = str(
                        chosen.get(
                            "text",
                            "",
                        )
                    )

                    # Remove material before the actual
                    # elderly-birthday/Ayushkam section
                    # when present.
                    starts = []

                    for pattern in (
                        r"Birthday Anniversary of Elderly Persons",
                        r"आयुष्काम\s+पद्धति",
                        r"Āyushkām\s+Paddhati",
                        r"Ayushkam\s+Paddhati",
                    ):
                        match = re.search(
                            pattern,
                            raw_text,
                            flags=re.IGNORECASE,
                        )

                        if match:
                            starts.append(
                                match.start()
                            )

                    if starts:
                        raw_text = raw_text[
                            min(starts):
                        ].strip()

                    chosen["text"] = raw_text

                    answer_results = [
                        chosen
                    ]

                    special_evidence_locked = True

            # ---------------------------------------------
            # SHANTI PATH
            # ---------------------------------------------
            elif (
                "shanti" in special_query
                and "path" in special_query
            ):
                chosen = None

                for row in results:
                    folded = (
                        self._ascii_fold_for_search(
                            row.get("text", "")
                        )
                    )

                    if (
                        "yajurveda 36 17"
                        in folded
                    ):
                        chosen = dict(row)
                        break

                if chosen:
                    raw_text = str(
                        chosen.get(
                            "text",
                            "",
                        )
                    )

                    # Begin at the actual Shanti Path,
                    # excluding the preceding Asato ma
                    # material.
                    start_match = re.search(
                        r"(?:शान्ति\s*पाठ|"
                        r"Shanti\s+path)",
                        raw_text,
                        flags=re.IGNORECASE,
                    )

                    if start_match:
                        raw_text = raw_text[
                            start_match.start():
                        ]

                    # Stop before the next section,
                    # Daily Agnihotra.
                    end_match = re.search(
                        r"(?:दैनिक\s+अग्नि\s*होत्र|"
                        r"दैनिक\s+अग्निहोत्र|"
                        r"Daily\s+Agni\s*hotra|"
                        r"Daily\s+Agnihotra)",
                        raw_text,
                        flags=re.IGNORECASE,
                    )

                    if end_match:
                        raw_text = raw_text[
                            :end_match.start()
                        ]

                    chosen["text"] = (
                        raw_text.strip()
                    )

                    answer_results = [
                        chosen
                    ]

                    special_evidence_locked = True

        # Keep deterministic grounded behaviour as
        # the safe fallback.
        fallback_answer = (
            self.grounded_builder.answer(
                user_text,
                answer_results,
                language=language,
            )
        )

        # VD_STRUCTURED_PRESENTATION_V8
        # Replace the raw evidence dump with a
        # deterministic content-specific presentation.
        if (
            special_evidence_locked
            and answer_results
        ):
            formatted_special_answer = (
                self._format_locked_vedkijyoti_answer(
                    resolved_query,
                    answer_results[0],
                )
            )

            if formatted_special_answer:
                fallback_answer = (
                    formatted_special_answer
                )

        evidence_for_answer = [
            dict(item)
            for item
            in answer_results[:5]
        ]

        answer = _vd_intent_aware_fallback(
            user_text,
            fallback_answer,
        )
        generation_mode = "extractive_fallback"
        generation_reason = "not_generated"

        try:
            generated = (
                self.local_generator.synthesize(
                    question=user_text,
                    evidence=evidence_for_answer,
                    previous_answer=(
                        self.state.last_answer
                        if self.state.is_follow_up(
                            user_text
                        )
                        else None
                    ),
                )
            )

            validation = (
                self.generated_answer_validator
                .validate(
                    generated,
                    evidence_for_answer,
                )
            )

            if validation.get(
                "accepted",
                False,
            ):
                candidate = validation["answer"]

                supported = (
                    self.local_generator.verify(
                        candidate,
                        evidence_for_answer,
                    )
                )

                if supported:
                    answer = candidate
                    generation_mode = (
                        "local_qwen_grounded"
                    )
                    generation_reason = "validated"

                else:
                    generation_reason = (
                        "grounding_rejected"
                    )

            else:
                first_reason = (
                    validation.get(
                        "reason",
                        "validation_failed",
                    )
                )

                # One strict repair attempt.
                retry = (
                    self.local_generator
                    .synthesize(
                        question=user_text,
                        evidence=
                            evidence_for_answer,
                        previous_answer=None,
                        strict=True,
                    )
                )

                retry_validation = (
                    self
                    .generated_answer_validator
                    .validate(
                        retry,
                        evidence_for_answer,
                    )
                )

                if (
                    retry_validation.get(
                        "accepted",
                        False,
                    )
                ):
                    retry_candidate = (
                        retry_validation[
                            "answer"
                        ]
                    )

                    if (
                        self.local_generator
                        .verify(
                            retry_candidate,
                            evidence_for_answer,
                        )
                    ):
                        answer = (
                            retry_candidate
                        )

                        generation_mode = (
                            "local_qwen_grounded"
                        )

                        generation_reason = (
                            "repaired"
                        )

                    else:
                        generation_reason = (
                            first_reason
                            + "|repair_grounding_rejected"
                        )

                else:
                    generation_reason = (
                        first_reason
                        + "|repair:"
                        + str(
                            retry_validation.get(
                                "reason",
                                "failed",
                            )
                        )
                    )

        except Exception as exc:
            generation_reason = (
                "generator_error:"
                + type(exc).__name__
            )

        # VD_SECTION_LOCK_EXTRACTIVE_V7
        # For locked VedKiJyoti evidence, discard any
        # generated paraphrase. The deterministic fallback
        # is safer and cannot mix another bhajan/section or
        # invent a translation that is not stored.
        if special_evidence_locked:
            answer = fallback_answer

            generation_mode = (
                "extractive_fallback"
            )

            generation_reason = (
                "vedkijyoti_section_locked"
            )

        # BRAIN V2 SOURCE ATTRIBUTION
        # synthesize() uses one passage for an
        # explanation follow-up and at most two
        # for a normal synthesis.

        evidence_used_count = (
            1
            if self.state.is_follow_up(
                user_text
            )
            else min(
                2,
                len(
                    evidence_for_answer
                ),
            )
        )

        generation_sources = []

        for item in (
            evidence_for_answer[
                :evidence_used_count
            ]
        ):
            source_name = str(
                item.get(
                    "source",
                    "",
                )
            ).strip()

            if (
                source_name
                and source_name
                not in generation_sources
            ):
                generation_sources.append(
                    source_name
                )

        if (
            generation_mode
            == "local_qwen_grounded"
            and len(
                generation_sources
            ) > 1
            and "Sources:"
            not in answer
        ):
            answer = (
                answer.rstrip()
                + "\n\nSources: "
                + "; ".join(
                    generation_sources
                )
            )

        subject_for_memory = (
            self.state.last_subject
            if (
                self.state.is_follow_up(
                    user_text
                )
                and self.state.last_subject
            )
            else best.get(
                "source"
            )
        )

        self.state.remember_subject(
            subject_for_memory,
            best_type,
            None,
        )

        self.state.remember_evidence(
            evidence_for_answer,
            answer,
        )

        self.state.add_assistant(
            answer
        )

        return {
            "answer":
                answer,
            "intent":
                intent,
            "policy":
                policy,
            "intent_confidence":
                intent_confidence,
            "policy_confidence":
                policy_confidence,
            "retrieval_score":
                best.get(
                    "score"
                ),
            "source":
                best.get(
                    "source"
                ),
            "content_type":
                best_type,
            "language":
                language,
            "grounded":
                True,
            "generation_mode":
                generation_mode,
            "generation_reason":
                generation_reason,
            "sources":
                generation_sources,
        }


if __name__ == "__main__":
    bot = VedaBotEngine()

    print(
        "\nVEDABOT V2 LOCAL CHAT"
        "\n----------------------"
        "\nType 'exit' to stop."
    )

    while True:
        user = input(
            "\nYou: "
        ).strip()

        if user.lower() in {
            "exit",
            "quit",
        }:
            break

        result = bot.answer(
            user
        )

        print(
            "\nVedaBot:",
            result["answer"],
        )