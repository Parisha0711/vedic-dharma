import re
import unicodedata
from difflib import SequenceMatcher


def normalize(text):
    text = unicodedata.normalize(
        "NFKD",
        str(text or ""),
    )

    text = "".join(
        c
        for c in text
        if not unicodedata.combining(c)
    )

    text = text.casefold()

    text = re.sub(
        r"[^a-z0-9\s]",
        " ",
        text,
    )

    return re.sub(
        r"\s+",
        " ",
        text,
    ).strip()


class PronunciationAnalyzer:
    """
    Transcript-level pronunciation practice.

    This does NOT claim to perform
    acoustic or phoneme-level scoring yet.
    """

    def compare_transcript(
        self,
        expected,
        recognized,
    ):
        expected_words = (
            normalize(
                expected
            ).split()
        )

        recognized_words = (
            normalize(
                recognized
            ).split()
        )

        matcher = (
            SequenceMatcher(
                None,
                expected_words,
                recognized_words,
            )
        )

        missing = []
        unexpected = []
        substitutions = []

        for (
            tag,
            i1,
            i2,
            j1,
            j2,
        ) in matcher.get_opcodes():

            if tag == "delete":
                missing.extend(
                    expected_words[
                        i1:i2
                    ]
                )

            elif tag == "insert":
                unexpected.extend(
                    recognized_words[
                        j1:j2
                    ]
                )

            elif tag == "replace":
                substitutions.append({
                    "expected":
                        " ".join(
                            expected_words[
                                i1:i2
                            ]
                        ),
                    "heard":
                        " ".join(
                            recognized_words[
                                j1:j2
                            ]
                        ),
                })

        score = (
            matcher.ratio()
            * 100.0
        )

        return {
            "transcript_similarity":
                round(
                    score,
                    1,
                ),
            "missing_words":
                missing,
            "unexpected_words":
                unexpected,
            "substitutions":
                substitutions,
            "note": (
                "This measures similarity "
                "between the expected "
                "transliteration and a "
                "speech-to-text transcript. "
                "It is not an acoustic "
                "pronunciation score."
            ),
        }