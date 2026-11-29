"""Initial catalog, source identities and separate private records."""
from alembic import op
import sqlalchemy as sa

revision = "0001_catalog"
down_revision = None
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "records",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("title", sa.String(500), nullable=False),
        sa.Column("guest_visible", sa.Boolean, nullable=False, server_default=sa.false()),
    )
    op.create_table(
        "source_mappings",
        sa.Column("source", sa.String(80), primary_key=True),
        sa.Column("external_id", sa.String(200), primary_key=True),
        sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), nullable=False),
    )
    op.create_table(
        "personal_records",
        sa.Column("owner", sa.String(100), primary_key=True),
        sa.Column("record_id", sa.String(36), sa.ForeignKey("records.id"), primary_key=True),
        sa.Column("note", sa.Text, nullable=False, server_default=""),
    )


def downgrade():
    raise RuntimeError("Destructive downgrade is disabled")
