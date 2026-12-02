"""moderation_logs: decisões do agente de moderação (IA-01)

Revision ID: a7c1e3f5b9d2
Revises: f2a9c4e7b1d0
Create Date: 2026-12-02 12:00:00

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = "a7c1e3f5b9d2"
down_revision: str | None = "f2a9c4e7b1d0"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_table(
        "moderation_logs",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("content_type", sa.String(length=8), nullable=False),
        sa.Column("decision", sa.String(length=8), nullable=False),
        sa.Column("categories", sa.String(length=128), nullable=False),
        sa.Column("reason", sa.String(length=300), nullable=False),
        sa.Column("source", sa.String(length=64), nullable=False),
        sa.Column("duration_ms", sa.Integer(), nullable=False),
        sa.Column("target_event_id", sa.String(length=64), nullable=True),
        sa.Column("media_id", sa.Integer(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("now()"),
            nullable=False,
        ),
        sa.CheckConstraint(
            "content_type IN ('image', 'text')", name="ck_moderation_logs_content_type"
        ),
        sa.CheckConstraint(
            "decision IN ('approve', 'review', 'block')", name="ck_moderation_logs_decision"
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_moderation_logs_user_id_users",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["media_id"],
            ["media.id"],
            name="fk_moderation_logs_media_id_media",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_moderation_logs"),
    )
    op.create_index("ix_moderation_logs_user_id", "moderation_logs", ["user_id"])


def downgrade() -> None:
    op.drop_index("ix_moderation_logs_user_id", table_name="moderation_logs")
    op.drop_table("moderation_logs")
