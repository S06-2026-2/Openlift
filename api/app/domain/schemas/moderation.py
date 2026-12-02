"""Schemas da moderação de conteúdo (IA-01, ADR-0013 proposto).

`ModerationResult` é ao mesmo tempo o formato que o agente (LLM) é obrigado a
devolver e a resposta de `POST /moderation/text`. Qualquer resposta do modelo
que não passe por este schema vira `review` (nunca `approve` silencioso).
"""

from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

Decision = Literal["approve", "review", "block"]
Category = Literal[
    "nudity",
    "sexual",
    "violence",
    "hate",
    "harassment",
    "self_harm",
    "spam",
    "manipulation",
]

DECISIONS: tuple[str, ...] = ("approve", "review", "block")
CATEGORIES: tuple[str, ...] = (
    "nudity",
    "sexual",
    "violence",
    "hate",
    "harassment",
    "self_harm",
    "spam",
    "manipulation",
)

MAX_TEXT = 2000
MAX_REASON = 280
EVENT_ID_PATTERN = r"^[0-9a-f]{64}$"


class ModerationResult(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "examples": [
                {"decision": "approve", "categories": [], "reason": ""},
                {
                    "decision": "block",
                    "categories": ["harassment"],
                    "reason": "O comentário ofende outra pessoa.",
                },
            ]
        }
    )

    decision: Decision = Field(
        description="`approve` publica, `review` publica e registra "
        "para revisão, `block` não publica."
    )
    categories: list[Category] = Field(default_factory=list, max_length=len(CATEGORIES))
    reason: str = Field(
        default="",
        max_length=MAX_REASON,
        description="Frase curta em português para mostrar ao usuário (vazia quando aprovado).",
    )


class ModerationTextIn(BaseModel):
    model_config = ConfigDict(
        json_schema_extra={
            "examples": [
                {
                    "text": "Que treino pesado, parabéns!",
                    "event_id": "2763ff3b0e19519634b11700b323eb26fe82d5a53f1fe5da307c9b76eb847e93",
                }
            ]
        }
    )

    text: str = Field(min_length=1, max_length=MAX_TEXT, description="Texto a publicar")
    event_id: str | None = Field(
        default=None,
        pattern=EVENT_ID_PATTERN,
        description="Evento comentado (hex). Se for um treino do OpenLift, os exercícios "
        "entram como contexto para o agente.",
    )
