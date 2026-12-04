"""durable storage cleanup outbox

Revision ID: 0003
Revises: 0002
"""

from __future__ import annotations

import sqlalchemy as sa
from alembic import op

revision: str = "0003"
down_revision: str | None = "0002"
branch_labels = None
depends_on = None

UTCDateTime = sa.DateTime(timezone=True)


def upgrade() -> None:
    op.create_table(
        "storage_cleanup",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("prefix", sa.String(300), nullable=False),
        sa.Column("reason", sa.String(32), nullable=False),
        sa.Column("attempts", sa.Integer(), nullable=False),
        sa.Column("last_error", sa.String(200)),
        sa.Column("created_at", UTCDateTime, nullable=False),
        sa.Column("next_attempt_at", UTCDateTime, nullable=False),
        sa.PrimaryKeyConstraint("id", name=op.f("pk_storage_cleanup")),
    )
    op.create_index("ix_storage_cleanup_next_attempt", "storage_cleanup", ["next_attempt_at"])


def downgrade() -> None:
    op.drop_index("ix_storage_cleanup_next_attempt", table_name="storage_cleanup")
    op.drop_table("storage_cleanup")
