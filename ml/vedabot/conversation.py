import re
import unicodedata
from difflib import SequenceMatcher


def _fold(text):
    text = unicodedata.normalize(
        "NFKD",
        str(text),
    )

    text = "".join(
        c
        for c in text
        if not unicodedata.combining(c)
    )

    text = text.casefold()

    text = re.sub(
        r"[^\w\s]",
        " ",
        text,
        flags=re.UNICODE,
    )

    return re.sub(
        r"\s+",
        " ",
        text,
    ).strip()


class ConversationState:
    def __init__(self):
        self.history = []
        self.last_subject = None
        self.last_content_type = None
        self.last_record_id = None
        self.last_list = []
        self.last_evidence = []
        self.last_answer = None

    def reset(self):
        self.history.clear()
        self.last_subject = None
        self.last_content_type = None
        self.last_record_id = None
        self.last_list = []
        self.last_evidence = []
        self.last_answer = None

    def add_user(self, text):
        self.history.append({
            "role": "user",
            "content": text,
        })

        self.history = self.history[-16:]

    def add_assistant(self, text):
        self.history.append({
            "role": "assistant",
            "content": text,
        })

        self.history = self.history[-16:]

    def remember_subject(
        self,
        subject,
        content_type=None,
        record_id=None,
    ):
        if subject:
            self.last_subject = subject

        if content_type:
            self.last_content_type = content_type

        self.last_record_id = record_id

    def remember_evidence(
        self,
        evidence,
        answer=None,
    ):
        self.last_evidence = [
            dict(item)
            for item in (evidence or [])[:5]
        ]

        self.last_answer = (
            str(answer)
            if answer
            else None
        )

    def clear_topic_context(self):
        self.last_subject = None
        self.last_content_type = None
        self.last_record_id = None
        self.last_list = []
        self.last_evidence = []
        self.last_answer = None

    def remember_list(self, items):
        self.last_list = list(
            items or []
        )[:20]

    def resolve_ordinal(self, text):
        if not self.last_list:
            return None

        lowered = _fold(text)

        ordinals = {
            "first": 0,
            "1st": 0,
            "one": 0,
            "second": 1,
            "2nd": 1,
            "two": 1,
            "third": 2,
            "3rd": 2,
            "three": 2,
            "fourth": 3,
            "4th": 3,
            "fifth": 4,
            "5th": 4,
        }

        for word, index in ordinals.items():
            if re.search(
                rf"\b{re.escape(word)}\b",
                lowered,
            ):
                if index < len(
                    self.last_list
                ):
                    return self.last_list[
                        index
                    ]

        return None

    @staticmethod
    def _best_phrase_match(
        text,
        phrases,
    ):
        normalized = _fold(text)
        best = 0.0

        for phrase in phrases:
            target = _fold(phrase)

            if (
                target
                and target in normalized
            ):
                return 1.0

            score = SequenceMatcher(
                None,
                normalized,
                target,
            ).ratio()

            best = max(
                best,
                score,
            )

        return best

    def explicit_policy(
        self,
        text,
    ):
        groups = {
            "original_text": [
                "original",
                "original text",
                "show original",
                "show me the original text",
                "show original text",
                "give me the original text",
                "sanskrit text",
                "texte original",
                "montre le texte original",
                "montre moi le texte original",
                "montr mwa text original",
                "montre mwa text original",
            ],

            "transliteration": [
                "transliteration",
                "transliterate",
                "give me the transliteration",
                "show transliteration",
                "roman transliteration",
                "romanized text",
                "romanised text",
                "transliteration romaine",
                "translitteration",
                "transliterasyon",
            ],

            "source": [
                "source",
                "sources",
                "where does it come from",
                "where does this come from",
                "where is it from",
                "what is the source",
                "show me the source",
                "quelle est la source",
                "d ou ca vient",
                "source de ce texte",
                "kot sa sorti",
                "kot li sorti",
            ],

            "meaning": [
                "what does it mean",
                "what does this mean",
                "what is the meaning",
                "show me the meaning",
                "explain the meaning",
                "que veut dire",
                "que signifie t il",
                "que signifie il",
                "que signifie ceci",
                "quelle est la signification",
                "ca veut dire quoi",
                "ki sa vedir",
                "ki vedir",
                "ki li vedir",
            ],

            "contents": [
                "what does it include",
                "what is in it",
                "what does it contain",
                "show the steps",
                "show me the sequence",
                "qu est ce qu il contient",
                "que contient",
                "ki ena ladan",
            ],
        }

        for policy, phrases in (
            groups.items()
        ):
            score = (
                self._best_phrase_match(
                    text,
                    phrases,
                )
            )

            if score >= 0.76:
                return policy

        return None

    def is_follow_up(
        self,
        text,
    ):
        normalized = _fold(text)

        # -------------------------------------------------
        # STRONG REFERENTIAL FOLLOW-UPS
        # -------------------------------------------------

        pronouns = [
            r"\bit\b",
            r"\bthis\b",
            r"\bthat\b",
            r"\bthe mantra\b",
            r"\bthe bhajan\b",
            r"\bthe prayer\b",
            r"\bthe festival\b",
            r"\bthe source\b",
            r"\bceci\b",
            r"\bca\b",
            r"\bsa\b",
            r"\bil\b",
            r"\bli\b",
        ]

        if any(
            re.search(
                pattern,
                normalized,
            )
            for pattern in pronouns
        ):
            return True

        # -------------------------------------------------
        # BRAIN V2 TOPICAL QUESTION GUARD
        # -------------------------------------------------
        # "Why?" can be a follow-up.
        #
        # But:
        #
        #   Why is Hawan considered important?
        #
        # contains its own explicit topic and must
        # NOT inherit the previous conversation.
        #
        # Strong referential pronouns were already
        # handled above, so a longer why/how question
        # here is treated as a new topic.
        # -------------------------------------------------

        words = normalized.split()

        broad_question_starters = (
            "why ",
            "how ",
            "pourquoi ",
            "comment ",
            "kifer ",
            "kouma ",
        )

        if (
            len(words) >= 4
            and any(
                normalized.startswith(prefix)
                for prefix
                in broad_question_starters
            )
        ):
            return False

        # -------------------------------------------------
        # CONVERSATIONAL FOLLOW-UP PHRASES
        # -------------------------------------------------

        phrases = [
            # English
            "explain more",
            "tell me more",
            "tell em more",
            "tell me more about it",
            "what else",
            "continue",
            "go on",
            "say more",
            "what about it",
            "what about that",
            "explain that",
            "explain it simply",
            "say more about it",
            "and the meaning",
            "and the source",
            "why",
            "why?",
            "and why",
            "and whhy",
            "whhy",
            "why is that",
            "why is it",
            "how",
            "how?",
            "how so",
            "and how",
            "that's it",
            "thats it",
            "is that it",
            "is that all",
            "anything else",
            "anything more",

            # French
            "explique davantage",
            "dis m en plus",
            "pourquoi",
            "et pourquoi",
            "comment",
            "et comment",
            "c est tout",
            "est ce tout",
            "que signifie t il",
            "que signifie ceci",
            "et la signification",
            "et la source",

            # Mauritius Creole
            "ki li vedir",
            "ki sa vedir",
            "dir mwa plis",
            "explik mwa plis",
            "ek so sinifikasyon",
            "ek so source",
            "kifer",
            "ek kifer",
            "kouma",
            "ek kouma",
            "samem",
            "ena lezot",
        ]

        if (
            self._best_phrase_match(
                text,
                phrases,
            )
            >= 0.72
        ):
            return True

        # -------------------------------------------------
        # SHORT EXPLICIT CONTEXT REQUESTS
        # -------------------------------------------------
        # Only clearly referential requests are treated
        # as follow-ups. We deliberately do NOT use the
        # fuzzy policy classifier here because questions
        # such as "what is machine learning" can resemble
        # "what is the meaning" and wrongly inherit the
        # previous subject.
        # -------------------------------------------------

        short_context_requests = [
            "meaning",
            "meaning please",
            "what is the meaning",
            "source",
            "source please",
            "show the source",
            "show me the source",
            "original text",
            "show original text",
            "show me the original text",
            "transliteration",
            "show transliteration",
            "pronunciation",
            "contents",
            "what does it include",
        ]

        if (
            self._best_phrase_match(
                text,
                short_context_requests,
            )
            >= 0.86
        ):
            return True

        return False




    def is_expansive_follow_up(
        self,
        text,
    ):
        """
        Returns True when the user wants the
        conversation to expand beyond one stored
        field of the current structured record.
        """

        # BRAIN V2 EXPANSIVE TOPIC GUARD
        normalized = _fold(text)
        words = normalized.split()

        referential = any(
            re.search(
                pattern,
                normalized,
            )
            for pattern in (
                r"\bit\b",
                r"\bthis\b",
                r"\bthat\b",
                r"\bceci\b",
                r"\bca\b",
                r"\bsa\b",
                r"\bli\b",
            )
        )

        broad_question_starters = (
            "why ",
            "how ",
            "pourquoi ",
            "comment ",
            "kifer ",
            "kouma ",
        )

        if (
            not referential
            and len(words) >= 4
            and any(
                normalized.startswith(prefix)
                for prefix
                in broad_question_starters
            )
        ):
            return False

        phrases = [
            # English
            "tell me more",
            "explain more",
            "say more",
            "go on",
            "continue",
            "what else",
            "anything else",
            "anything more",
            "that's it",
            "thats it",
            "is that it",
            "is that all",
            "why",
            "and why",
            "and whhy",
            "whhy",
            "why is that",
            "why is it",
            "how",
            "how so",
            "and how",
            # "explain that" intentionally omitted:
            # it is a memory explanation, not an
            # expansive request.

            # French
            "dis m en plus",
            "explique davantage",
            "pourquoi",
            "et pourquoi",
            "comment",
            "et comment",
            "c est tout",
            "est ce tout",

            # Mauritius Creole
            "dir mwa plis",
            "explik mwa plis",
            "kifer",
            "ek kifer",
            "kouma",
            "ek kouma",
            "ena lezot",
        ]

        return (
            self._best_phrase_match(
                text,
                phrases,
            )
            >= 0.70
        )


    def resolve_query(
        self,
        text,
    ):
        if not (
            self.last_subject
            and self.is_follow_up(text)
        ):
            return text

        normalized = _fold(text)

        why_phrases = [
            "why",
            "and why",
            "and whhy",
            "whhy",
            "why is that",
            "why is it",
            "pourquoi",
            "et pourquoi",
            "kifer",
            "ek kifer",
        ]

        how_phrases = [
            "how",
            "how so",
            "and how",
            "comment",
            "et comment",
            "kouma",
            "ek kouma",
        ]

        more_phrases = [
            "tell me more",
            "explain more",
            "say more",
            "go on",
            "continue",
            "what else",
            "anything else",
            "anything more",
            "that's it",
            "thats it",
            "is that it",
            "is that all",
            "dis m en plus",
            "explique davantage",
            "c est tout",
            "est ce tout",
            "dir mwa plis",
            "explik mwa plis",
            "ena lezot",
        ]

        if (
            self._best_phrase_match(
                normalized,
                why_phrases,
            )
            >= 0.70
        ):
            return (
                f"{self.last_subject}. "
                f"Explain why {self.last_subject} "
                "is practiced or considered "
                "important, including its purpose "
                "and significance."
            )

        if (
            self._best_phrase_match(
                normalized,
                how_phrases,
            )
            >= 0.70
        ):
            return (
                f"{self.last_subject}. "
                f"Explain how {self.last_subject} "
                "is practiced, used, or understood, "
                "using verified information."
            )

        if (
            self._best_phrase_match(
                normalized,
                more_phrases,
            )
            >= 0.70
        ):
            return (
                f"{self.last_subject}. "
                "Give more verified information "
                f"about {self.last_subject}, "
                "including its purpose, significance, "
                "context, and related details."
            )

        return (
            f"{self.last_subject}. "
            f"{text}"
        )


    def policy_text(
        self,
        current_text,
    ):
        if not self.is_follow_up(
            current_text
        ):
            return current_text

        users = [
            message["content"]
            for message in self.history
            if message.get("role")
            == "user"
        ]

        if (
            users
            and users[-1]
            == current_text
        ):
            users = users[:-1]

        if not users:
            return current_text

        return (
            f"{users[-1]} [NEXT] "
            f"{current_text}"
        )

    def recent_user_text(
        self,
        limit=3,
    ):
        return [
            message["content"]
            for message in self.history
            if message.get("role")
            == "user"
        ][-limit:]