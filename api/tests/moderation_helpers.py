"""Agente de moderação falso para os testes (IA-01): responde o que o teste
programar e guarda o que recebeu. Nenhum teste chama a LLM de verdade."""

from collections.abc import Generator
from contextlib import contextmanager
from dataclasses import dataclass, field

from app.domain.schemas.moderation import ModerationResult
from app.infra.ai.moderator import ModerationContext, ModerationOutcome


@dataclass
class ModerationCall:
    context: ModerationContext
    text: str | None
    image: bytes | None
    image_mime: str | None


@dataclass
class FakeModerator:
    decision: str = "approve"
    categories: list[str] = field(default_factory=list)
    reason: str = ""
    error: Exception | None = None
    calls: list[ModerationCall] = field(default_factory=list)

    def check(
        self,
        *,
        context: ModerationContext,
        text: str | None = None,
        image: bytes | None = None,
        image_mime: str | None = None,
    ) -> ModerationOutcome:
        self.calls.append(ModerationCall(context, text, image, image_mime))
        if self.error is not None:
            raise self.error
        result = ModerationResult.model_validate(
            {"decision": self.decision, "categories": self.categories, "reason": self.reason}
        )
        return ModerationOutcome(result=result, source="fake-model")


@contextmanager
def use_moderator(moderator: object) -> Generator[None, None, None]:
    """Troca o agente das rotas (`get_moderator`) durante o bloco."""
    from app.main import app
    from app.services.moderation_service import get_moderator

    app.dependency_overrides[get_moderator] = lambda: moderator
    try:
        yield
    finally:
        app.dependency_overrides.pop(get_moderator, None)
