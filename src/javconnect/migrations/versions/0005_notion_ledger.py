"""Add private Notion delivery ledger and record associations."""
from alembic import op
import sqlalchemy as sa

revision = "0005_notion_ledger"
down_revision = "0004_sync"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "notion_deliveries",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("account_id", sa.String(36), sa.ForeignKey("external_accounts.id"), nullable=False),
        sa.Column("parent_id", sa.String(36), nullable=False),
        sa.Column("digest", sa.String(64), nullable=False),
        sa.Column("template", sa.String(20), nullable=False),
        sa.Column("status", sa.String(16), nullable=False),
        sa.Column("page_id", sa.String(36)),
        sa.Column("created_at", sa.BigInteger, nullable=False),
        sa.Column("updated_at", sa.BigInteger, nullable=False),
        sa.CheckConstraint("status IN ('pending', 'uncertain', 'created', 'existing')", name="ck_notion_delivery_status"),
    )
    op.create_index("ix_notion_delivery_account", "notion_deliveries", ["account_id", "created_at"])
    op.create_table(
        "notion_delivery_items",
        sa.Column("delivery_id", sa.String(64), sa.ForeignKey("notion_deliveries.id"), primary_key=True),
        sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
    )


def downgrade():
    raise RuntimeError("Destructive downgrade is disabled")
