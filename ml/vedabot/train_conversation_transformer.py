import json
import math
import random
import time
from dataclasses import dataclass, asdict
from pathlib import Path

import torch
import torch.nn as nn

from torch.utils.data import (
    Dataset,
    DataLoader,
)

from tokenizers import Tokenizer

from tokenizers.decoders import (
    ByteLevel as ByteLevelDecoder,
)

from tokenizers.models import BPE

from tokenizers.pre_tokenizers import (
    ByteLevel,
)

from tokenizers.trainers import (
    BpeTrainer,
)


# =========================================================
# PATHS
# =========================================================

ROOT = Path(__file__).parent

DATA_DIR = (
    ROOT
    / "data"
    / "processed"
    / "conversation_v3"
)

MODEL_DIR = (
    ROOT
    / "models"
    / "conversation_transformer"
)

MODEL_DIR.mkdir(
    parents=True,
    exist_ok=True,
)


# =========================================================
# REPRODUCIBILITY
# =========================================================

SEED = 42

random.seed(SEED)
torch.manual_seed(SEED)


# =========================================================
# SPECIAL TOKENS
# =========================================================

SPECIAL_TOKENS = [
    "<pad>",
    "<unk>",
    "<bos>",
    "<eos>",
    "<task_chat>",
    "<task_grounded>",
    "<task_normalize>",
    "<lang_en>",
    "<lang_fr>",
    "<ctx>",
    "<user>",
    "<evidence>",
]


PAD_TOKEN = "<pad>"
UNK_TOKEN = "<unk>"
BOS_TOKEN = "<bos>"
EOS_TOKEN = "<eos>"


# =========================================================
# DATA MIX
# =========================================================

STYLE_TRAIN_LIMIT = 22000
STYLE_VALID_LIMIT = 1500

# Grounded Vedic examples are much smaller than
# generic conversation data, so deliberately repeat them.
GROUNDED_REPEAT = 12

# We use part of JFLEG train data as an internal
# validation split. The official JFLEG test remains untouched.
NORMALIZATION_VALID_FRACTION = 0.12


# =========================================================
# MODEL CONFIG
# =========================================================

@dataclass
class Config:
    vocab_size: int = 8000

    d_model: int = 256
    nhead: int = 8

    num_encoder_layers: int = 3
    num_decoder_layers: int = 3

    dim_feedforward: int = 768

    dropout: float = 0.10

    max_src_len: int = 256
    max_tgt_len: int = 192

    batch_size: int = 24

    epochs: int = 5

    learning_rate: float = 3e-4

    weight_decay: float = 1e-4

    grad_clip: float = 1.0

    patience: int = 2


CFG = Config()


# =========================================================
# FILE HELPERS
# =========================================================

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


def clean_text(value):
    return " ".join(
        str(
            value or ""
        ).split()
    ).strip()


def shuffled_limit(
    rows,
    limit,
    seed,
):
    rows = list(rows)

    rng = random.Random(seed)

    rng.shuffle(rows)

    if limit is not None:
        rows = rows[:limit]

    return rows


# =========================================================
# STYLE DATA
# =========================================================

def build_style_examples(
    split,
):
    rows = read_jsonl(
        DATA_DIR
        / f"style_{split}.jsonl"
    )

    if split == "train":
        limit = STYLE_TRAIN_LIMIT
        seed = SEED
    else:
        limit = STYLE_VALID_LIMIT
        seed = SEED + 1

    rows = shuffled_limit(
        rows,
        limit,
        seed,
    )

    examples = []

    for row in rows:
        user = clean_text(
            row.get("user")
        )

        assistant = clean_text(
            row.get("assistant")
        )

        language = clean_text(
            row.get("language")
        ) or "en"

        context = [
            clean_text(item)
            for item
            in (
                row.get("context")
                or []
            )
            if clean_text(item)
        ]

        if not user:
            continue

        if not assistant:
            continue

        if language == "fr":
            lang_token = (
                "<lang_fr>"
            )
        else:
            lang_token = (
                "<lang_en>"
            )

        parts = [
            "<task_chat>",
            lang_token,
        ]

        for item in context[-4:]:
            parts.extend([
                "<ctx>",
                item,
            ])

        parts.extend([
            "<user>",
            user,
        ])

        examples.append({
            "task":
                "style",

            "source":
                " ".join(
                    parts
                ),

            "target":
                assistant,
        })

    return examples


# =========================================================
# GROUNDED VEDIC DATA
# =========================================================

def build_grounded_examples(
    split,
):
    rows = read_jsonl(
        DATA_DIR
        / f"grounded_{split}.jsonl"
    )

    examples = []

    for row in rows:
        user = clean_text(
            row.get("user")
        )

        answer = clean_text(
            row.get("assistant")
        )

        context = [
            clean_text(item)
            for item
            in (
                row.get("context")
                or []
            )
            if clean_text(item)
        ]

        if not user:
            continue

        if not answer:
            continue

        parts = [
            "<task_grounded>",
            "<lang_en>",
        ]

        for item in context[-4:]:
            parts.extend([
                "<ctx>",
                item,
            ])

        parts.extend([
            "<user>",
            user,

            "<evidence>",
            answer,
        ])

        examples.append({
            "task":
                "grounded",

            "source":
                " ".join(
                    parts
                ),

            "target":
                answer,
        })

    return examples


# =========================================================
# JFLEG NORMALIZATION DATA
# =========================================================

def build_normalization_examples():
    rows = read_jsonl(
        DATA_DIR
        / "normalization_train.jsonl"
    )

    rng = random.Random(
        SEED + 10
    )

    rng.shuffle(rows)

    cut = int(
        len(rows)
        * (
            1.0
            - NORMALIZATION_VALID_FRACTION
        )
    )

    train_rows = rows[:cut]
    valid_rows = rows[cut:]

    def convert(
        source_rows,
    ):
        output = []

        for row in source_rows:
            noisy = clean_text(
                row.get(
                    "noisy_text"
                )
            )

            corrected = clean_text(
                row.get(
                    "clean_text"
                )
            )

            if not noisy:
                continue

            if not corrected:
                continue

            output.append({
                "task":
                    "normalize",

                "source":
                    (
                        "<task_normalize> "
                        "<lang_en> "
                        "<user> "
                        f"{noisy}"
                    ),

                "target":
                    corrected,
            })

        return output

    return (
        convert(
            train_rows
        ),
        convert(
            valid_rows
        ),
    )


# =========================================================
# BUILD TRAINING MIX
# =========================================================

def build_datasets():
    style_train = (
        build_style_examples(
            "train"
        )
    )

    style_valid = (
        build_style_examples(
            "validation"
        )
    )

    grounded_train = (
        build_grounded_examples(
            "train"
        )
    )

    grounded_valid = (
        build_grounded_examples(
            "validation"
        )
    )

    (
        norm_train,
        norm_valid,
    ) = (
        build_normalization_examples()
    )

    train_examples = (
        style_train
        + norm_train
        + grounded_train
        * GROUNDED_REPEAT
    )

    valid_examples = (
        style_valid
        + norm_valid
        + grounded_valid
    )

    rng = random.Random(
        SEED + 20
    )

    rng.shuffle(
        train_examples
    )

    rng.shuffle(
        valid_examples
    )

    print(
        "TRAINING MIX"
    )

    print(
        "------------"
    )

    print(
        "Style train:",
        len(style_train),
    )

    print(
        "Normalization train:",
        len(norm_train),
    )

    print(
        "Grounded train:",
        len(grounded_train),
        "x",
        GROUNDED_REPEAT,
        "=",
        (
            len(
                grounded_train
            )
            * GROUNDED_REPEAT
        ),
    )

    print(
        "TOTAL TRAIN:",
        len(train_examples),
    )

    print()

    print(
        "VALIDATION MIX"
    )

    print(
        "--------------"
    )

    print(
        "Style validation:",
        len(style_valid),
    )

    print(
        "Normalization validation:",
        len(norm_valid),
    )

    print(
        "Grounded validation:",
        len(grounded_valid),
    )

    print(
        "TOTAL VALIDATION:",
        len(valid_examples),
    )

    print()

    return (
        train_examples,
        valid_examples,
    )


# =========================================================
# TOKENIZER
# =========================================================

def train_tokenizer(
    train_examples,
):
    tokenizer_path = (
        MODEL_DIR
        / "tokenizer.json"
    )

    tokenizer = Tokenizer(
        BPE(
            unk_token=
                UNK_TOKEN,
        )
    )

    tokenizer.pre_tokenizer = (
        ByteLevel(
            add_prefix_space=False,
        )
    )

    tokenizer.decoder = (
        ByteLevelDecoder()
    )

    trainer = BpeTrainer(
        vocab_size=
            CFG.vocab_size,

        min_frequency=2,

        special_tokens=
            SPECIAL_TOKENS,

        show_progress=True,
    )

    def iterator():
        for row in train_examples:
            yield row[
                "source"
            ]

            yield row[
                "target"
            ]

    print(
        "Training tokenizer "
        "from scratch..."
    )

    tokenizer.train_from_iterator(
        iterator(),
        trainer=trainer,
    )

    tokenizer.save(
        str(
            tokenizer_path
        )
    )

    print(
        "Tokenizer saved:",
        tokenizer_path,
    )

    print(
        "Tokenizer vocabulary:",
        tokenizer.get_vocab_size(),
    )

    print()

    return tokenizer


def load_or_train_tokenizer(
    train_examples,
):
    tokenizer_path = (
        MODEL_DIR
        / "tokenizer.json"
    )

    if tokenizer_path.exists():
        print(
            "Using existing tokenizer:",
            tokenizer_path,
        )

        print()

        return (
            Tokenizer.from_file(
                str(
                    tokenizer_path
                )
            )
        )

    return train_tokenizer(
        train_examples
    )


# =========================================================
# PYTORCH DATASET
# =========================================================

class ConversationDataset(
    Dataset
):
    def __init__(
        self,
        examples,
        tokenizer,
        max_src_len,
        max_tgt_len,
    ):
        self.examples = examples
        self.tokenizer = tokenizer

        self.max_src_len = (
            max_src_len
        )

        self.max_tgt_len = (
            max_tgt_len
        )

        self.bos_id = (
            tokenizer.token_to_id(
                BOS_TOKEN
            )
        )

        self.eos_id = (
            tokenizer.token_to_id(
                EOS_TOKEN
            )
        )

    def __len__(self):
        return len(
            self.examples
        )

    def encode_source(
        self,
        text,
    ):
        ids = (
            self.tokenizer
            .encode(
                text
            )
            .ids
        )

        ids = ids[
            :
            self.max_src_len
            - 2
        ]

        return [
            self.bos_id,
            *ids,
            self.eos_id,
        ]

    def encode_target(
        self,
        text,
    ):
        ids = (
            self.tokenizer
            .encode(
                text
            )
            .ids
        )

        ids = ids[
            :
            self.max_tgt_len
            - 2
        ]

        return [
            self.bos_id,
            *ids,
            self.eos_id,
        ]

    def __getitem__(
        self,
        index,
    ):
        row = (
            self.examples[
                index
            ]
        )

        return {
            "src":
                self.encode_source(
                    row["source"]
                ),

            "tgt":
                self.encode_target(
                    row["target"]
                ),

            "task":
                row["task"],
        }


# =========================================================
# COLLATION / PADDING
# =========================================================

def make_collate_fn(
    pad_id,
):
    def collate(
        batch,
    ):
        max_src = max(
            len(
                row["src"]
            )
            for row
            in batch
        )

        max_tgt = max(
            len(
                row["tgt"]
            )
            for row
            in batch
        )

        src = torch.full(
            (
                len(batch),
                max_src,
            ),
            pad_id,
            dtype=torch.long,
        )

        tgt = torch.full(
            (
                len(batch),
                max_tgt,
            ),
            pad_id,
            dtype=torch.long,
        )

        tasks = []

        for (
            index,
            row,
        ) in enumerate(
            batch
        ):
            src_ids = torch.tensor(
                row["src"],
                dtype=torch.long,
            )

            tgt_ids = torch.tensor(
                row["tgt"],
                dtype=torch.long,
            )

            src[
                index,
                :
                len(
                    src_ids
                ),
            ] = src_ids

            tgt[
                index,
                :
                len(
                    tgt_ids
                ),
            ] = tgt_ids

            tasks.append(
                row["task"]
            )

        return {
            "src":
                src,

            "tgt_in":
                tgt[
                    :,
                    :-1,
                ],

            "tgt_out":
                tgt[
                    :,
                    1:,
                ],

            "tasks":
                tasks,
        }

    return collate


# =========================================================
# TRANSFORMER
# =========================================================

class VedaConversationTransformer(
    nn.Module
):
    def __init__(
        self,
        vocab_size,
        pad_id,
        config,
    ):
        super().__init__()

        self.pad_id = (
            pad_id
        )

        self.config = (
            config
        )

        self.token_embedding = (
            nn.Embedding(
                vocab_size,
                config.d_model,
                padding_idx=
                    pad_id,
            )
        )

        self.src_position = (
            nn.Embedding(
                config.max_src_len,
                config.d_model,
            )
        )

        self.tgt_position = (
            nn.Embedding(
                config.max_tgt_len,
                config.d_model,
            )
        )

        self.transformer = (
            nn.Transformer(
                d_model=
                    config.d_model,

                nhead=
                    config.nhead,

                num_encoder_layers=
                    config
                    .num_encoder_layers,

                num_decoder_layers=
                    config
                    .num_decoder_layers,

                dim_feedforward=
                    config
                    .dim_feedforward,

                dropout=
                    config.dropout,

                batch_first=True,

                norm_first=True,
            )
        )

        self.output_norm = (
            nn.LayerNorm(
                config.d_model
            )
        )

        self.lm_head = (
            nn.Linear(
                config.d_model,
                vocab_size,
                bias=False,
            )
        )

        # Tie embedding and output weights.
        self.lm_head.weight = (
            self.token_embedding
            .weight
        )

    @staticmethod
    def positional_ids(
        batch_size,
        length,
        device,
    ):
        return (
            torch.arange(
                length,
                device=device,
            )
            .unsqueeze(0)
            .expand(
                batch_size,
                length,
            )
        )

    def forward(
        self,
        src,
        tgt,
    ):
        batch_size = (
            src.size(0)
        )

        src_len = (
            src.size(1)
        )

        tgt_len = (
            tgt.size(1)
        )

        src_positions = (
            self.positional_ids(
                batch_size,
                src_len,
                src.device,
            )
        )

        tgt_positions = (
            self.positional_ids(
                batch_size,
                tgt_len,
                tgt.device,
            )
        )

        src_emb = (
            self.token_embedding(
                src
            )
            +
            self.src_position(
                src_positions
            )
        )

        tgt_emb = (
            self.token_embedding(
                tgt
            )
            +
            self.tgt_position(
                tgt_positions
            )
        )

        src_padding_mask = (
            src
            == self.pad_id
        )

        tgt_padding_mask = (
            tgt
            == self.pad_id
        )

        causal_mask = (
            torch.triu(
                torch.ones(
                    (
                        tgt_len,
                        tgt_len,
                    ),
                    device=
                        tgt.device,
                    dtype=
                        torch.bool,
                ),
                diagonal=1,
            )
        )

        hidden = (
            self.transformer(
                src=
                    src_emb,

                tgt=
                    tgt_emb,

                tgt_mask=
                    causal_mask,

                src_key_padding_mask=
                    src_padding_mask,

                tgt_key_padding_mask=
                    tgt_padding_mask,

                memory_key_padding_mask=
                    src_padding_mask,
            )
        )

        hidden = (
            self.output_norm(
                hidden
            )
        )

        return (
            self.lm_head(
                hidden
            )
        )


# =========================================================
# DEVICE
# =========================================================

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


def count_parameters(
    model,
):
    return sum(
        parameter.numel()
        for parameter
        in model.parameters()
        if parameter
        .requires_grad
    )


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

    model.train(
        training
    )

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
                        CFG.grad_clip,
                    )
                )

                optimizer.step()

        non_pad = (
            (
                tgt_out
                != model.pad_id
            )
            .sum()
            .item()
        )

        total_loss += (
            loss.item()
            * non_pad
        )

        total_tokens += (
            non_pad
        )

        if (
            training
            and step % 100 == 0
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
                f"{step:>5} "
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
# GENERATION TEST
# =========================================================

@torch.no_grad()
def greedy_generate(
    model,
    tokenizer,
    source_text,
    device,
    max_new_tokens=100,
):
    model.eval()

    pad_id = (
        tokenizer
        .token_to_id(
            PAD_TOKEN
        )
    )

    bos_id = (
        tokenizer
        .token_to_id(
            BOS_TOKEN
        )
    )

    eos_id = (
        tokenizer
        .token_to_id(
            EOS_TOKEN
        )
    )

    src_ids = (
        tokenizer
        .encode(
            source_text
        )
        .ids
    )

    src_ids = src_ids[
        :
        CFG.max_src_len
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

    generated = (
        torch.tensor(
            [[bos_id]],
            dtype=torch.long,
            device=device,
        )
    )

    for _ in range(
        max_new_tokens
    ):
        logits = model(
            src,
            generated,
        )

        next_id = (
            logits[
                :,
                -1,
                :,
            ]
            .argmax(
                dim=-1,
                keepdim=True,
            )
        )

        generated = (
            torch.cat(
                [
                    generated,
                    next_id,
                ],
                dim=1,
            )
        )

        if (
            next_id.item()
            == eos_id
        ):
            break

        if (
            generated.size(1)
            >= CFG.max_tgt_len
        ):
            break

    ids = (
        generated[
            0,
            1:,
        ]
        .tolist()
    )

    if eos_id in ids:
        ids = ids[
            :
            ids.index(
                eos_id
            )
        ]

    ids = [
        token_id
        for token_id
        in ids
        if token_id
        != pad_id
    ]

    return clean_text(
        tokenizer.decode(
            ids,
            skip_special_tokens=True,
        )
    )


# =========================================================
# CHECKPOINTING
# =========================================================

def save_checkpoint(
    model,
    optimizer,
    epoch,
    val_loss,
    tokenizer,
):
    path = (
        MODEL_DIR
        / "best_model.pt"
    )

    torch.save(
        {
            "model_state":
                model.state_dict(),

            "optimizer_state":
                optimizer.state_dict(),

            "epoch":
                epoch,

            "val_loss":
                val_loss,

            "config":
                asdict(CFG),

            "vocab_size":
                tokenizer
                .get_vocab_size(),

            "special_tokens":
                SPECIAL_TOKENS,
        },
        path,
    )

    return path


# =========================================================
# MAIN
# =========================================================

def main():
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
        "VedaBot Custom "
        "Conversation Transformer"
    )

    print(
        "======================================"
    )

    print(
        "Device:",
        device,
    )

    print()

    (
        train_examples,
        valid_examples,
    ) = build_datasets()

    tokenizer = (
        load_or_train_tokenizer(
            train_examples
        )
    )

    pad_id = (
        tokenizer
        .token_to_id(
            PAD_TOKEN
        )
    )

    if pad_id is None:
        raise RuntimeError(
            "Tokenizer has no "
            "<pad> token."
        )

    train_dataset = (
        ConversationDataset(
            train_examples,
            tokenizer,
            CFG.max_src_len,
            CFG.max_tgt_len,
        )
    )

    valid_dataset = (
        ConversationDataset(
            valid_examples,
            tokenizer,
            CFG.max_src_len,
            CFG.max_tgt_len,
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
                CFG.batch_size,

            shuffle=True,

            num_workers=0,

            collate_fn=
                collate_fn,
        )
    )

    valid_loader = (
        DataLoader(
            valid_dataset,

            batch_size=
                CFG.batch_size,

            shuffle=False,

            num_workers=0,

            collate_fn=
                collate_fn,
        )
    )

    model = (
        VedaConversationTransformer(
            vocab_size=
                tokenizer
                .get_vocab_size(),

            pad_id=
                pad_id,

            config=
                CFG,
        )
        .to(
            device
        )
    )

    print(
        "Trainable parameters:",
        f"{count_parameters(model):,}",
    )

    print(
        "Train batches:",
        len(train_loader),
    )

    print(
        "Validation batches:",
        len(valid_loader),
    )

    print()

    criterion = (
        nn.CrossEntropyLoss(
            ignore_index=
                pad_id,

            label_smoothing=
                0.05,
        )
    )

    optimizer = (
        torch.optim.AdamW(
            model.parameters(),

            lr=
                CFG.learning_rate,

            weight_decay=
                CFG.weight_decay,
        )
    )

    best_val = (
        math.inf
    )

    no_improvement = 0

    history = []

    for epoch in range(
        1,
        CFG.epochs + 1,
    ):
        start = (
            time.time()
        )

        print(
            f"EPOCH "
            f"{epoch}/"
            f"{CFG.epochs}"
        )

        print(
            "-" * 40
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

        val_loss = (
            run_epoch(
                model,
                valid_loader,
                criterion,
                device,
                optimizer=None,
            )
        )

        elapsed = (
            time.time()
            - start
        )

        history.append({
            "epoch":
                epoch,

            "train_loss":
                train_loss,

            "validation_loss":
                val_loss,

            "seconds":
                elapsed,
        })

        print(
            f"Train loss: "
            f"{train_loss:.4f}"
        )

        print(
            f"Validation loss: "
            f"{val_loss:.4f}"
        )

        print(
            f"Epoch time: "
            f"{elapsed / 60:.1f} min"
        )

        if (
            val_loss
            < best_val
        ):
            best_val = (
                val_loss
            )

            no_improvement = 0

            path = (
                save_checkpoint(
                    model,
                    optimizer,
                    epoch,
                    val_loss,
                    tokenizer,
                )
            )

            print(
                "Saved new "
                "best model:",
                path,
            )

        else:
            no_improvement += 1

            print(
                "No validation "
                "improvement:",
                no_improvement,
                "/",
                CFG.patience,
            )

        print()

        samples = [
            (
                "<task_chat> "
                "<lang_en> "
                "<user> hello"
            ),

            (
                "<task_normalize> "
                "<lang_en> "
                "<user> "
                "what does it mena"
            ),

            (
                "<task_grounded> "
                "<lang_en> "
                "<user> "
                "what does gayatri mantra mean "
                "<evidence> "
                "The meaning must come only "
                "from retrieved verified evidence."
            ),
        ]

        for prompt in samples:
            generated = (
                greedy_generate(
                    model,
                    tokenizer,
                    prompt,
                    device,
                    max_new_tokens=80,
                )
            )

            print(
                "SAMPLE INPUT:"
            )

            print(
                prompt
            )

            print(
                "SAMPLE OUTPUT:"
            )

            print(
                generated
            )

            print()

        if (
            no_improvement
            >= CFG.patience
        ):
            print(
                "Early stopping."
            )

            break

    history_path = (
        MODEL_DIR
        / "training_history.json"
    )

    with history_path.open(
        "w",
        encoding="utf-8",
    ) as f:

        json.dump(
            {
                "config":
                    asdict(CFG),

                "history":
                    history,

                "best_validation_loss":
                    best_val,
            },
            f,
            indent=2,
        )

    print()

    print(
        "TRAINING COMPLETE"
    )

    print(
        "Best validation loss:",
        f"{best_val:.4f}",
    )

    print(
        "Model folder:",
        MODEL_DIR,
    )


if __name__ == "__main__":
    main()