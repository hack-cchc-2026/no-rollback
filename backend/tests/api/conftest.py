import uuid
from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from sqlalchemy import create_engine, text
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from obravision.config.settings import get_settings


@pytest.fixture(scope="module")
def connection():
    """Migrated throwaway schema, so tests never touch application data."""
    engine = create_engine(get_settings().database_url)
    try:
        conn = engine.connect()
    except OperationalError:
        pytest.skip("PostgreSQL is not available")
    schema = f"test_{uuid.uuid4().hex}"
    conn.execute(text(f"CREATE SCHEMA {schema}"))
    conn.execute(text(f"SET search_path TO {schema}"))
    conn.commit()
    config = Config(Path(__file__).parents[2] / "alembic.ini")
    config.attributes["connection"] = conn
    try:
        command.upgrade(config, "head")
        conn.commit()
        yield conn
    finally:
        conn.rollback()
        conn.execute(text(f"DROP SCHEMA {schema} CASCADE"))
        conn.commit()
        conn.close()


@pytest.fixture
def session(connection):
    connection.rollback()
    transaction = connection.begin()
    with Session(connection, join_transaction_mode="create_savepoint") as s:
        yield s
    transaction.rollback()
