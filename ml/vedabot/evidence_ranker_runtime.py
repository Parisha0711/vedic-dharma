from pathlib import Path

import torch

from tokenizers import Tokenizer

from train_evidence_ranker import (
    RankerConfig,
    EvidenceRanker,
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


def choose_device():
    if (
        hasattr(
            torch.backends,
            "mps",
        )
        and torch.backends.mps.is_available()
    ):
        return torch.device("mps")

    return torch.device("cpu")


class EvidenceRankerRuntime:
    """
    Runtime wrapper around the frozen VedaBot
    neural evidence ranking model.

    IMPORTANT:
    This model does NOT generate answers.

    It only reorders already retrieved,
    verified evidence passages.
    """

    def __init__(self):
        self.available = False
        self.error = None

        self.device = choose_device()

        self.model = None
        self.tokenizer = None

        self.config = None

        self.pad_id = None
        self.bos_id = None
        self.eos_id = None

        try:
            self._load()

        except Exception as exc:
            self.error = (
                f"{type(exc).__name__}: "
                f"{exc}"
            )

            self.available = False


    def _load(self):
        if not MODEL_PATH.exists():
            raise FileNotFoundError(
                f"Evidence ranker model "
                f"not found: {MODEL_PATH}"
            )

        if not TOKENIZER_PATH.exists():
            raise FileNotFoundError(
                f"Tokenizer not found: "
                f"{TOKENIZER_PATH}"
            )

        self.tokenizer = (
            Tokenizer.from_file(
                str(
                    TOKENIZER_PATH
                )
            )
        )

        checkpoint = torch.load(
            MODEL_PATH,
            map_location="cpu",
        )

        self.config = RankerConfig(
            **checkpoint[
                "config"
            ]
        )

        self.pad_id = (
            self.tokenizer
            .token_to_id(
                "<pad>"
            )
        )

        self.bos_id = (
            self.tokenizer
            .token_to_id(
                "<bos>"
            )
        )

        self.eos_id = (
            self.tokenizer
            .token_to_id(
                "<eos>"
            )
        )

        required_ids = {
            "pad":
                self.pad_id,

            "bos":
                self.bos_id,

            "eos":
                self.eos_id,
        }

        missing = [
            name
            for name, value
            in required_ids.items()
            if value is None
        ]

        if missing:
            raise RuntimeError(
                "Tokenizer missing "
                "special tokens: "
                + ", ".join(
                    missing
                )
            )

        self.model = EvidenceRanker(
            vocab_size=
                checkpoint[
                    "vocab_size"
                ],

            pad_id=
                self.pad_id,

            config=
                self.config,

            initial_embedding=
                None,
        )

        self.model.load_state_dict(
            checkpoint[
                "model_state"
            ]
        )

        self.model = (
            self.model.to(
                self.device
            )
        )

        self.model.eval()

        self.available = True


    def _encode_pair(
        self,
        question,
        evidence,
    ):
        text = (
            "<user> "
            f"{question} "
            "<evidence> "
            f"{evidence}"
        )

        token_ids = (
            self.tokenizer
            .encode(
                text
            )
            .ids
        )

        token_ids = token_ids[
            :
            self.config
            .max_length
            - 2
        ]

        return [
            self.bos_id,
            *token_ids,
            self.eos_id,
        ]


    @torch.inference_mode()
    def score_candidates(
        self,
        question,
        candidate_texts,
    ):
        if not self.available:
            return None

        if not candidate_texts:
            return []

        encoded = [
            self._encode_pair(
                question,
                text,
            )
            for text
            in candidate_texts
        ]

        max_length = max(
            len(item)
            for item
            in encoded
        )

        batch = torch.full(
            (
                1,
                len(encoded),
                max_length,
            ),
            self.pad_id,
            dtype=torch.long,
            device=self.device,
        )

        for index, item in enumerate(
            encoded
        ):
            batch[
                0,
                index,
                :
                len(item),
            ] = torch.tensor(
                item,
                dtype=torch.long,
                device=self.device,
            )

        scores = (
            self.model(
                batch
            )[0]
            .detach()
            .float()
            .cpu()
            .tolist()
        )

        return [
            float(score)
            for score
            in scores
        ]


    def rerank(
        self,
        question,
        results,
    ):
        """
        Reorder verified retrieval results.

        If anything fails, return the original
        retriever ordering unchanged.
        """

        if not results:
            return results

        if (
            not self.available
            or len(results) < 2
        ):
            return results

        try:
            texts = [
                str(
                    result.get(
                        "text",
                        "",
                    )
                    or ""
                ).strip()

                for result
                in results
            ]

            scores = (
                self.score_candidates(
                    question,
                    texts,
                )
            )

            if (
                scores is None
                or len(scores)
                != len(results)
            ):
                return results

            reranked = []

            for result, neural_score in zip(
                results,
                scores,
            ):
                row = dict(
                    result
                )

                row[
                    "neural_rank_score"
                ] = float(
                    neural_score
                )

                row[
                    "neural_reranked"
                ] = True

                reranked.append(
                    row
                )

            reranked.sort(
                key=lambda row: (
                    row.get(
                        "neural_rank_score",
                        float("-inf"),
                    ),
                    row.get(
                        "score",
                        float("-inf"),
                    ),
                ),
                reverse=True,
            )

            return reranked

        except Exception as exc:
            self.error = (
                f"{type(exc).__name__}: "
                f"{exc}"
            )

            return results


    def status(self):
        return {
            "available":
                self.available,

            "device":
                str(
                    self.device
                ),

            "model":
                str(
                    MODEL_PATH
                ),

            "error":
                self.error,
        }
