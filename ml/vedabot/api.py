from threading import Lock
from typing import Dict
from uuid import uuid4

from fastapi import FastAPI
from pydantic import (
    BaseModel,
    Field,
)

from chat_engine import (
    VedaBotEngine,
)

from pronunciation_analyzer import (
    PronunciationAnalyzer,
)


app = FastAPI(
    title="VedaBot API",
    version="2.0.0",
)


sessions: Dict[
    str,
    VedaBotEngine,
] = {}


sessions_lock = Lock()

pronunciation = (
    PronunciationAnalyzer()
)


class ChatRequest(
    BaseModel
):
    message: str = Field(
        min_length=1,
        max_length=4000,
    )

    session_id: (
        str
        | None
    ) = None


class ResetRequest(
    BaseModel
):
    session_id: str


class PronunciationTranscriptRequest(
    BaseModel
):
    expected: str = Field(
        min_length=1,
        max_length=4000,
    )

    recognized: str = Field(
        min_length=1,
        max_length=4000,
    )


# Reuses conversation state for a session or creates a new one.
def get_engine(
    session_id,
):
    with sessions_lock:
        if (
            not session_id
            or session_id
            not in sessions
        ):
            session_id = str(
                uuid4()
            )

            sessions[
                session_id
            ] = VedaBotEngine()

        return (
            session_id,
            sessions[
                session_id
            ],
        )


@app.get(
    "/health"
)
def health():
    return {
        "status":
            "ok",
        "service":
            "vedabot",
        "version":
            "2.0.0",
    }


@app.post(
    "/vedabot/chat"
)
def chat(
    request:
        ChatRequest,
):
    (
        session_id,
        engine,
    ) = get_engine(
        request.session_id
    )

    result = engine.answer(
        request.message
    )

    return {
        "session_id":
            session_id,
        **result,
    }


@app.post(
    "/vedabot/reset"
)
def reset(
    request:
        ResetRequest,
):
    with sessions_lock:
        sessions.pop(
            request.session_id,
            None,
        )

    return {
        "status":
            "reset",
        "session_id":
            request.session_id,
    }


@app.post(
    "/vedabot/pronunciation/"
    "transcript-check"
)
def pronunciation_transcript_check(
    request:
        PronunciationTranscriptRequest,
):
    return (
        pronunciation
        .compare_transcript(
            request.expected,
            request.recognized,
        )
    )