"""Add protected title revision and private change journal."""
from alembic import op
import sqlalchemy as sa

revision = "0004_sync"
down_revision = "0003_collections"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("records", sa.Column("title_locked", sa.Boolean, nullable=False, server_default=sa.false()))
    op.add_column("records", sa.Column("revision", sa.Integer, nullable=False, server_default="0"))
    op.create_table(
        "sync_changes",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("owner", sa.String(100), nullable=False),
        sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), nullable=False),
        sa.Column("base_revision", sa.Integer, nullable=False),
        sa.Column("old_title", sa.String(500), nullable=False),
        sa.Column("new_title", sa.String(500), nullable=False),
        sa.Column("status", sa.String(16), nullable=False),
        sa.Column("created_at", sa.BigInteger, nullable=False),
        sa.Column("resolved_at", sa.BigInteger),
        sa.CheckConstraint("status IN ('pending', 'accepted', 'ignored', 'stale')", name="ck_sync_status"),
    )
    op.create_index("ix_sync_owner_status", "sync_changes", ["owner", "status"])


def downgrade():
    raise RuntimeError("Destructive downgrade is disabled")
