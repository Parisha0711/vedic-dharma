import os
import threading

import torch
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field
from transformers import AutoModelForCausalLM, AutoTokenizer


MODEL_PATH = os.environ.get(
    "MODEL_PATH",
    "/opt/models/qwen",
)

app = FastAPI(
    title="Vedic Dharma Qwen Inference",
    version="1.0.0",
)

generation_lock = threading.Lock()


print()
print("==============================================")
print("Loading Vedic Dharma Qwen GPU model")
print("Model:", MODEL_PATH)
print("CUDA available:", torch.cuda.is_available())
print("==============================================")
print()

if not torch.cuda.is_available():
    raise RuntimeError(
        "CUDA GPU is required for the Qwen inference service."
    )

# Loads packaged weights without downloading the model at startup.
tokenizer = AutoTokenizer.from_pretrained(
    MODEL_PATH,
    local_files_only=True,
)

model = AutoModelForCausalLM.from_pretrained(
    MODEL_PATH,
    torch_dtype=torch.float16,
    local_files_only=True,
)

model = model.to("cuda")
model.eval()

print()
print("Qwen model loaded successfully.")
print(
    "GPU:",
    torch.cuda.get_device_name(0),
)
print()


class GenerateRequest(BaseModel):
    system: str = Field(
        min_length=1,
        max_length=20000,
    )

    user: str = Field(
        min_length=1,
        max_length=30000,
    )

    max_new_tokens: int = Field(
        default=260,
        ge=1,
        le=1024,
    )


@app.get("/health")
def health():
    return {
        "status": "ok",
        "service": "vedic-dharma-qwen",
        "model": "Qwen/Qwen2.5-1.5B-Instruct",
        "device": "cuda",
        "gpu": torch.cuda.get_device_name(0),
    }


@app.post("/generate")
def generate(request: GenerateRequest):
    try:
        messages = [
            {
                "role": "system",
                "content": request.system,
            },
            {
                "role": "user",
                "content": request.user,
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
        )

        inputs = {
            key: value.to("cuda")
            for key, value in inputs.items()
        }

        # Runs one generation at a time on the shared GPU model.
        with generation_lock:
            with torch.inference_mode():
                output = model.generate(
                    **inputs,
                    max_new_tokens=request.max_new_tokens,
                    do_sample=False,
                    repetition_penalty=1.08,
                    pad_token_id=tokenizer.eos_token_id,
                )

        generated = output[
            0,
            inputs["input_ids"].shape[1]:
        ]

        text = tokenizer.decode(
            generated,
            skip_special_tokens=True,
        ).strip()

        return {
            "text": text,
            "model":
                "Qwen/Qwen2.5-1.5B-Instruct",
        }

    except Exception as exc:
        raise HTTPException(
            status_code=500,
            detail=f"{type(exc).__name__}: {exc}",
        ) from exc
