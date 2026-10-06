import torch
from transformers import (
    AutoTokenizer,
    AutoModelForSeq2SeqLM,
)

MODEL = "google/flan-t5-base"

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

model = AutoModelForSeq2SeqLM.from_pretrained(
    MODEL
).to(device)

model.eval()


def generate(prompt):
    inputs = tokenizer(
        prompt,
        return_tensors="pt",
        truncation=True,
        max_length=1024,
    ).to(device)

    with torch.no_grad():
        output = model.generate(
            **inputs,
            max_new_tokens=220,
            num_beams=5,
            do_sample=False,
            repetition_penalty=1.18,
            no_repeat_ngram_size=3,
        )

    return tokenizer.decode(
        output[0],
        skip_special_tokens=True,
    )


tests = [
    {
        "title": "1. EXPLAIN IN OWN WORDS",
        "prompt": """
You are VedaBot, a Vedic learning assistant.

Explain the evidence in your own words for a beginner.

Do not merely repeat the passage.
Do not invent religious facts.
Only make claims supported by the evidence.
Explain the main idea naturally.

Evidence:
According to Satyarth Prakash Chapter 1, God has innumerable
names because His nature, attributes and activities are infinite.
One name can correspond to a particular quality or activity.
AUM is presented as the principal name of God.

Question:
What does that mean?

Answer:
""",
    },

    {
        "title": "2. SYNTHESISE MULTIPLE PASSAGES",
        "prompt": """
You are VedaBot.

Answer the user's question by combining the relevant ideas
from the evidence.

Do not copy the passages word-for-word.
Do not add unsupported religious claims.
Make the answer conversational and clear.

Evidence 1:
Yajna is described as connected with knowledge, action,
worship and cooperation.

Evidence 2:
Yajna is described as something people should continue
and not neglect.

Evidence 3:
Yajna is associated with service, generosity and good
fellowship.

Question:
Why is yajna important according to these passages?

Answer:
""",
    },

    {
        "title": "3. EXPLAIN WITH AN EXAMPLE",
        "prompt": """
You are VedaBot.

Use only the factual teaching in the evidence.
You may create a simple modern example to help explain it,
but clearly treat the example as an illustration and not
as scripture.

Evidence:
Satyarth Prakash explains that different names of God can
refer to different divine qualities or activities, while
AUM is presented as the principal name.

Question:
Can you explain that simply with an example?

Answer:
""",
    },

    {
        "title": "4. NEW TOPIC OR FOLLOW-UP",
        "prompt": """
Classify whether the NEW MESSAGE continues the previous topic
or starts a new topic.

Return only:
FOLLOW_UP
or
NEW_TOPIC

Previous topic:
Gayatri Mantra and its meaning.

New message:
What is machine learning?

Classification:
""",
    },
]

for test in tests:
    print()
    print("=" * 80)
    print(test["title"])
    print("=" * 80)

    answer = generate(
        test["prompt"].strip()
    )

    print(answer)

print()
print("=" * 80)
print("DONE")
print("=" * 80)
