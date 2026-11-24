"""Create the equipment register."""
import sqlalchemy as sa
from alembic import op

revision = "0001_equipment"
down_revision = None
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        "equipment",
        sa.Column("code", sa.String(32), primary_key=True),
        sa.Column("name", sa.String(120), nullable=False),
    )


def downgrade():
    op.drop_table("equipment")
