"""messages.grounding_analysis_id

Revision ID: 0004
Revises: 0003

Existing answers keep NULL (their grounding was not recorded and is not inferred).
"""

from __future__ import annotations

import sqlalchemy as sa
from alembic import op

revision: str = "0004"
down_revision: str | None = "0003"
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.add_column("messages", sa.Column("grounding_analysis_id", sa.Uuid(), nullable=True))


def downgrade() -> None:
    with op.batch_alter_table("messages") as batch:
        batch.drop_column("grounding_analysis_id")
