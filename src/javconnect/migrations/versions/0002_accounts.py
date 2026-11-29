"""Separate account identities and authenticated encrypted grants."""
from alembic import op
import sqlalchemy as sa

revision = "0002_accounts"
down_revision = "0001_catalog"
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "external_accounts",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("owner", sa.String(100), nullable=False),
        sa.Column("provider", sa.String(80), nullable=False),
        sa.Column("subject", sa.String(200), nullable=False),
        sa.UniqueConstraint("owner", "provider", "subject", name="uq_account_identity"),
    )
    op.create_table(
        "account_credentials",
        sa.Column("account_id", sa.String(36), sa.ForeignKey("external_accounts.id"), primary_key=True),
        sa.Column("nonce", sa.LargeBinary, nullable=False),
        sa.Column("ciphertext", sa.LargeBinary, nullable=False),
        sa.Column("expires_at", sa.BigInteger, nullable=False),
    )


def downgrade():
    raise RuntimeError("Destructive downgrade is disabled")
