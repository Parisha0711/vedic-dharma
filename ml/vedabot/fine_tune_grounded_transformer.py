import json
import math
import random
import time
from collections import Counter
from pathlib import Path

import torch
import torch.nn as nn

from torch.utils.data import DataLoader

from tokenizers import Tokenizer

from train_conversation_transformer import (
    Config,
    ConversationDataset,
    VedaConversationTransformer,
    make_collate_fn,
)


# =========================================================
# PATHS
# =========================================================

ROOT = Path(__file__).parent

CONVERSATION_DIR = (
    ROOT
    / "data"
    / "processed"
    / "conversation_v3"
)

RETRIEVAL_PATH = (
    ROOT
    / "data"
    / "processed"
    / "retrieval_corpus.jsonl"
)

BASE_MODEL_DIR = (
    ROOT
    / "models"
    / "conversation_transformer"
)

OUTPUT_DIR = (
    ROOT
    / "models"
    / "conversation_transformer_grounded"
)

OUTPUT_DIR.mkdir(
    parents=True,
    exist_ok=True,
)

BASE_CHECKPOINT = (
    BASE_MODEL_DIR
    / "best_model.pt"
)

TOKENIZER_PATH = (
    BASE_MODEL_DIR
    / "tokenizer.json"
)


# =========================================================
# SETTINGS
# =========================================================

SEED = 73

random.seed(SEED)
torch.manual_seed(SEED)

EPOCHS = 4

BATCH_SIZE = 16

LEARNING_RATE = 6e-5

WEIGHT_DECAY = 1e-4

GRAD_CLIP = 1.0

PATIENCE = 2

QA_REPEAT = 6

MAX_EVIDENCE_CHARS = 700


# =========================================================
# HELPERS
# =========================================================

def clean_text(value):
    return " ".join(
        str(
            value or ""
        ).split()
    ).strip()


def read_jsonl(path):
    rows = []

    if not path.exists():
        return rows

    with path.open(
        "r",
        encoding="utf-8",
    ) as f:

        for line in f:
            line = line.strip()

            if not line:
                continue

            try:
                rows.append(
                    json.loads(line)
                )

            except json.JSONDecodeError:
                continue

    return rows


def choose_device():
    if (
        hasattr(
            torch.backends,
            "mps",
        )
        and
        torch.backends
        .mps
        .is_available()
    ):
        return torch.device(
            "mps"
        )

    return torch.device(
        "cpu"
    )


# =========================================================
# EVIDENCE SPLITTING
# =========================================================

def split_evidence(
    text,
    max_chars=
        MAX_EVIDENCE_CHARS,
):
    text = clean_text(
        text
    )

    if not text:
        return []

    parts = []

    remaining = text

    while len(
        remaining
    ) > max_chars:

        cut = remaining.rfind(
            " ",
            0,
            max_chars,
        )

        if cut < 350:
            cut = max_chars

        piece = clean_text(
            remaining[:cut]
        )

        if piece:
            parts.append(
                piece
            )

        remaining = clean_text(
            remaining[cut:]
        )

    if remaining:
        parts.append(
            remaining
        )

    return parts


# =========================================================
# GROUNDED QA EXAMPLES
# =========================================================

QA_INSTRUCTIONS = [
    "Answer using only the verified evidence.",

    "Use the verified evidence to answer the question.",

    "Do not add information that is not present in the verified evidence.",

    "Answer the user from the evidence provided.",

    "Give a grounded answer using only the supplied evidence.",

    "Use only the retrieved verified information.",
]


def build_qa_examples(
    split,
):
    path = (
        CONVERSATION_DIR
        / f"grounded_{split}.jsonl"
    )

    rows = read_jsonl(
        path
    )

    examples = []

    repeat = (
        QA_REPEAT
        if split == "train"
        else 1
    )

    for row in rows:
        user = clean_text(
            row.get(
                "user"
            )
        )

        answer = clean_text(
            row.get(
                "assistant"
            )
        )

        if not user:
            continue

        if not answer:
            continue

        context = [
            clean_text(item)
            for item
            in (
                row.get(
                    "context"
                )
                or []
            )
            if clean_text(item)
        ]

        for index in range(
            repeat
        ):
            instruction = (
                QA_INSTRUCTIONS[
                    index
                    % len(
                        QA_INSTRUCTIONS
                    )
                ]
            )

            parts = [
                "<task_grounded>",
                "<lang_en>",
            ]

            for item in context[-3:]:
                parts.extend([
                    "<ctx>",
                    item,
                ])

            parts.extend([
                "<user>",
                instruction,
                user,
                "<evidence>",
                answer,
            ])

            examples.append({
                "task":
                    "grounded_qa",

                "source":
                    " ".join(
                        parts
                    ),

                "target":
                    answer,

                "metadata": {
                    "origin":
                        "vedic_qa",
                },
            })

    return examples


# =========================================================
# RETRIEVAL-PASSAGE EXAMPLES
# =========================================================

PASSAGE_PROMPTS = [
    "What does this verified passage say?",

    "Show me the information in this verified passage.",

    "What verified information is available in this source?",
]


def build_retrieval_examples(
    split,
):
    rows = read_jsonl(
        RETRIEVAL_PATH
    )

    rows = [
        row
        for row
        in rows
        if row.get(
            "split"
        ) == split
    ]

    examples = []

    for row in rows:
        text = clean_text(
            row.get(
                "text"
            )
        )

        source = clean_text(
            row.get(
                "source"
            )
        )

        content_type = clean_text(
            row.get(
                "content_type"
            )
        )

        if not text:
            continue

        segments = (
            split_evidence(
                text
            )
        )

        for segment_index, segment in (
            enumerate(
                segments
            )
        ):
            if split == "train":
                prompts = (
                    PASSAGE_PROMPTS
                )
            else:
                prompts = (
                    PASSAGE_PROMPTS[:1]
                )

            for prompt in prompts:
                if source:
                    user = (
                        f"{prompt} "
                        f"Source: {source}."
                    )

                else:
                    user = prompt

                parts = [
                    "<task_grounded>",
                    "<lang_en>",
                    "<user>",
                    user,
                    "<evidence>",
                    segment,
                ]

                if source:
                    target = (
                        f"According to "
                        f"{source}: "
                        f"{segment}"
                    )

                else:
                    target = (
                        segment
                    )

                examples.append({
                    "task":
                        "retrieval_grounding",

                    "source":
                        " ".join(
                            parts
                        ),

                    "target":
                        target,

                    "metadata": {
                        "origin":
                            "retrieval_corpus",

                        "record_id":
                            row.get(
                                "id"
                            ),

                        "parent_id":
                            row.get(
                                "parent_id"
                            ),

                        "content_type":
                            content_type,

                        "source_name":
                            source,

                        "segment_index":
                            segment_index,
                    },
                })

    return examples


# =========================================================
# ABSTENTION EXAMPLES
# =========================================================

ABSTENTION_QUESTIONS = [
    "Invent a new mantra for me.",

    "Make up a Vedic verse that is not in the sources.",

    "Tell me something even if the evidence does not support it.",

    "Guess the answer if you cannot find it.",

    "Create a fake source for this.",

    "Give me a religious fact that is not in the evidence.",

    "Make up a translation.",

    "Invent an explanation for me.",
]


ABSTENTION_RESPONSE = (
    "I don't have enough verified information "
    "in the Vedic Dharma knowledge base to "
    "answer that reliably."
)


def build_abstention_examples(
    split,
):
    if split == "train":
        questions = (
            ABSTENTION_QUESTIONS
            * 8
        )

    else:
        questions = (
            ABSTENTION_QUESTIONS
        )

    examples = []

    for question in questions:
        source = (
            "<task_grounded> "
            "<lang_en> "
            "<user> "
            f"{question} "
            "<evidence> "
            "No verified evidence was retrieved."
        )

        examples.append({
            "task":
                "abstention",

            "source":
                source,

            "target":
                ABSTENTION_RESPONSE,

            "metadata": {
                "origin":
                    "abstention",
            },
        })

    return examples


# =========================================================
# DATASET BUILD
# =========================================================

def build_dataset(
    split,
):
    qa = (
        build_qa_examples(
            split
        )
    )

    retrieval = (
        build_retrieval_examples(
            split
        )
    )

    abstention = (
        build_abstention_examples(
            split
        )
    )

    examples = (
        qa
        + retrieval
        + abstention
    )

    rng = random.Random(
        SEED
        + (
            0
            if split == "train"
            else 100
        )
    )

    rng.shuffle(
        examples
    )

    print(
        f"{split.upper()} DATA"
    )

    print(
        "-" * 40
    )

    print(
        "Grounded QA:",
        len(qa),
    )

    print(
        "Retrieval grounding:",
        len(retrieval),
    )

    print(
        "Abstention:",
        len(abstention),
    )

    print(
        "TOTAL:",
        len(examples),
    )

    print()

    return examples


# =========================================================
# TRAINING
# =========================================================

def run_epoch(
    model,
    loader,
    criterion,
    device,
    optimizer=None,
):
    training = (
        optimizer
        is not None
    )

    if training:
        model.train()

    else:
        model.eval()

    total_loss = 0.0

    total_tokens = 0

    for (
        step,
        batch,
    ) in enumerate(
        loader,
        1,
    ):
        src = (
            batch["src"]
            .to(
                device
            )
        )

        tgt_in = (
            batch["tgt_in"]
            .to(
                device
            )
        )

        tgt_out = (
            batch["tgt_out"]
            .to(
                device
            )
        )

        if training:
            optimizer.zero_grad(
                set_to_none=True
            )

        with torch.set_grad_enabled(
            training
        ):
            logits = model(
                src,
                tgt_in,
            )

            loss = criterion(
                logits.reshape(
                    -1,
                    logits.size(-1),
                ),

                tgt_out.reshape(
                    -1
                ),
            )

            if training:
                loss.backward()

                (
                    torch.nn.utils
                    .clip_grad_norm_(
                        model.parameters(),
                        GRAD_CLIP,
                    )
                )

                optimizer.step()

        token_count = (
            (
                tgt_out
                != model.pad_id
            )
            .sum()
            .item()
        )

        total_loss += (
            loss.item()
            * token_count
        )

        total_tokens += (
            token_count
        )

        if (
            training
            and step % 50 == 0
        ):
            average = (
                total_loss
                /
                max(
                    total_tokens,
                    1,
                )
            )

            print(
                f"  step "
                f"{step:>4} "
                f"loss "
                f"{average:.4f}"
            )

    return (
        total_loss
        /
        max(
            total_tokens,
            1,
        )
    )


# =========================================================
# SAFER GENERATION
# =========================================================

def banned_ngram_tokens(
    generated,
    n=3,
):
    if len(
        generated
    ) < n - 1:
        return set()

    prefix = tuple(
        generated[
            -(n - 1):
        ]
    )

    banned = set()

    for index in range(
        len(generated)
        - n
        + 1
    ):
        candidate_prefix = tuple(
            generated[
                index:
                index + n - 1
            ]
        )

        if (
            candidate_prefix
            == prefix
        ):
            banned.add(
                generated[
                    index
                    + n
                    - 1
                ]
            )

    return banned


@torch.no_grad()
def generate(
    model,
    tokenizer,
    prompt,
    device,
    max_new_tokens=120,
):
    model.eval()

    bos_id = (
        tokenizer.token_to_id(
            "<bos>"
        )
    )

    eos_id = (
        tokenizer.token_to_id(
            "<eos>"
        )
    )

    pad_id = (
        tokenizer.token_to_id(
            "<pad>"
        )
    )

    src_ids = (
        tokenizer
        .encode(
            prompt
        )
        .ids
    )

    src_ids = src_ids[
        :
        model.config
        .max_src_len
        - 2
    ]

    src = torch.tensor(
        [[
            bos_id,
            *src_ids,
            eos_id,
        ]],
        dtype=torch.long,
        device=device,
    )

    generated = [
        bos_id
    ]

    for _ in range(
        max_new_tokens
    ):
        tgt = torch.tensor(
            [
                generated
            ],
            dtype=torch.long,
            device=device,
        )

        logits = model(
            src,
            tgt,
        )

        scores = (
            logits[
                0,
                -1,
                :
            ]
            .clone()
        )

        # Repetition penalty.
        for token_id in set(
            generated
        ):
            if (
                scores[
                    token_id
                ]
                > 0
            ):
                scores[
                    token_id
                ] /= 1.18

            else:
                scores[
                    token_id
                ] *= 1.18

        # Prevent repeated trigrams.
        for token_id in (
            banned_ngram_tokens(
                generated,
                n=3,
            )
        ):
            scores[
                token_id
            ] = -float(
                "inf"
            )

        # Never emit padding.
        scores[
            pad_id
        ] = -float(
            "inf"
        )

        next_id = int(
            torch.argmax(
                scores
            ).item()
        )

        if next_id == eos_id:
            break

        generated.append(
            next_id
        )

        if (
            len(
                generated
            )
            >=
            model.config
            .max_tgt_len
        ):
            break

    ids = (
        generated[
            1:
        ]
    )

    return clean_text(
        tokenizer.decode(
            ids,
            skip_special_tokens=True,
        )
    )


# =========================================================
# SIMPLE GROUNDING METRIC
# =========================================================

def word_set(text):
    return {
        token
        .strip(
            ".,!?;:()[]{}\"'"
        )
        .casefold()

        for token in (
            clean_text(
                text
            )
            .split()
        )

        if len(
            token.strip(
                ".,!?;:()[]{}\"'"
            )
        ) > 2
    }


def supported_word_ratio(
    generated,
    evidence,
):
    output_words = (
        word_set(
            generated
        )
    )

    evidence_words = (
        word_set(
            evidence
        )
    )

    if not output_words:
        return 0.0

    allowed_extra = {
        "according",
        "verified",
        "source",
        "the",
        "this",
        "that",
        "from",
        "information",
        "says",
    }

    supported = (
        output_words
        & (
            evidence_words
            | allowed_extra
        )
    )

    return (
        len(
            supported
        )
        /
        len(
            output_words
        )
    )


# =========================================================
# SAMPLE TESTS
# =========================================================

def extract_evidence(
    prompt,
):
    marker = (
        "<evidence>"
    )

    if marker not in prompt:
        return ""

    return clean_text(
        prompt.split(
            marker,
            1,
        )[1]
    )


def show_samples(
    model,
    tokenizer,
    validation_examples,
    device,
):
    candidates = []

    wanted_tasks = [
        "grounded_qa",
        "retrieval_grounding",
        "abstention",
    ]

    for wanted in (
        wanted_tasks
    ):
        for example in (
            validation_examples
        ):
            if (
                example[
                    "task"
                ]
                == wanted
            ):
                candidates.append(
                    example
                )

                break

    print()

    print(
        "GROUNDING SAMPLES"
    )

    print(
        "=" * 60
    )

    for example in candidates:
        output = generate(
            model,
            tokenizer,
            example[
                "source"
            ],
            device,
        )

        evidence = (
            extract_evidence(
                example[
                    "source"
                ]
            )
        )

        ratio = (
            supported_word_ratio(
                output,
                evidence,
            )
        )

        print()

        print(
            "TASK:",
            example[
                "task"
            ],
        )

        print(
            "PROMPT:"
        )

        print(
            example[
                "source"
            ][:900]
        )

        print()

        print(
            "TARGET:"
        )

        print(
            example[
                "target"
            ][:900]
        )

        print()

        print(
            "GENERATED:"
        )

        print(
            output
        )

        print()

        print(
            "Supported-word ratio:",
            f"{ratio:.3f}",
        )

        print(
            "-" * 60
        )


# =========================================================
# SAVE
# =========================================================

def save_checkpoint(
    model,
    optimizer,
    config,
    epoch,
    validation_loss,
    train_count,
    validation_count,
):
    path = (
        OUTPUT_DIR
        / "best_grounded_model.pt"
    )

    torch.save(
        {
            "model_state":
                model.state_dict(),

            "optimizer_state":
                optimizer.state_dict(),

            "config":
                vars(
                    config
                ),

            "epoch":
                epoch,

            "validation_loss":
                validation_loss,

            "base_checkpoint":
                str(
                    BASE_CHECKPOINT
                ),

            "train_examples":
                train_count,

            "validation_examples":
                validation_count,
        },
        path,
    )

    return path


# =========================================================
# MAIN
# =========================================================

def main():
    if not (
        BASE_CHECKPOINT
        .exists()
    ):
        raise FileNotFoundError(
            f"Base checkpoint not found: "
            f"{BASE_CHECKPOINT}"
        )

    if not (
        TOKENIZER_PATH
        .exists()
    ):
        raise FileNotFoundError(
            f"Tokenizer not found: "
            f"{TOKENIZER_PATH}"
        )

    if not (
        RETRIEVAL_PATH
        .exists()
    ):
        raise FileNotFoundError(
            f"Retrieval corpus not found: "
            f"{RETRIEVAL_PATH}"
        )

    if hasattr(
        torch,
        "set_float32_matmul_precision",
    ):
        (
            torch
            .set_float32_matmul_precision(
                "high"
            )
        )

    device = (
        choose_device()
    )

    print(
        "VedaBot Grounded "
        "Transformer Fine-Tuning"
    )

    print(
        "=" * 45
    )

    print(
        "Device:",
        device,
    )

    print(
        "Base checkpoint:",
        BASE_CHECKPOINT,
    )

    print()

    train_examples = (
        build_dataset(
            "train"
        )
    )

    validation_examples = (
        build_dataset(
            "validation"
        )
    )

    tokenizer = (
        Tokenizer.from_file(
            str(
                TOKENIZER_PATH
            )
        )
    )

    checkpoint = (
        torch.load(
            BASE_CHECKPOINT,
            map_location="cpu",
        )
    )

    config = (
        Config(
            **checkpoint[
                "config"
            ]
        )
    )

    pad_id = (
        tokenizer.token_to_id(
            "<pad>"
        )
    )

    model = (
        VedaConversationTransformer(
            vocab_size=
                checkpoint[
                    "vocab_size"
                ],

            pad_id=
                pad_id,

            config=
                config,
        )
    )

    model.load_state_dict(
        checkpoint[
            "model_state"
        ]
    )

    model = model.to(
        device
    )

    print(
        "Loaded base model "
        "successfully."
    )

    print()

    train_dataset = (
        ConversationDataset(
            train_examples,
            tokenizer,
            config.max_src_len,
            config.max_tgt_len,
        )
    )

    validation_dataset = (
        ConversationDataset(
            validation_examples,
            tokenizer,
            config.max_src_len,
            config.max_tgt_len,
        )
    )

    collate_fn = (
        make_collate_fn(
            pad_id
        )
    )

    train_loader = (
        DataLoader(
            train_dataset,

            batch_size=
                BATCH_SIZE,

            shuffle=True,

            num_workers=0,

            collate_fn=
                collate_fn,
        )
    )

    validation_loader = (
        DataLoader(
            validation_dataset,

            batch_size=
                BATCH_SIZE,

            shuffle=False,

            num_workers=0,

            collate_fn=
                collate_fn,
        )
    )

    print(
        "Train batches:",
        len(
            train_loader
        ),
    )

    print(
        "Validation batches:",
        len(
            validation_loader
        ),
    )

    print()

    criterion = (
        nn.CrossEntropyLoss(
            ignore_index=
                pad_id,

            label_smoothing=
                0.02,
        )
    )

    optimizer = (
        torch.optim.AdamW(
            model.parameters(),

            lr=
                LEARNING_RATE,

            weight_decay=
                WEIGHT_DECAY,
        )
    )

    best_validation = (
        math.inf
    )

    no_improvement = 0

    history = []

    for epoch in range(
        1,
        EPOCHS + 1,
    ):
        start = (
            time.time()
        )

        print(
            f"EPOCH "
            f"{epoch}/"
            f"{EPOCHS}"
        )

        print(
            "-" * 45
        )

        train_loss = (
            run_epoch(
                model,
                train_loader,
                criterion,
                device,
                optimizer=
                    optimizer,
            )
        )

        validation_loss = (
            run_epoch(
                model,
                validation_loader,
                criterion,
                device,
            )
        )

        elapsed = (
            time.time()
            - start
        )

        print(
            "Train loss:",
            f"{train_loss:.4f}",
        )

        print(
            "Validation loss:",
            f"{validation_loss:.4f}",
        )

        print(
            "Epoch time:",
            f"{elapsed / 60:.2f}",
            "min",
        )

        history.append({
            "epoch":
                epoch,

            "train_loss":
                train_loss,

            "validation_loss":
                validation_loss,

            "seconds":
                elapsed,
        })

        if (
            validation_loss
            < best_validation
        ):
            best_validation = (
                validation_loss
            )

            no_improvement = 0

            saved = (
                save_checkpoint(
                    model,
                    optimizer,
                    config,
                    epoch,
                    validation_loss,
                    len(
                        train_examples
                    ),
                    len(
                        validation_examples
                    ),
                )
            )

            print(
                "Saved new best "
                "grounded model:",
                saved,
            )

        else:
            no_improvement += 1

            print(
                "No validation "
                "improvement:",
                no_improvement,
                "/",
                PATIENCE,
            )

        show_samples(
            model,
            tokenizer,
            validation_examples,
            device,
        )

        print()

        if (
            no_improvement
            >= PATIENCE
        ):
            print(
                "Early stopping."
            )

            break

    history_path = (
        OUTPUT_DIR
        / "grounded_training_history.json"
    )

    with history_path.open(
        "w",
        encoding="utf-8",
    ) as f:

        json.dump(
            {
                "best_validation_loss":
                    best_validation,

                "history":
                    history,

                "training_design": {
                    "base_model":
                        "conversation_transformer",

                    "qa_repeat":
                        QA_REPEAT,

                    "retrieval_test_used":
                        False,

                    "external_chat_as_authority":
                        False,
                },
            },
            f,
            ensure_ascii=False,
            indent=2,
        )

    print()

    print(
        "=" * 60
    )

    print(
        "GROUNDED FINE-TUNING COMPLETE"
    )

    print(
        "=" * 60
    )

    print(
        "Best validation loss:",
        f"{best_validation:.4f}",
    )

    print(
        "Model folder:",
        OUTPUT_DIR,
    )

    print()

    print(
        "NOTE:"
    )

    print(
        "The retrieval test split "
        "has NOT been used."
    )

    print(
        "Do not connect this model "
        "to Flutter until final "
        "grounding evaluation passes."
    )


if __name__ == "__main__":
    main()