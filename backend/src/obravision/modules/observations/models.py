from __future__ import annotations

import uuid

from sqlalchemy import ForeignKey, Text
from sqlalchemy.orm import Mapped, mapped_column

from obravision.database.base import Base, CreatedAtMixin, IdMixin, UpdatedAtMixin


class Observation(IdMixin, CreatedAtMixin, UpdatedAtMixin, Base):
    __tablename__ = "observation"

    inspection_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("inspection.id", ondelete="CASCADE"), index=True
    )
    # Null while an audio note waits for its transcription.
    content: Mapped[str | None] = mapped_column(Text)


class ObservationMedia(CreatedAtMixin, Base):
    __tablename__ = "observation_media"

    observation_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("observation.id", ondelete="CASCADE"), primary_key=True
    )
    media_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("media.id", ondelete="CASCADE"), primary_key=True, index=True
    )
