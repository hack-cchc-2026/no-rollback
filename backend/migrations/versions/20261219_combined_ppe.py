"""incident type for a person without helmet and vest

Revision ID: 20261219_combined_ppe
Revises: 20261219_report_review
"""

from alembic import op

revision = "20261219_combined_ppe"
down_revision = "20261219_report_review"
branch_labels = None
depends_on = None

CODE = "POSSIBLE_MISSING_HELMET_AND_VEST"


def upgrade() -> None:
    op.execute(
        "INSERT INTO incident_type (code, name, category) "
        f"VALUES ('{CODE}', 'Posible falta de casco y chaleco', 'PPE')"
    )


def downgrade() -> None:
    op.execute(f"UPDATE incident SET type_code = 'POSSIBLE_MISSING_HELMET' WHERE type_code = '{CODE}'")
    op.execute(f"DELETE FROM incident_type WHERE code = '{CODE}'")
