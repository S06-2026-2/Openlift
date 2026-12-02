"""Model `moderation_logs` — uma linha por análise do agente de moderação
(IA-01, ADR-0013 proposto).

Guarda a decisão, as categorias, quem publicou, de onde veio a decisão
(`source`: o modelo usado, `none` ou `fallback`) e quanto demorou.
**Não guarda o conteúdo:** nem o texto do comentário, nem a imagem. Para
revisar um caso `review` de foto, `media_id` aponta para a foto, que já é
pública; para texto, `target_event_id` aponta para o que foi comentado.
"""

from datetime import datetime

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Integer, String, func
from sqlalchemy.orm import Mapped, mapped_column

from app.core.database import Base


class ModerationLog(Base):
    __tablename__ = "moderation_logs"
    __table_args__ = (
        CheckConstraint(
            "content_type IN ('image', 'text')", name="ck_moderation_logs_content_type"
        ),
        CheckConstraint(
            "decision IN ('approve', 'review', 'block')", name="ck_moderation_logs_decision"
        ),
    )

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(
        ForeignKey("users.id", name="fk_moderation_logs_user_id_users", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    content_type: Mapped[str] = mapped_column(String(8), nullable=False)
    decision: Mapped[str] = mapped_column(String(8), nullable=False)
    # Separadas por vírgula (ex.: "nudity,sexual"); vazio quando aprovado.
    categories: Mapped[str] = mapped_column(String(128), nullable=False, default="")
    reason: Mapped[str] = mapped_column(String(300), nullable=False, default="")
    source: Mapped[str] = mapped_column(String(64), nullable=False)
    duration_ms: Mapped[int] = mapped_column(Integer, nullable=False)
    target_event_id: Mapped[str | None] = mapped_column(String(64), nullable=True)
    media_id: Mapped[int | None] = mapped_column(
        ForeignKey("media.id", name="fk_moderation_logs_media_id_media", ondelete="SET NULL"),
        nullable=True,
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
