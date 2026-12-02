"""Contrato do agente de moderação (IA-01, ADR-0013 proposto).

Qualquer implementação recebe a foto e/ou o texto mais o contexto e devolve
um `ModerationOutcome`. As implementações **não lançam exceção** por falha do
provedor: devolvem `review` com `source="fallback"` (regra fail-safe da issue).

- `NoopModerator`: `MODERATION_PROVIDER=none` (testes, CI, desenvolvimento).
- `GeminiModerator` (gemini_moderator.py): a LLM de verdade.
- `FakeModerator` (tests/moderation_helpers.py): respostas programadas nos testes.
"""

from dataclasses import dataclass, field
from typing import Literal, Protocol

from app.domain.schemas.moderation import ModerationResult

ContentType = Literal["image", "text"]


@dataclass(frozen=True)
class ModerationContext:
    """O que o agente sabe além do conteúdo."""

    content_type: ContentType
    # Exercícios do treino comentado, quando o alvo é um treino do OpenLift.
    workout_exercises: list[str] = field(default_factory=list)
    # Quantas vezes o autor já teve conteúdo bloqueado.
    previous_blocks: int = 0


@dataclass(frozen=True)
class ModerationOutcome:
    result: ModerationResult
    # Modelo que decidiu, "none" (desligado) ou "fallback" (falhou → review).
    source: str
    # Motivo técnico do fallback (ex.: "timeout", "http_503"). Nunca conteúdo.
    error: str | None = None


class Moderator(Protocol):
    def check(
        self,
        *,
        context: ModerationContext,
        text: str | None = None,
        image: bytes | None = None,
        image_mime: str | None = None,
    ) -> ModerationOutcome: ...


def fallback(error: str) -> ModerationOutcome:
    """Não deu para analisar: publica, mas fica registrado para revisão."""
    return ModerationOutcome(
        result=ModerationResult(decision="review", categories=[], reason=""),
        source="fallback",
        error=error,
    )


class NoopModerator:
    """Moderação desligada: aprova tudo, sem chamar ninguém."""

    def check(
        self,
        *,
        context: ModerationContext,
        text: str | None = None,
        image: bytes | None = None,
        image_mime: str | None = None,
    ) -> ModerationOutcome:
        return ModerationOutcome(
            result=ModerationResult(decision="approve", categories=[], reason=""),
            source="none",
        )
