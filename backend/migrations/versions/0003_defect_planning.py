"""Track defect assessment, repair windows, and demonstration wear data."""

import sqlalchemy as sa
from alembic import op

revision = "0003_defect_planning"
down_revision = "0002_maintenance"
branch_labels = None
depends_on = None


def upgrade():
    op.add_column("component", sa.Column("demo_wear_mm", sa.Float(), nullable=True))
    op.add_column("repair", sa.Column("archive_note", sa.Text(), server_default="", nullable=False))
    op.create_table(
        "defect_plan",
        sa.Column("defect_id", sa.Integer(), sa.ForeignKey("defect.id"), primary_key=True),
        sa.Column("severity", sa.String(16), nullable=True),
        sa.Column("priority", sa.String(2), nullable=True),
        sa.Column("planned_start", sa.DateTime(), nullable=True),
        sa.Column("planned_end", sa.DateTime(), nullable=True),
        sa.Column("shutdown", sa.Boolean(), nullable=False),
        sa.Column("shutdown_scope", sa.Text(), nullable=False),
        sa.Column("shutdown_start", sa.DateTime(), nullable=True),
        sa.Column("shutdown_end", sa.DateTime(), nullable=True),
    )


def downgrade():
    op.drop_table("defect_plan")
    op.drop_column("repair", "archive_note")
    op.drop_column("component", "demo_wear_mm")
