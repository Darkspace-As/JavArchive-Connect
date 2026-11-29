"""Private collections, favorites, states and follows."""
from alembic import op
import sqlalchemy as sa

revision = "0003_collections"
down_revision = "0002_accounts"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "collections",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("owner", sa.String(100), nullable=False),
        sa.Column("name", sa.String(200), nullable=False),
        sa.UniqueConstraint("owner", "name", name="uq_collection_owner_name"),
    )
    op.create_table(
        "collection_items",
        sa.Column("collection_id", sa.String(36), sa.ForeignKey("collections.id"), primary_key=True),
        sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
    )
    op.create_table(
        "favorites",
        sa.Column("owner", sa.String(100), primary_key=True),
        sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
    )
    op.create_table(
        "record_states",
        sa.Column("owner", sa.String(100), primary_key=True),
        sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
        sa.Column("status", sa.String(20), nullable=False),
        sa.CheckConstraint("status IN ('planned', 'in_progress', 'completed', 'archived')", name="ck_record_status"),
    )
    op.create_table(
        "followings",
        sa.Column("owner", sa.String(100), primary_key=True),
        sa.Column("source", sa.String(80), primary_key=True),
        sa.Column("external_id", sa.String(200), primary_key=True),
        sa.Column("label", sa.String(200), nullable=False),
    )


def downgrade():
    raise RuntimeError("Destructive downgrade is disabled")
