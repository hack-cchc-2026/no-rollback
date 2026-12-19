"""initial schema"""

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision = '7a64ee43181c'
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    op.create_table('hardware_kit',
    sa.Column('code', sa.String(length=64), nullable=False),
    sa.Column('name', sa.String(length=120), nullable=False),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_hardware_kit')),
    sa.UniqueConstraint('code', name=op.f('uq_hardware_kit_code'))
    )
    op.create_table('incident_type',
    sa.Column('code', sa.String(length=64), nullable=False),
    sa.Column('name', sa.String(length=120), nullable=False),
    sa.Column('category', sa.String(length=32), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.PrimaryKeyConstraint('code', name=op.f('pk_incident_type'))
    )
    op.execute(
        """
        INSERT INTO incident_type (code, name, category) VALUES
            ('POSSIBLE_MISSING_HELMET', 'Posible falta de casco', 'PPE'),
            ('POSSIBLE_MISSING_VEST', 'Posible falta de chaleco', 'PPE')
        """
    )
    op.create_table('project',
    sa.Column('name', sa.String(length=160), nullable=False),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_project'))
    )
    op.create_index('uq_project_name', 'project', [sa.literal_column('lower(name)')], unique=True)
    op.create_table('supervisor',
    sa.Column('full_name', sa.String(length=160), nullable=False),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_supervisor'))
    )
    op.create_table('device',
    sa.Column('kit_id', sa.Uuid(), nullable=False),
    sa.Column('code', sa.String(length=64), nullable=False),
    sa.Column('type', sa.Enum('CAMERA', 'SENSORS', name='type', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('endpoint', sa.String(length=255), nullable=True),
    sa.Column('last_seen_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['kit_id'], ['hardware_kit.id'], name=op.f('fk_device_kit_id')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_device')),
    sa.UniqueConstraint('code', name=op.f('uq_device_code'))
    )
    op.create_index(op.f('ix_device_kit_id'), 'device', ['kit_id'], unique=False)
    op.create_table('sector',
    sa.Column('project_id', sa.Uuid(), nullable=False),
    sa.Column('name', sa.String(length=160), nullable=False),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['project_id'], ['project.id'], name=op.f('fk_sector_project_id')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_sector'))
    )
    op.create_index('uq_sector_project_name', 'sector', ['project_id', sa.literal_column('lower(name)')], unique=True)
    op.create_table('inspection',
    sa.Column('kit_id', sa.Uuid(), nullable=False),
    sa.Column('sector_id', sa.Uuid(), nullable=False),
    sa.Column('supervisor_id', sa.Uuid(), nullable=False),
    sa.Column('status', sa.Enum('CREATED', 'STARTING', 'ACTIVE', 'DEGRADED', 'FINALIZING', 'FINISHED', 'PARTIAL', 'FAILED', name='status', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('started_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('ended_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint('ended_at >= started_at', name=op.f('ck_inspection_ended_after_start')),
    sa.ForeignKeyConstraint(['kit_id'], ['hardware_kit.id'], name=op.f('fk_inspection_kit_id')),
    sa.ForeignKeyConstraint(['sector_id'], ['sector.id'], name=op.f('fk_inspection_sector_id')),
    sa.ForeignKeyConstraint(['supervisor_id'], ['supervisor.id'], name=op.f('fk_inspection_supervisor_id')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_inspection'))
    )
    op.create_index(op.f('ix_inspection_kit_id'), 'inspection', ['kit_id'], unique=False)
    op.create_index(op.f('ix_inspection_sector_id'), 'inspection', ['sector_id'], unique=False)
    op.create_index(op.f('ix_inspection_started_at'), 'inspection', ['started_at'], unique=False)
    op.create_index(op.f('ix_inspection_supervisor_id'), 'inspection', ['supervisor_id'], unique=False)
    op.create_index('uq_inspection_active_kit', 'inspection', ['kit_id'], unique=True, postgresql_where=sa.text("status IN ('STARTING', 'ACTIVE', 'DEGRADED', 'FINALIZING')"))
    op.create_table('incident',
    sa.Column('inspection_id', sa.Uuid(), nullable=False),
    sa.Column('type_code', sa.String(length=64), nullable=False),
    sa.Column('event_id', sa.String(length=64), nullable=False),
    sa.Column('track_id', sa.Integer(), nullable=True),
    sa.Column('started_ms', sa.Integer(), nullable=False),
    sa.Column('ended_ms', sa.Integer(), nullable=True),
    sa.Column('confidence', sa.Double(), nullable=False),
    sa.Column('review_status', sa.Enum('PENDING', 'CONFIRMED', 'DISMISSED', name='review_status', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('reviewed_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint("(review_status = 'PENDING') = (reviewed_at IS NULL)", name=op.f('ck_incident_reviewed_at_set')),
    sa.CheckConstraint('confidence BETWEEN 0 AND 1', name=op.f('ck_incident_confidence_range')),
    sa.CheckConstraint('started_ms >= 0 AND ended_ms >= started_ms', name=op.f('ck_incident_valid_period')),
    sa.ForeignKeyConstraint(['inspection_id'], ['inspection.id'], name=op.f('fk_incident_inspection_id'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['type_code'], ['incident_type.code'], name=op.f('fk_incident_type_code')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_incident')),
    sa.UniqueConstraint('event_id', name=op.f('uq_incident_event_id'))
    )
    op.create_index(op.f('ix_incident_inspection_id'), 'incident', ['inspection_id'], unique=False)
    op.create_index(op.f('ix_incident_type_code'), 'incident', ['type_code'], unique=False)
    op.create_table('inspection_ppe_metric',
    sa.Column('inspection_id', sa.Uuid(), nullable=False),
    sa.Column('ppe_type', sa.Enum('HELMET', 'VEST', name='ppe_type', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('present_ms', sa.BigInteger(), nullable=False),
    sa.Column('absent_ms', sa.BigInteger(), nullable=False),
    sa.Column('unknown_ms', sa.BigInteger(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint('present_ms >= 0 AND absent_ms >= 0 AND unknown_ms >= 0', name=op.f('ck_inspection_ppe_metric_non_negative')),
    sa.ForeignKeyConstraint(['inspection_id'], ['inspection.id'], name=op.f('fk_inspection_ppe_metric_inspection_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('inspection_id', 'ppe_type', name=op.f('pk_inspection_ppe_metric'))
    )
    op.create_table('media',
    sa.Column('inspection_id', sa.Uuid(), nullable=False),
    sa.Column('type', sa.Enum('PHOTO', 'VIDEO', 'AUDIO', name='type', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('source', sa.Enum('VISION', 'APP', name='source', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('status', sa.Enum('PENDING', 'READY', 'FAILED', name='status', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('storage_key', sa.String(length=255), nullable=False),
    sa.Column('content_type', sa.String(length=100), nullable=False),
    sa.Column('size_bytes', sa.BigInteger(), nullable=True),
    sa.Column('captured_ms', sa.Integer(), nullable=True),
    sa.Column('duration_ms', sa.Integer(), nullable=True),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint('size_bytes >= 0 AND captured_ms >= 0 AND duration_ms >= 0', name=op.f('ck_media_non_negative')),
    sa.ForeignKeyConstraint(['inspection_id'], ['inspection.id'], name=op.f('fk_media_inspection_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_media')),
    sa.UniqueConstraint('storage_key', name=op.f('uq_media_storage_key'))
    )
    op.create_index(op.f('ix_media_inspection_id'), 'media', ['inspection_id'], unique=False)
    op.create_table('observation',
    sa.Column('inspection_id', sa.Uuid(), nullable=False),
    sa.Column('content', sa.Text(), nullable=True),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['inspection_id'], ['inspection.id'], name=op.f('fk_observation_inspection_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_observation'))
    )
    op.create_index(op.f('ix_observation_inspection_id'), 'observation', ['inspection_id'], unique=False)
    op.create_table('report',
    sa.Column('inspection_id', sa.Uuid(), nullable=False),
    sa.Column('title', sa.String(length=200), nullable=False),
    sa.Column('summary', sa.Text(), nullable=False),
    sa.Column('status', sa.Enum('DRAFT', 'APPROVED', name='status', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('version', sa.Integer(), nullable=False),
    sa.Column('ai_draft', postgresql.JSONB(astext_type=sa.Text()), nullable=True),
    sa.Column('ai_provider', sa.String(length=64), nullable=True),
    sa.Column('prompt_version', sa.String(length=32), nullable=True),
    sa.Column('approved_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint("(status = 'APPROVED') = (approved_at IS NOT NULL)", name=op.f('ck_report_approved_at_set')),
    sa.ForeignKeyConstraint(['inspection_id'], ['inspection.id'], name=op.f('fk_report_inspection_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_report')),
    sa.UniqueConstraint('inspection_id', name=op.f('uq_report_inspection_id'))
    )
    op.create_table('incident_media',
    sa.Column('incident_id', sa.Uuid(), nullable=False),
    sa.Column('media_id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['incident_id'], ['incident.id'], name=op.f('fk_incident_media_incident_id'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['media_id'], ['media.id'], name=op.f('fk_incident_media_media_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('incident_id', 'media_id', name=op.f('pk_incident_media'))
    )
    op.create_index(op.f('ix_incident_media_media_id'), 'incident_media', ['media_id'], unique=False)
    op.create_table('job',
    sa.Column('type', sa.Enum('TRANSCRIBE_AUDIO', 'GENERATE_REPORT', name='type', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('status', sa.Enum('PENDING', 'RUNNING', 'DONE', 'FAILED', name='status', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('inspection_id', sa.Uuid(), nullable=True),
    sa.Column('media_id', sa.Uuid(), nullable=True),
    sa.Column('idempotency_key', sa.String(length=128), nullable=False),
    sa.Column('attempts', sa.Integer(), nullable=False),
    sa.Column('error', sa.Text(), nullable=True),
    sa.Column('started_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('finished_at', sa.DateTime(timezone=True), nullable=True),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint("(type = 'TRANSCRIBE_AUDIO' AND media_id IS NOT NULL AND inspection_id IS NULL) OR (type = 'GENERATE_REPORT' AND inspection_id IS NOT NULL AND media_id IS NULL)", name=op.f('ck_job_single_target')),
    sa.ForeignKeyConstraint(['inspection_id'], ['inspection.id'], name=op.f('fk_job_inspection_id'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['media_id'], ['media.id'], name=op.f('fk_job_media_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_job')),
    sa.UniqueConstraint('idempotency_key', name=op.f('uq_job_idempotency_key'))
    )
    op.create_index(op.f('ix_job_inspection_id'), 'job', ['inspection_id'], unique=False)
    op.create_index(op.f('ix_job_media_id'), 'job', ['media_id'], unique=False)
    op.create_index('ix_job_status_created_at', 'job', ['status', 'created_at'], unique=False)
    op.create_table('observation_media',
    sa.Column('observation_id', sa.Uuid(), nullable=False),
    sa.Column('media_id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['media_id'], ['media.id'], name=op.f('fk_observation_media_media_id'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['observation_id'], ['observation.id'], name=op.f('fk_observation_media_observation_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('observation_id', 'media_id', name=op.f('pk_observation_media'))
    )
    op.create_index(op.f('ix_observation_media_media_id'), 'observation_media', ['media_id'], unique=False)
    op.create_table('report_item',
    sa.Column('report_id', sa.Uuid(), nullable=False),
    sa.Column('incident_id', sa.Uuid(), nullable=True),
    sa.Column('position', sa.Integer(), nullable=False),
    sa.Column('description', sa.Text(), nullable=False),
    sa.Column('recommendation', sa.Text(), nullable=True),
    sa.Column('source', sa.Enum('AI', 'HUMAN', name='source', native_enum=False, create_constraint=True, length=32), nullable=False),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.Column('updated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['incident_id'], ['incident.id'], name=op.f('fk_report_item_incident_id'), ondelete='SET NULL'),
    sa.ForeignKeyConstraint(['report_id'], ['report.id'], name=op.f('fk_report_item_report_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_report_item'))
    )
    op.create_index(op.f('ix_report_item_incident_id'), 'report_item', ['incident_id'], unique=False)
    op.create_index(op.f('ix_report_item_report_id'), 'report_item', ['report_id'], unique=False)
    op.create_table('transcription',
    sa.Column('media_id', sa.Uuid(), nullable=False),
    sa.Column('text', sa.Text(), nullable=False),
    sa.Column('language', sa.String(length=16), nullable=False),
    sa.Column('provider', sa.String(length=64), nullable=False),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.ForeignKeyConstraint(['media_id'], ['media.id'], name=op.f('fk_transcription_media_id'), ondelete='CASCADE'),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_transcription')),
    sa.UniqueConstraint('media_id', name=op.f('uq_transcription_media_id'))
    )


def downgrade() -> None:
    op.drop_table('transcription')
    op.drop_index(op.f('ix_report_item_report_id'), table_name='report_item')
    op.drop_index(op.f('ix_report_item_incident_id'), table_name='report_item')
    op.drop_table('report_item')
    op.drop_index(op.f('ix_observation_media_media_id'), table_name='observation_media')
    op.drop_table('observation_media')
    op.drop_index('ix_job_status_created_at', table_name='job')
    op.drop_index(op.f('ix_job_media_id'), table_name='job')
    op.drop_index(op.f('ix_job_inspection_id'), table_name='job')
    op.drop_table('job')
    op.drop_index(op.f('ix_incident_media_media_id'), table_name='incident_media')
    op.drop_table('incident_media')
    op.drop_table('report')
    op.drop_index(op.f('ix_observation_inspection_id'), table_name='observation')
    op.drop_table('observation')
    op.drop_index(op.f('ix_media_inspection_id'), table_name='media')
    op.drop_table('media')
    op.drop_table('inspection_ppe_metric')
    op.drop_index(op.f('ix_incident_type_code'), table_name='incident')
    op.drop_index(op.f('ix_incident_inspection_id'), table_name='incident')
    op.drop_table('incident')
    op.drop_index('uq_inspection_active_kit', table_name='inspection', postgresql_where=sa.text("status IN ('STARTING', 'ACTIVE', 'DEGRADED', 'FINALIZING')"))
    op.drop_index(op.f('ix_inspection_supervisor_id'), table_name='inspection')
    op.drop_index(op.f('ix_inspection_started_at'), table_name='inspection')
    op.drop_index(op.f('ix_inspection_sector_id'), table_name='inspection')
    op.drop_index(op.f('ix_inspection_kit_id'), table_name='inspection')
    op.drop_table('inspection')
    op.drop_index('uq_sector_project_name', table_name='sector')
    op.drop_table('sector')
    op.drop_index(op.f('ix_device_kit_id'), table_name='device')
    op.drop_table('device')
    op.drop_table('supervisor')
    op.drop_index('uq_project_name', table_name='project')
    op.drop_table('project')
    op.drop_table('incident_type')
    op.drop_table('hardware_kit')
