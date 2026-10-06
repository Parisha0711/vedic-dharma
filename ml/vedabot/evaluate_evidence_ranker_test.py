import json
from pathlib import Path

import torch

from tokenizers import Tokenizer

from torch.utils.data import DataLoader

from train_evidence_ranker import (
    RankerConfig,
    EvidenceRanker,
    RankingDataset,
    build_groups,
    make_collate_fn,
    run_epoch,
    choose_device,
)


ROOT = Path(__file__).parent

MODEL_PATH = (
    ROOT
    / "models"
    / "evidence_ranker_clean"
    / "best_evidence_ranker.pt"
)

TOKENIZER_PATH = (
    ROOT
    / "models"
    / "conversation_transformer"
    / "tokenizer.json"
)


def main():
    if not MODEL_PATH.exists():
        raise FileNotFoundError(
            f"Model not found: {MODEL_PATH}"
        )

    if not TOKENIZER_PATH.exists():
        raise FileNotFoundError(
            f"Tokenizer not found: {TOKENIZER_PATH}"
        )

    device = choose_device()

    print(
        "VEDABOT EVIDENCE RANKER"
    )
    print(
        "FINAL HELD-OUT TEST"
    )
    print(
        "=" * 60
    )

    print(
        "Device:",
        device,
    )

    print(
        "Model:",
        MODEL_PATH,
    )

    print()

    # --------------------------------------------------
    # BUILD TEST SET ONLY NOW
    # --------------------------------------------------

    test_groups = (
        build_groups(
            "test"
        )
    )

    print(
        "Held-out ranking groups:",
        len(test_groups),
    )

    print()

    tokenizer = (
        Tokenizer.from_file(
            str(
                TOKENIZER_PATH
            )
        )
    )

    checkpoint = (
        torch.load(
            MODEL_PATH,
            map_location="cpu",
        )
    )

    config = (
        RankerConfig(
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
        EvidenceRanker(
            vocab_size=
                checkpoint[
                    "vocab_size"
                ],

            pad_id=
                pad_id,

            config=
                config,

            initial_embedding=
                None,
        )
    )

    model.load_state_dict(
        checkpoint[
            "model_state"
        ]
    )

    model = (
        model.to(
            device
        )
    )

    model.eval()

    dataset = (
        RankingDataset(
            test_groups,
            tokenizer,
            config.max_length,
            shuffle_candidates=False,
        )
    )

    loader = (
        DataLoader(
            dataset,

            batch_size=
                config.batch_size,

            shuffle=False,

            num_workers=0,

            collate_fn=
                make_collate_fn(
                    pad_id
                ),
        )
    )

    criterion = (
        torch.nn
        .CrossEntropyLoss()
    )

    metrics = (
        run_epoch(
            model,
            loader,
            criterion,
            device,
            optimizer=None,
        )
    )

    print()

    print(
        "=" * 60
    )

    print(
        "FINAL TEST METRICS"
    )

    print(
        "=" * 60
    )

    print(
        "Test loss:",
        f"{metrics['loss']:.4f}",
    )

    print(
        "Test Top-1:",
        f"{metrics['top1']:.3f}",
    )

    print(
        "Test MRR:",
        f"{metrics['mrr']:.3f}",
    )

    # --------------------------------------------------
    # PER-SUBJECT RESULTS
    # --------------------------------------------------

    print()

    print(
        "PER-QUESTION RESULTS"
    )

    print(
        "=" * 60
    )

    correct = 0

    reciprocal_sum = 0.0

    failures = []

    with torch.no_grad():
        for index in range(
            len(dataset)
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
                pad_id,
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
                    len(pair),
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

            correct_index = (
                row[
                    "label"
                ]
            )

            rank = (
                order.index(
                    correct_index
                )
                + 1
            )

            if rank == 1:
                correct += 1

            reciprocal_sum += (
                1.0
                / rank
            )

            predicted_index = (
                order[0]
            )

            status = (
                "PASS"
                if rank == 1
                else "FAIL"
            )

            print()

            print(
                status,
                "| rank:",
                rank,
            )

            print(
                "Q:",
                row[
                    "question"
                ],
            )

            print(
                "EXPECTED:"
            )

            print(
                row[
                    "candidates"
                ][
                    correct_index
                ][:350]
            )

            print(
                "TOP-RANKED:"
            )

            print(
                row[
                    "candidates"
                ][
                    predicted_index
                ][:350]
            )

            if rank != 1:
                failures.append({
                    "question":
                        row[
                            "question"
                        ],

                    "rank":
                        rank,

                    "expected":
                        row[
                            "candidates"
                        ][
                            correct_index
                        ],

                    "predicted":
                        row[
                            "candidates"
                        ][
                            predicted_index
                        ],
                })

    print()

    print(
        "=" * 60
    )

    print(
        "FINAL SUMMARY"
    )

    print(
        "=" * 60
    )

    total = (
        len(dataset)
    )

    print(
        "Correct Top-1:",
        f"{correct}/{total}",
    )

    print(
        "Top-1 accuracy:",
        f"{correct / total:.3f}",
    )

    print(
        "MRR:",
        f"{reciprocal_sum / total:.3f}",
    )

    print(
        "Failures:",
        len(failures),
    )

    output = {
        "test_groups":
            total,

        "top1":
            correct
            / total,

        "mrr":
            reciprocal_sum
            / total,

        "loss":
            metrics[
                "loss"
            ],

        "failures":
            failures,
    }

    output_path = (
        ROOT
        / "models"
        / "evidence_ranker_clean"
        / "final_test_results.json"
    )

    with output_path.open(
        "w",
        encoding="utf-8",
    ) as f:
        json.dump(
            output,
            f,
            ensure_ascii=False,
            indent=2,
        )

    print()

    print(
        "Saved:",
        output_path,
    )

    print()

    print(
        "IMPORTANT:"
    )

    print(
        "This is the final "
        "held-out test."
    )

    print(
        "Do not tune the model "
        "based on these results."
    )


if __name__ == "__main__":
    main()
