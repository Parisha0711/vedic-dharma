import os
import threading
import torch

from transformers import (
    AutoTokenizer,
    AutoModelForCausalLM,
)

MODEL_NAME = "Qwen/Qwen2.5-1.5B-Instruct"


class LocalGenerator:
    _tokenizer = None
    _model = None
    _device = None
    _load_lock = threading.Lock()
    _generation_lock = threading.Lock()

    def _ensure_loaded(self):
        if self.__class__._model is not None:
            return

        with self.__class__._load_lock:
            if self.__class__._model is not None:
                return

            device = (
                "mps"
                if torch.backends.mps.is_available()
                else "cpu"
            )

            print()
            print(
                "🧠 Loading VedaBot Brain:",
                MODEL_NAME,
            )

            tokenizer = AutoTokenizer.from_pretrained(
                MODEL_NAME
            )

            dtype = (
                torch.float16
                if device == "mps"
                else torch.float32
            )

            model = AutoModelForCausalLM.from_pretrained(
                MODEL_NAME,
                dtype=dtype,
            )

            model = model.to(device)
            model.eval()

            self.__class__._tokenizer = tokenizer
            self.__class__._model = model
            self.__class__._device = device

            print(
                f"✅ VedaBot Brain ready on {device}"
            )

    def _ask(
        self,
        system,
        user,
        max_new_tokens=260,
    ):
        # VD_REMOTE_QWEN_CLOUD_V1
        #
        # Production Cloud Run sends Qwen inference to the
        # dedicated private GPU service.
        #
        # Local development keeps the original local model
        # whenever VEDABOT_QWEN_URL is not configured.
        remote_url = os.environ.get(
            "VEDABOT_QWEN_URL",
            "",
        ).strip().rstrip("/")

        if remote_url:
            import requests

            headers = {
                "Content-Type":
                    "application/json",
            }

            if os.environ.get(
                "K_SERVICE",
                "",
            ).strip():
                from google.auth.transport.requests import (
                    Request as GoogleAuthRequest,
                )
                from google.oauth2 import id_token

                token = id_token.fetch_id_token(
                    GoogleAuthRequest(),
                    remote_url,
                )

                headers[
                    "Authorization"
                ] = f"Bearer {token}"

            response = requests.post(
                f"{remote_url}/generate",
                headers=headers,
                json={
                    "system": system,
                    "user": user,
                    "max_new_tokens":
                        max_new_tokens,
                },
                timeout=240,
            )

            response.raise_for_status()

            payload = response.json()

            result = str(
                payload.get(
                    "text",
                    "",
                )
            ).strip()

            if not result:
                raise RuntimeError(
                    "Remote Qwen returned an empty response."
                )

            return result

        self._ensure_loaded()

        tokenizer = self.__class__._tokenizer
        model = self.__class__._model
        device = self.__class__._device

        messages = [
            {
                "role": "system",
                "content": system,
            },
            {
                "role": "user",
                "content": user,
            },
        ]

        prompt = tokenizer.apply_chat_template(
            messages,
            tokenize=False,
            add_generation_prompt=True,
        )

        inputs = tokenizer(
            prompt,
            return_tensors="pt",
            truncation=True,
            max_length=4096,
        ).to(device)

        with self.__class__._generation_lock:
            with torch.no_grad():
                output = model.generate(
                    **inputs,
                    max_new_tokens=max_new_tokens,
                    do_sample=False,
                    repetition_penalty=1.08,
                )

        generated = output[
            0,
            inputs["input_ids"].shape[1]:
        ]

        return tokenizer.decode(
            generated,
            skip_special_tokens=True,
        ).strip()

    def classify_domain(self, text):
        result = self._ask(
            """
Classify the user's message.

VEDIC:
Vedas, Arya Samaj, Satyarth Prakash,
mantras, yajna, havan, Vedic prayer,
Vedic philosophy, Vedic teachings,
or closely related Vedic Dharma topics.

NON_VEDIC:
unrelated topics such as computing,
machine learning, medicine, games,
sports, entertainment, general science,
technology or other general knowledge.

Return exactly one label:

VEDIC
NON_VEDIC
""".strip(),
            text,
            max_new_tokens=8,
        ).upper()

        if "NON_VEDIC" in result:
            return "NON_VEDIC"

        return "VEDIC"

    def synthesize(
        self,
        question,
        evidence,
        previous_answer=None,
        strict=False,
    ):
        """
        Generate a natural answer strictly from
        verified retrieved evidence.

        Previous generated answers are deliberately
        NOT treated as factual evidence.
        """

        question_text = str(
            question or ""
        ).strip()

        q = question_text.casefold()

        explanation_follow_up = any(
            phrase in q
            for phrase in (
                "what does that mean",
                "what does this mean",
                "what does it mean",
                "explain that",
                "explain this",
                "explain it",
                "explain simply",
                "explain that simply",
                "in simple terms",
                "simplify that",
                "simplify this",
            )
        )

        evidence = list(
            evidence or []
        )

        # Practical instruction content uses the
        # deterministic grounded answer builder.
        #
        # This prevents the pretrained generator
        # from expanding practical claims beyond
        # what the verified source actually says.
        if (
            evidence
            and str(
                evidence[0].get(
                    "content_type",
                    "",
                )
            ) == "instruction"
        ):
            return ""

        # A direct explanation should use only the
        # exact passage currently being discussed.
        if explanation_follow_up:
            selected_evidence = evidence[:1]

            mode_instruction = """
MODE: MINIMAL PARAPHRASE

Explain ONLY what the supplied passage says.

Rewrite the same factual meaning using simple,
everyday language.

Give the central idea instead of repeating the full
passage word-for-word.

Prefer familiar wording, but keep important words from
the source when changing them could alter the meaning.

Do not mention retrieval, evidence, databases, models,
knowledge bases, or other internal system details.

Do NOT introduce:
- new names
- new numbers
- outside examples
- other Vedic texts
- religious categories
- additional theology
- symbolism
- historical claims
- metaphysical interpretation
- information from pretrained knowledge

Do not broaden the answer.

Answer in 1-2 concise sentences.
Aim for roughly 15-45 words when the evidence allows it.
""".strip()

        else:
            selected_evidence = evidence[:2]

            mode_instruction = """
MODE: FOCUSED SYNTHESIS

Answer the user's exact question using ONLY the
supplied verified evidence.

You may combine ideas from the supplied passages
when they directly answer the question.

Do NOT summarize unrelated retrieved information.

Do NOT introduce religious doctrine, names,
categories, symbolism, history or interpretation
that does not explicitly appear in the evidence.

Answer in 2-4 concise sentences.
""".strip()

        evidence_content_type = (
            str(
                selected_evidence[0].get(
                    "content_type",
                    "",
                )
            )
            if selected_evidence
            else ""
        )

        source_preserving = (
            strict
            or (
                evidence_content_type
                in {
                    "vedic_scripture",
                    "vedic_commentary",
                }
                and not explanation_follow_up
            )
        )

        if source_preserving:
            mode_instruction += """

STRICT SOURCE-PRESERVING MODE

The response must remain extremely close to the
supplied evidence.

Rules:

- Use only claims explicitly present in the
  supplied passage.

- Prefer vocabulary already used by the source.

- Preserve grammatical subjects, objects and
  people being addressed.

- A person addressed in a sentence must not be
  turned into a description of Agni or another
  named Vedic term.

- For example, if the passage says:
  "O generous scholar, study and serve Agni"
  this means the scholar is being addressed.
  It does NOT mean Agni is a scholar.

- If the passage says "Agni of bright flames",
  keep that wording or say simply "Agni".
  Never rewrite it as "god of bright flames".

- Do not classify or define named Vedic terms
  using outside religious categories.

- Do not add common knowledge about Hinduism.

- Do not add synonyms that imply new theology.

- Do not introduce another scripture as the
  source merely because the passage contains
  a cross-reference such as "(Rg. ...)".

- For explanation requests, restate the passage
  more simply without extending its meaning.

- When a sentence is grammatically ambiguous,
  choose the conservative interpretation closest
  to the original wording.
""".strip()

        if not selected_evidence:
            return ""

        blocks = []

        for index, item in enumerate(
            selected_evidence,
            1,
        ):
            authority = str(
                item.get(
                    "authority_class",
                    "",
                )
            )

            if authority == "primary_veda":
                authority_label = (
                    "PRIMARY VEDA"
                )

            elif (
                authority
                == "secondary_dayanand"
            ):
                authority_label = (
                    "SATYARTH PRAKASH / "
                    "DAYANAND COMMENTARY"
                )

            else:
                authority_label = (
                    "VERIFIED VEDIC CONTENT"
                )

            passage = (
                item.get("text")
                or item.get("passage")
                or item.get("content")
                or ""
            )

            source = str(
                item.get(
                    "source",
                    "",
                )
            )

            blocks.append(
                f"[E{index}]\n"
                f"Authority: {authority_label}\n"
                f"Source: {source}\n"
                f"Evidence: {passage}"
            )

        evidence_text = "\n\n".join(
            blocks
        )

        system_prompt = """
You are VedaBot, a conversational assistant for
the Vedic Dharma application.

Your task is evidence transformation, NOT
independent religious knowledge generation.

STRICT RULES:

1. Religious factual claims must come from the
   VERIFIED EVIDENCE supplied by the application.

2. You may paraphrase and combine evidence, but
   you may not add information merely because you
   know it from pretrained knowledge.

3. Never invent scripture, mantras, translations,
   verse references, religious teachings or
   doctrine.

4. Distinguish primary Vedic sources from
   Satyarth Prakash / Dayanand commentary.

5. Satyarth Prakash is commentary and must never
   be presented as one of the four Vedas.

6. Do not describe Agni, Varuna, Mitra or another
   Vedic term with labels such as "god of fire",
   "deity", "preserver", "manifestation", etc.
   unless that wording or meaning explicitly
   appears in the supplied evidence.

7. Do not introduce Vishnu, Shiva, Brahma,
   avatars, chakras, reincarnation, Puranic
   doctrine or generic Hindu theology unless the
   evidence itself contains the relevant claim.

8. Stay focused on the user's actual question.

9. Preserve source identity exactly.
   If the evidence source says Samaveda,
   call it Samaveda.
   If it says Satyarth Prakash, call it
   Satyarth Prakash.
   If it says VedKiJyoti, do not call that
   passage "the Vedas" or "Vedic scripture".

10. A citation such as "(Rg. 8-71-14)" inside
    a Samaveda translation does NOT change the
    active source into Rigveda. Do not rename
    the source because of a cross-reference.

11. Never promote commentary, explanatory
    literature or app content into primary
    Vedic scripture.

12. If the supplied evidence cannot support an
    additional claim, omit that claim.

13. Write naturally rather than copying the
    passage word-for-word.
""".strip()

        user_prompt = f"""
{mode_instruction}

VERIFIED EVIDENCE:

{evidence_text}

USER QUESTION:

{question_text}

Produce the grounded answer now.
""".strip()

        return self._ask(
            system_prompt,
            user_prompt,
            max_new_tokens=220,
        )

    def verify(
        self,
        answer,
        evidence,
    ):
        evidence_text = "\n\n".join(
            str(
                item.get(
                    "text",
                    "",
                )
            )
            for item in evidence[:5]
        )

        verdict = self._ask(
            """
You are a strict grounding checker.

Check whether the ANSWER introduces any
religious fact, doctrine, translation,
scripture reference, historical claim,
or interpretation that is unsupported
by the EVIDENCE.

Paraphrasing is allowed.
A clearly-labelled analogy is allowed.

Return exactly:

SUPPORTED

or

UNSUPPORTED
""".strip(),

            f"""
EVIDENCE:
{evidence_text}

ANSWER:
{answer}
""".strip(),

            max_new_tokens=8,
        )

        return (
            verdict.strip().upper()
            == "SUPPORTED"
        )
