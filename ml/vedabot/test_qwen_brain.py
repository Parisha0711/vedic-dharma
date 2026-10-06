import torch
from transformers import (
    AutoTokenizer,
    AutoModelForCausalLM,
)

MODEL = "Qwen/Qwen2.5-1.5B-Instruct"

device = (
    "mps"
    if torch.backends.mps.is_available()
    else "cpu"
)

print("Loading:", MODEL)
print("Device:", device)

tokenizer = AutoTokenizer.from_pretrained(
    MODEL
)

model = AutoModelForCausalLM.from_pretrained(
    MODEL,
    torch_dtype=torch.float16,
)

model = model.to(device)
model.eval()


def ask(system, user):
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

    text = tokenizer.apply_chat_template(
        messages,
        tokenize=False,
        add_generation_prompt=True,
    )

    inputs = tokenizer(
        text,
        return_tensors="pt",
        truncation=True,
        max_length=2048,
    ).to(device)

    with torch.no_grad():
        output = model.generate(
            **inputs,
            max_new_tokens=240,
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


SYSTEM = """
You are VedaBot, a conversational Vedic learning assistant.

Rules:
- Use only the supplied evidence for factual Vedic claims.
- Never invent a scripture, mantra, quotation, source or doctrine.
- Explain ideas naturally instead of copying passages.
- You may create simple analogies or examples if you clearly treat them as illustrations.
- Distinguish a primary Vedic source from commentary such as Satyarth Prakash.
- If the evidence is insufficient, say so.
- Answer in clear conversational English.
""".strip()


tests = [
    (
        "1. EXPLAIN NATURALLY",
        """
EVIDENCE:
Satyarth Prakash Chapter 1 states that God has innumerable
names because His nature, attributes and activities are infinite.
One name can correspond to a particular quality or activity.
AUM is presented as the principal name of God.

QUESTION:
What does that mean? Explain it to me naturally.
""",
    ),

    (
        "2. MULTI-PASSAGE SYNTHESIS",
        """
EVIDENCE 1:
Yajna is connected with knowledge, action, worship
and cooperation.

EVIDENCE 2:
Yajna is something people should continue and not neglect.

EVIDENCE 3:
Yajna is associated with service, generosity and
good fellowship.

QUESTION:
Why is yajna important according to these passages?
Do not simply list the passages. Combine their ideas.
""",
    ),

    (
        "3. MODERN EXAMPLE",
        """
EVIDENCE:
Satyarth Prakash explains that different names of God can
refer to different divine qualities or activities, while AUM
is presented as the principal name.

QUESTION:
Explain that simply and give me a modern example.
Make clear that the example is only an illustration,
not scripture.
""",
    ),

    (
        "4. FOLLOW-UP EXPLANATION",
        """
PREVIOUS ANSWER:
According to Satyarth Prakash, God has innumerable names
because His attributes and activities are infinite.

EVIDENCE:
One name may express one particular attribute or activity.
AUM is described as the principal name of God.

USER:
Wait, what does that actually mean??
""",
    ),
]


for title, prompt in tests:

    print()
    print("=" * 80)
    print(title)
    print("=" * 80)

    answer = ask(
        SYSTEM,
        prompt.strip(),
    )

    print(answer)


print()
print("=" * 80)
print("5. TOPIC SWITCH")
print("=" * 80)

classification = ask(
    """
Classify whether the new user message continues the previous
topic or starts a clearly different topic.

Return exactly one label:
FOLLOW_UP
NEW_TOPIC
""".strip(),

    """
Previous topic:
Gayatri Mantra, its source and meaning.

New user message:
What is machine learning?
""".strip(),
)

print(classification)

print()
print("=" * 80)
print("DONE")
print("=" * 80)
