"""Moderação de texto antes da publicação (IA-01, ADR-0013 proposto). Rota
fina: a regra fica em app/services/moderation_service.py.

POST /moderation/text — analisa um comentário → 200 | 401 | 422 | 429

O app chama antes de assinar o `kind 1111`. A resposta é sempre 200 com a
decisão: quem decide não publicar um `block` é o app (o comentário não passa
pelo backend, vai direto ao relay).
"""

from typing import Annotated

from fastapi import APIRouter, Depends

from app.api.deps import CurrentUser, DbSession
from app.api.responses import error_responses
from app.core import rate_limit
from app.domain.schemas.moderation import ModerationResult, ModerationTextIn
from app.infra.ai.moderator import Moderator
from app.services import moderation_service

router = APIRouter()

ModeratorDep = Annotated[Moderator, Depends(moderation_service.get_moderator)]


@router.post(
    "/text",
    response_model=ModerationResult,
    summary="Analisar texto antes de publicar",
    description="O agente de moderação analisa o texto (com os exercícios do treino comentado, "
    "quando `event_id` é um treino do OpenLift) e devolve `approve`, `review` ou `block`. "
    "Se o provedor de IA falhar ou demorar, a decisão é `review`, nunca erro. O texto não é "
    "guardado nem registrado em log. Limite: `RATE_LIMIT_MODERATION` por usuário.",
    responses=error_responses(
        {
            401: "Não autenticado",
            429: "Muitas checagens em pouco tempo (`rate_limited`)",
        }
    ),
)
def check_text(
    body: ModerationTextIn,
    db: DbSession,
    user: CurrentUser,
    moderator: ModeratorDep,
) -> ModerationResult:
    rate_limit.enforce("moderation", "rate_limit_moderation", f"user:{user.id}")
    return moderation_service.check_text(db, user, moderator, body.text, body.event_id)
