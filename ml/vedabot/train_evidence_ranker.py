import json
import math
import random
import time
from dataclasses import dataclass, asdict
from pathlib import Path

import numpy as np

import torch
import torch.nn as nn

from torch.utils.data import (
    Dataset,
    DataLoader,
)

from tokenizers import Tokenizer

from sklearn.feature_extraction.text import (
    TfidfVectorizer,
)

from sklearn.metrics.pairwise import (
    cosine_similarity,
)


# =========================================================
# PATHS
# =========================================================

ROOT = Path(__file__).parent

CONVERSATION_DIR = (
    ROOT
    / "data"
    / "processed"
    / "conversation_v3_clean"
)

RETRIEVAL_PATH = (
    ROOT
    / "data"
    / "processed"
    / "retrieval_corpus.jsonl"
)

TOKENIZER_PATH = (
    ROOT
    / "models"
    / "conversation_transformer"
    / "tokenizer.json"
)

BASE_CHECKPOINT = (
    ROOT
    / "models"
    / "conversation_transformer"
    / "best_model.pt"
)

OUTPUT_DIR = (
    ROOT
    / "models"
    / "evidence_ranker_clean"
)

OUTPUT_DIR.mkdir(
    parents=True,
    exist_ok=True,
)


# =========================================================
# SETTINGS
# =========================================================

SEED = 91

random.seed(SEED)
np.random.seed(SEED)
torch.manual_seed(SEED)


@dataclass
class RankerConfig:
    d_model: int = 256

    nhead: int = 8

    layers: int = 2

    feedforward: int = 768

    dropout: float = 0.10

    max_length: int = 256

    batch_size: int = 12

    epochs: int = 12

    learning_rate: float = 1e-4

    weight_decay: float = 1e-4

    grad_clip: float = 1.0

    candidates_per_group: int = 6

    groups_per_query: int = 4

    patience: int = 3


CFG = RankerConfig()


# =========================================================
# HELPERS
# =========================================================

def clean_text(value):
    return " ".join(
        str(
            value or ""
        ).split()
    ).strip()


def normalise_key(value):
    return (
        clean_text(
            value
        )
        .casefold()
    )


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
                    json.loads(
                        line
                    )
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
# CANDIDATE POOL
# =========================================================

def build_candidate_pool(
    split,
):
    candidates = []

    grounded_path = (
        CONVERSATION_DIR
        / f"grounded_{split}.jsonl"
    )

    grounded = read_jsonl(
        grounded_path
    )

    for row in grounded:
        answer = clean_text(
            row.get(
                "assistant"
            )
        )

        if answer:
            candidates.append({
                "text":
                    answer,

                "origin":
                    "grounded_qa",

                "id":
                    row.get(
                        "id"
                    ),

                "source_id":
                    (
                        row.get(
                            "metadata"
                        )
                        or {}
                    ).get(
                        "source_id"
                    ),
            })

    retrieval = read_jsonl(
        RETRIEVAL_PATH
    )

    for row in retrieval:
        if (
            row.get(
                "split"
            )
            != split
        ):
            continue

        text = clean_text(
            row.get(
                "text"
            )
        )

        if not text:
            continue

        candidates.append({
            "text":
                text,

            "origin":
                "retrieval",

            "id":
                row.get(
                    "id"
                ),

            "source_id":
                row.get(
                    "parent_id"
                ),

            "source":
                row.get(
                    "source"
                ),

            "content_type":
                row.get(
                    "content_type"
                ),
        })

    # Remove duplicate text.
    unique = {}

    for row in candidates:
        key = normalise_key(
            row["text"]
        )

        if not key:
            continue

        if key not in unique:
            unique[
                key
            ] = row

    return list(
        unique.values()
    )


# =========================================================
# HARD-NEGATIVE MINING
# =========================================================

class HardNegativeMiner:
    def __init__(
        self,
        candidates,
    ):
        self.candidates = (
            candidates
        )

        self.texts = [
            row["text"]
            for row
            in candidates
        ]

        self.vectorizer = (
            TfidfVectorizer(
                lowercase=True,

                strip_accents=
                    "unicode",

                analyzer=
                    "char_wb",

                ngram_range=
                    (3, 5),

                min_df=1,

                max_features=
                    50000,
            )
        )

        self.matrix = (
            self.vectorizer
            .fit_transform(
                self.texts
            )
        )

    def find(
        self,
        question,
        positive_text,
        count=20,
    ):
        question_vector = (
            self.vectorizer
            .transform([
                question
            ])
        )

        scores = (
            cosine_similarity(
                question_vector,
                self.matrix,
            )[0]
        )

        order = (
            np.argsort(
                -scores
            )
        )

        positive_key = (
            normalise_key(
                positive_text
            )
        )

        results = []

        for index in order:
            candidate = (
                self.candidates[
                    int(index)
                ]
            )

            if (
                normalise_key(
                    candidate[
                        "text"
                    ]
                )
                == positive_key
            ):
                continue

            results.append({
                **candidate,

                "tfidf_score":
                    float(
                        scores[
                            index
                        ]
                    ),
            })

            if (
                len(results)
                >= count
            ):
                break

        return results


# =========================================================
# GROUP CREATION
# =========================================================

def build_groups(
    split,
):
    qa_path = (
        CONVERSATION_DIR
        / f"grounded_{split}.jsonl"
    )

    qa_rows = read_jsonl(
        qa_path
    )

    pool = build_candidate_pool(
        split
    )

    miner = (
        HardNegativeMiner(
            pool
        )
    )

    pool_texts = [
        row["text"]
        for row in pool
    ]

    groups = []

    group_repeats = (
        CFG.groups_per_query
        if split == "train"
        else 1
    )

    for (
        question_index,
        row,
    ) in enumerate(
        qa_rows
    ):
        question = clean_text(
            row.get(
                "user"
            )
        )

        positive = clean_text(
            row.get(
                "assistant"
            )
        )

        if not question:
            continue

        if not positive:
            continue

        hard_negatives = (
            miner.find(
                question=
                    question,

                positive_text=
                    positive,

                count=25,
            )
        )

        hard_texts = [
            item["text"]
            for item
            in hard_negatives
        ]

        positive_key = (
            normalise_key(
                positive
            )
        )

        random_pool = [
            text
            for text
            in pool_texts
            if normalise_key(
                text
            )
            != positive_key
        ]

        for repeat in range(
            group_repeats
        ):
            rng = random.Random(
                SEED
                + question_index
                * 100
                + repeat
            )

            negatives = []

            # Different slice each repetition.
            start = (
                repeat * 3
            )

            selected_hard = (
                hard_texts[
                    start:
                    start + 4
                ]
            )

            for text in (
                selected_hard
            ):
                if text not in negatives:
                    negatives.append(
                        text
                    )

            while (
                len(negatives)
                <
                CFG
                .candidates_per_group
                - 1
                and random_pool
            ):
                text = (
                    rng.choice(
                        random_pool
                    )
                )

                if (
                    text
                    not in negatives
                ):
                    negatives.append(
                        text
                    )

            negatives = negatives[
                :
                CFG
                .candidates_per_group
                - 1
            ]

            if len(
                negatives
            ) < (
                CFG
                .candidates_per_group
                - 1
            ):
                continue

            candidates = [
                positive,
                *negatives,
            ]

            # Positive is always index 0 during
            # dataset creation. Dataset will shuffle
            # candidate order later.
            groups.append({
                "question":
                    question,

                "candidates":
                    candidates,

                "positive_index":
                    0,

                "metadata":
                    row.get(
                        "metadata"
                    )
                    or {},
            })

    print(
        split.upper(),
        "questions:",
        len(
            qa_rows
        ),
    )

    print(
        split.upper(),
        "candidate pool:",
        len(
            pool
        ),
    )

    print(
        split.upper(),
        "ranking groups:",
        len(
            groups
        ),
    )

    print()

    return groups


# =========================================================
# DATASET
# =========================================================

class RankingDataset(
    Dataset
):
    def __init__(
        self,
        groups,
        tokenizer,
        max_length,
        shuffle_candidates,
    ):
        self.groups = groups

        self.tokenizer = (
            tokenizer
        )

        self.max_length = (
            max_length
        )

        self.shuffle_candidates = (
            shuffle_candidates
        )

        self.bos_id = (
            tokenizer.token_to_id(
                "<bos>"
            )
        )

        self.eos_id = (
            tokenizer.token_to_id(
                "<eos>"
            )
        )

    def __len__(self):
        return len(
            self.groups
        )

    def encode_pair(
        self,
        question,
        candidate,
    ):
        text = (
            "<user> "
            f"{question} "
            "<evidence> "
            f"{candidate}"
        )

        ids = (
            self.tokenizer
            .encode(
                text
            )
            .ids
        )

        ids = ids[
            :
            self.max_length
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
            self.groups[
                index
            ]
        )

        candidates = list(
            row[
                "candidates"
            ]
        )

        positive_text = (
            candidates[
                row[
                    "positive_index"
                ]
            ]
        )

        if (
            self.shuffle_candidates
        ):
            rng = random.Random(
                SEED
                + index
                + random.randint(
                    0,
                    100000,
                )
            )

            rng.shuffle(
                candidates
            )

        positive_index = (
            candidates.index(
                positive_text
            )
        )

        encoded = [
            self.encode_pair(
                row["question"],
                candidate,
            )
            for candidate
            in candidates
        ]

        return {
            "pairs":
                encoded,

            "label":
                positive_index,

            "question":
                row[
                    "question"
                ],

            "candidates":
                candidates,
        }


# =========================================================
# COLLATION
# =========================================================

def make_collate_fn(
    pad_id,
):
    def collate(
        batch,
    ):
        batch_size = (
            len(batch)
        )

        candidate_count = (
            len(
                batch[0][
                    "pairs"
                ]
            )
        )

        max_length = max(
            len(pair)

            for row in batch

            for pair in (
                row[
                    "pairs"
                ]
            )
        )

        input_ids = torch.full(
            (
                batch_size,
                candidate_count,
                max_length,
            ),
            pad_id,
            dtype=torch.long,
        )

        labels = torch.zeros(
            batch_size,
            dtype=torch.long,
        )

        questions = []

        candidates = []

        for (
            batch_index,
            row,
        ) in enumerate(
            batch
        ):
            labels[
                batch_index
            ] = row[
                "label"
            ]

            questions.append(
                row[
                    "question"
                ]
            )

            candidates.append(
                row[
                    "candidates"
                ]
            )

            for (
                candidate_index,
                pair,
            ) in enumerate(
                row[
                    "pairs"
                ]
            ):
                pair_tensor = (
                    torch.tensor(
                        pair,
                        dtype=
                            torch.long,
                    )
                )

                input_ids[
                    batch_index,
                    candidate_index,
                    :
                    len(
                        pair
                    ),
                ] = (
                    pair_tensor
                )

        return {
            "input_ids":
                input_ids,

            "labels":
                labels,

            "questions":
                questions,

            "candidates":
                candidates,
        }

    return collate


# =========================================================
# MODEL
# =========================================================

class EvidenceRanker(
    nn.Module
):
    def __init__(
        self,
        vocab_size,
        pad_id,
        config,
        initial_embedding=None,
    ):
        super().__init__()

        self.pad_id = (
            pad_id
        )

        self.config = (
            config
        )

        self.embedding = (
            nn.Embedding(
                vocab_size,
                config.d_model,
                padding_idx=
                    pad_id,
            )
        )

        if (
            initial_embedding
            is not None
            and
            initial_embedding.shape
            ==
            self.embedding
            .weight
            .shape
        ):
            with torch.no_grad():
                self.embedding.weight.copy_(
                    initial_embedding
                )

        self.position = (
            nn.Embedding(
                config.max_length,
                config.d_model,
            )
        )

        encoder_layer = (
            nn.TransformerEncoderLayer(
                d_model=
                    config.d_model,

                nhead=
                    config.nhead,

                dim_feedforward=
                    config
                    .feedforward,

                dropout=
                    config.dropout,

                batch_first=True,

                norm_first=True,

                activation=
                    "gelu",
            )
        )

        self.encoder = (
            nn.TransformerEncoder(
                encoder_layer,

                num_layers=
                    config.layers,
            )
        )

        self.norm = (
            nn.LayerNorm(
                config.d_model
            )
        )

        self.scorer = (
            nn.Sequential(
                nn.Linear(
                    config.d_model,
                    config.d_model
                    // 2,
                ),

                nn.GELU(),

                nn.Dropout(
                    config.dropout
                ),

                nn.Linear(
                    config.d_model
                    // 2,
                    1,
                ),
            )
        )

    def forward(
        self,
        input_ids,
    ):
        # input_ids:
        # [batch, candidates, sequence]

        batch_size = (
            input_ids.size(0)
        )

        candidate_count = (
            input_ids.size(1)
        )

        sequence_length = (
            input_ids.size(2)
        )

        flat = (
            input_ids.reshape(
                batch_size
                * candidate_count,
                sequence_length,
            )
        )

        positions = (
            torch.arange(
                sequence_length,
                device=
                    flat.device,
            )
            .unsqueeze(0)
            .expand(
                flat.size(0),
                sequence_length,
            )
        )

        hidden = (
            self.embedding(
                flat
            )
            +
            self.position(
                positions
            )
        )

        padding_mask = (
            flat
            == self.pad_id
        )

        hidden = (
            self.encoder(
                hidden,

                src_key_padding_mask=
                    padding_mask,
            )
        )

        valid_mask = (
            ~padding_mask
        ).unsqueeze(
            -1
        )

        masked_hidden = (
            hidden
            * valid_mask
        )

        lengths = (
            valid_mask
            .sum(
                dim=1
            )
            .clamp(
                min=1
            )
        )

        pooled = (
            masked_hidden
            .sum(
                dim=1
            )
            / lengths
        )

        pooled = (
            self.norm(
                pooled
            )
        )

        scores = (
            self.scorer(
                pooled
            )
            .squeeze(
                -1
            )
        )

        return scores.reshape(
            batch_size,
            candidate_count,
        )


# =========================================================
# METRICS
# =========================================================

def ranking_metrics(
    scores,
    labels,
):
    order = (
        torch.argsort(
            scores,
            dim=1,
            descending=True,
        )
    )

    top1 = (
        order[
            :,
            0
        ]
        == labels
    ).float()

    reciprocal = []

    for row_index in range(
        scores.size(0)
    ):
        correct = int(
            labels[
                row_index
            ].item()
        )

        ranking = (
            order[
                row_index
            ]
            .tolist()
        )

        rank = (
            ranking.index(
                correct
            )
            + 1
        )

        reciprocal.append(
            1.0
            / rank
        )

    return (
        float(
            top1.mean()
            .item()
        ),
        float(
            sum(
                reciprocal
            )
            / len(
                reciprocal
            )
        ),
    )


# =========================================================
# TRAIN / EVALUATE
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

    total_examples = 0

    top1_correct = 0

    reciprocal_sum = 0.0

    for batch in loader:
        input_ids = (
            batch[
                "input_ids"
            ]
            .to(
                device
            )
        )

        labels = (
            batch[
                "labels"
            ]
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
            scores = model(
                input_ids
            )

            loss = criterion(
                scores,
                labels,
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

        batch_size = (
            labels.size(0)
        )

        total_loss += (
            loss.item()
            * batch_size
        )

        total_examples += (
            batch_size
        )

        order = (
            torch.argsort(
                scores,
                dim=1,
                descending=True,
            )
        )

        top1_correct += int(
            (
                order[
                    :,
                    0
                ]
                == labels
            )
            .sum()
            .item()
        )

        for row_index in range(
            batch_size
        ):
            ranking = (
                order[
                    row_index
                ]
                .tolist()
            )

            correct = int(
                labels[
                    row_index
                ]
                .item()
            )

            rank = (
                ranking.index(
                    correct
                )
                + 1
            )

            reciprocal_sum += (
                1.0
                / rank
            )

    return {
        "loss":
            total_loss
            / max(
                total_examples,
                1,
            ),

        "top1":
            top1_correct
            / max(
                total_examples,
                1,
            ),

        "mrr":
            reciprocal_sum
            / max(
                total_examples,
                1,
            ),
    }


# =========================================================
# VALIDATION EXAMPLES
# =========================================================

@torch.no_grad()
def show_examples(
    model,
    dataset,
    device,
    count=3,
):
    model.eval()

    print()

    print(
        "RANKING EXAMPLES"
    )

    print(
        "=" * 70
    )

    for index in range(
        min(
            count,
            len(
                dataset
            ),
        )
    ):
        row = (
            dataset[
                index
            ]
        )

        max_length = max(
            len(pair)
            for pair
            in row[
                "pairs"
            ]
        )

        tensor = torch.full(
            (
                1,
                len(
                    row[
                        "pairs"
                    ]
                ),
                max_length,
            ),
            model.pad_id,
            dtype=torch.long,
            device=device,
        )

        for (
            candidate_index,
            pair,
        ) in enumerate(
            row[
                "pairs"
            ]
        ):
            tensor[
                0,
                candidate_index,
                :
                len(
                    pair
                ),
            ] = torch.tensor(
                pair,
                dtype=torch.long,
                device=device,
            )

        scores = (
            model(
                tensor
            )[0]
        )

        order = (
            torch.argsort(
                scores,
                descending=True,
            )
            .tolist()
        )

        print()

        print(
            "QUESTION:"
        )

        print(
            row[
                "question"
            ]
        )

        print()

        for rank, candidate_index in (
            enumerate(
                order,
                1,
            )
        ):
            marker = (
                "✅"
                if candidate_index
                == row[
                    "label"
                ]
                else "  "
            )

            score = float(
                scores[
                    candidate_index
                ]
                .item()
            )

            print(
                f"{marker} "
                f"#{rank} "
                f"score="
                f"{score:.4f}"
            )

            print(
                row[
                    "candidates"
                ][
                    candidate_index
                ][:300]
            )

            print()

        print(
            "-" * 70
        )


# =========================================================
# SAVE
# =========================================================

def save_model(
    model,
    epoch,
    metrics,
    vocab_size,
):
    path = (
        OUTPUT_DIR
        / "best_evidence_ranker.pt"
    )

    torch.save(
        {
            "model_state":
                model.state_dict(),

            "config":
                asdict(
                    CFG
                ),

            "vocab_size":
                vocab_size,

            "epoch":
                epoch,

            "validation_metrics":
                metrics,
        },
        path,
    )

    return path


# =========================================================
# MAIN
# =========================================================

def main():
    if not (
        TOKENIZER_PATH
        .exists()
    ):
        raise FileNotFoundError(
            TOKENIZER_PATH
        )

    device = (
        choose_device()
    )

    print(
        "VEDABOT NEURAL "
        "EVIDENCE RANKER"
    )

    print(
        "=" * 45
    )

    print(
        "Device:",
        device,
    )

    print()

    train_groups = (
        build_groups(
            "train"
        )
    )

    validation_groups = (
        build_groups(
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

    pad_id = (
        tokenizer.token_to_id(
            "<pad>"
        )
    )

    initial_embedding = None

    if (
        False
        and BASE_CHECKPOINT
        .exists()
    ):
        checkpoint = (
            torch.load(
                BASE_CHECKPOINT,
                map_location=
                    "cpu",
            )
        )

        state = (
            checkpoint.get(
                "model_state",
                {}
            )
        )

        initial_embedding = (
            state.get(
                "token_embedding.weight"
            )
        )

        if (
            initial_embedding
            is not None
        ):
            print(
                "Using learned "
                "VedaBot token "
                "embeddings ✅"
            )

    train_dataset = (
        RankingDataset(
            train_groups,
            tokenizer,
            CFG.max_length,
            shuffle_candidates=True,
        )
    )

    validation_dataset = (
        RankingDataset(
            validation_groups,
            tokenizer,
            CFG.max_length,
            shuffle_candidates=False,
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

    validation_loader = (
        DataLoader(
            validation_dataset,

            batch_size=
                CFG.batch_size,

            shuffle=False,

            num_workers=0,

            collate_fn=
                collate_fn,
        )
    )

    model = (
        EvidenceRanker(
            vocab_size=
                tokenizer
                .get_vocab_size(),

            pad_id=
                pad_id,

            config=
                CFG,

            initial_embedding=
                initial_embedding,
        )
        .to(
            device
        )
    )

    trainable_parameters = sum(
        parameter.numel()

        for parameter
        in model.parameters()

        if parameter
        .requires_grad
    )

    print(
        "Trainable parameters:",
        f"{trainable_parameters:,}",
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
        nn.CrossEntropyLoss()
    )

    optimizer = (
        torch.optim.AdamW(
            model.parameters(),

            lr=
                CFG
                .learning_rate,

            weight_decay=
                CFG
                .weight_decay,
        )
    )

    best_mrr = (
        -math.inf
    )

    no_improvement = 0

    history = []

    for epoch in range(
        1,
        CFG.epochs + 1,
    ):
        started = (
            time.time()
        )

        print(
            f"EPOCH "
            f"{epoch}/"
            f"{CFG.epochs}"
        )

        print(
            "-" * 45
        )

        train_metrics = (
            run_epoch(
                model,
                train_loader,
                criterion,
                device,
                optimizer=
                    optimizer,
            )
        )

        validation_metrics = (
            run_epoch(
                model,
                validation_loader,
                criterion,
                device,
            )
        )

        elapsed = (
            time.time()
            - started
        )

        print(
            "Train loss:",
            f"{train_metrics['loss']:.4f}",
        )

        print(
            "Train Top-1:",
            f"{train_metrics['top1']:.3f}",
        )

        print(
            "Train MRR:",
            f"{train_metrics['mrr']:.3f}",
        )

        print()

        print(
            "Validation loss:",
            f"{validation_metrics['loss']:.4f}",
        )

        print(
            "Validation Top-1:",
            f"{validation_metrics['top1']:.3f}",
        )

        print(
            "Validation MRR:",
            f"{validation_metrics['mrr']:.3f}",
        )

        print(
            "Epoch time:",
            f"{elapsed:.1f}s",
        )

        history.append({
            "epoch":
                epoch,

            "train":
                train_metrics,

            "validation":
                validation_metrics,

            "seconds":
                elapsed,
        })

        if (
            validation_metrics[
                "mrr"
            ]
            > best_mrr
        ):
            best_mrr = (
                validation_metrics[
                    "mrr"
                ]
            )

            no_improvement = 0

            path = (
                save_model(
                    model,
                    epoch,
                    validation_metrics,
                    tokenizer
                    .get_vocab_size(),
                )
            )

            print(
                "Saved new best "
                "ranker:",
                path,
            )

        else:
            no_improvement += 1

            print(
                "No MRR improvement:",
                no_improvement,
                "/",
                CFG.patience,
            )

        show_examples(
            model,
            validation_dataset,
            device,
            count=3,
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
        OUTPUT_DIR
        / "training_history.json"
    )

    with history_path.open(
        "w",
        encoding="utf-8",
    ) as f:

        json.dump(
            {
                "config":
                    asdict(
                        CFG
                    ),

                "history":
                    history,

                "note":
                    (
                        "Model ranks "
                        "verified candidate "
                        "evidence. It does "
                        "not generate Vedic "
                        "facts."
                    ),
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
        "EVIDENCE RANKER "
        "TRAINING COMPLETE"
    )

    print(
        "=" * 60
    )

    print(
        "Best validation MRR:",
        f"{best_mrr:.3f}",
    )

    print()

    print(
        "The test split has "
        "NOT been used."
    )


if __name__ == "__main__":
    main()