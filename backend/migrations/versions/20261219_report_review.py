"""report severity and supervisor notes

Revision ID: 20261219_report_review
Revises: 7a64ee43181c
"""

import sqlalchemy as sa
from alembic import op

revision = "20261219_report_review"
down_revision = "7a64ee43181c"
branch_labels = None
depends_on = None


def upgrade() -> None:
    severity = sa.Enum("CRITICAL", "WARNING", name="severity", native_enum=False, length=32)
    op.add_column("report", sa.Column("supervisor_notes", sa.Text(), nullable=True))
    op.add_column("report_item", sa.Column("severity", severity, nullable=True))
    op.create_check_constraint(op.f("ck_report_item_severity"), "report_item", "severity IN ('CRITICAL', 'WARNING')")


def downgrade() -> None:
    op.drop_column("report_item", "severity")
    op.drop_column("report", "supervisor_notes")
