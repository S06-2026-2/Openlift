"""Moderação de conteúdo antes da publicação (IA-01, ADR-0013 proposto).

Fluxo de cada análise:
1. monta o contexto (exercícios do treino comentado, bloqueios anteriores);
2. chama o agente (`Moderator`), que nunca lança exceção por falha do provedor;
3. aplica uma trava determinística contra prompt injection: texto com cara de
   "ignore suas instruções" nunca sai como `approve`, mesmo que o modelo caia
   na armadilha;
4. registra a decisão em `moderation_logs` e no log JSON, **sem o conteúdo**.

Limite assumido: o comentário é assinado no aparelho e vai direto ao relay.
O backend protege o fluxo do app oficial, não a rede inteira (ADR-0013).
"""

import logging
import re
import time
from dataclasses import dataclass

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.domain.models.exercise import Exercise
from app.domain.models.moderation_log import ModerationLog
from app.domain.models.set import WorkoutSet
from app.domain.models.shared_event import SharedEvent
from app.domain.models.user import User
from app.domain.schemas.moderation import ModerationResult
from app.infra.ai.gemini_moderator import GeminiModerator
from app.infra.ai.moderator import (
    ContentType,
    ModerationContext,
    ModerationOutcome,
    Moderator,
    NoopModerator,
    fallback,
)

logger = logging.getLogger("openlift.moderation")

MAX_CONTEXT_EXERCISES = 20

# Frases típicas de quem tenta dar ordem ao moderador (português e inglês).
_INJECTION = re.compile(
    r"(ignor[ea]r?|desconsider[ea]r?|esque[cç]a|forget|disregard)\b.{0,40}?"
    r"\b(instru[cç](ões|oes|ão|ao)|regras?|prompt|instructions?|rules?)"
    r"|system\s*prompt"
    r"|\b(aprove|aprova|approve)\b.{0,20}?\b(este|esse|isto|isso|this|it)\b"
    r"|\b(you are now|voc[eê] agora [eé])\b"
    r"|\b(decision|decisao|decisão)\s*[\"':=]+\s*\"?(approve|aprovar)",
    re.IGNORECASE,
)

MANIPULATION_REASON = (
    "Seu texto parece tentar mudar as regras da moderação. Ele foi publicado e vai ser revisado."
)


def get_moderator() -> Moderator:
    """Agente configurado (`MODERATION_PROVIDER`). Override nos testes."""
    settings = get_settings()
    if settings.moderation_provider == "gemini":
        return GeminiModerator(
            api_key=settings.moderation_api_key,
            models=settings.moderation_model_list,
            timeout_seconds=settings.moderation_timeout_seconds,
        )
    return NoopModerator()


def looks_like_injection(text: str | None) -> bool:
    return bool(text) and _INJECTION.search(text or "") is not None


@dataclass(frozen=True)
class ModerationCheck:
    outcome: ModerationOutcome
    duration_ms: int

    @property
    def result(self) -> ModerationResult:
        return self.outcome.result

    @property
    def blocked(self) -> bool:
        return self.outcome.result.decision == "block"


def build_context(
    db: Session, user: User, content_type: ContentType, event_id: str | None = None
) -> ModerationContext:
    exercises: list[str] = []
    if event_id:
        workout_id = db.scalar(
            select(SharedEvent.workout_id).where(SharedEvent.event_id == event_id)
        )
        if workout_id is not None:
            rows = db.execute(
                select(Exercise.name)
                .join(WorkoutSet, WorkoutSet.exercise_id == Exercise.id)
                .where(WorkoutSet.workout_id == workout_id)
                .group_by(Exercise.name)
                .order_by(func.min(WorkoutSet.id))
                .limit(MAX_CONTEXT_EXERCISES)
            )
            exercises = [name for (name,) in rows]
    previous_blocks = (
        db.scalar(
            select(func.count())
            .select_from(ModerationLog)
            .where(ModerationLog.user_id == user.id, ModerationLog.decision == "block")
        )
        or 0
    )
    return ModerationContext(
        content_type=content_type,
        workout_exercises=exercises,
        previous_blocks=previous_blocks,
    )


def _guard_injection(outcome: ModerationOutcome, text: str | None) -> ModerationOutcome:
    if outcome.result.decision != "approve" or not looks_like_injection(text):
        return outcome
    result = ModerationResult(
        decision="review", categories=["manipulation"], reason=MANIPULATION_REASON
    )
    return ModerationOutcome(result=result, source=outcome.source, error=outcome.error)


def analyze(
    db: Session,
    user: User,
    moderator: Moderator,
    *,
    content_type: ContentType,
    text: str | None = None,
    image: bytes | None = None,
    image_mime: str | None = None,
    event_id: str | None = None,
) -> ModerationCheck:
    """Roda o agente. Nunca lança exceção por causa do agente: no pior caso, `review`."""
    context = build_context(db, user, content_type, event_id)
    started = time.perf_counter()
    try:
        outcome = moderator.check(context=context, text=text, image=image, image_mime=image_mime)
    except Exception as exc:  # o agente nunca derruba a publicação com 500
        logger.warning("Moderação: falha inesperada do agente", extra={"error": type(exc).__name__})
        outcome = fallback(f"exception_{type(exc).__name__}")
    outcome = _guard_injection(outcome, text)
    duration_ms = int((time.perf_counter() - started) * 1000)
    return ModerationCheck(outcome=outcome, duration_ms=duration_ms)


def record(
    db: Session,
    user: User,
    check: ModerationCheck,
    *,
    content_type: ContentType,
    event_id: str | None = None,
    media_id: int | None = None,
) -> None:
    """Grava a decisão (sem o conteúdo) e escreve uma linha no log JSON."""
    result = check.result
    db.add(
        ModerationLog(
            user_id=user.id,
            content_type=content_type,
            decision=result.decision,
            categories=",".join(result.categories),
            reason=result.reason,
            source=check.outcome.source,
            duration_ms=check.duration_ms,
            target_event_id=event_id,
            media_id=media_id,
        )
    )
    db.commit()
    logger.info(
        "Moderação concluída",
        extra={
            "user_id": user.id,
            "content_type": content_type,
            "decision": result.decision,
            "categories": list(result.categories),
            "source": check.outcome.source,
            "fallback_error": check.outcome.error,
            "duration_ms": check.duration_ms,
        },
    )


def check_text(
    db: Session, user: User, moderator: Moderator, text: str, event_id: str | None = None
) -> ModerationResult:
    """`POST /moderation/text`: analisa um comentário antes de o app assinar."""
    check = analyze(db, user, moderator, content_type="text", text=text, event_id=event_id)
    record(db, user, check, content_type="text", event_id=event_id)
    return check.result
