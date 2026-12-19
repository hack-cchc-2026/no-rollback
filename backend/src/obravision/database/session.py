from __future__ import annotations

from collections.abc import Callable, Iterator
from contextlib import AbstractContextManager
from functools import lru_cache

from sqlalchemy import Engine, create_engine
from sqlalchemy.orm import Session

from obravision.config.settings import get_settings

SessionFactory = Callable[[], AbstractContextManager[Session]]


@lru_cache
def get_engine() -> Engine:
    return create_engine(get_settings().database_url, pool_pre_ping=True)


def get_session() -> Iterator[Session]:
    with Session(get_engine()) as session:
        yield session


def get_session_factory() -> SessionFactory:
    """For background work, which outlives the session of its request."""
    return lambda: Session(get_engine())
