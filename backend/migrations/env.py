from alembic import context
from sqlalchemy import create_engine

from obravision.config.settings import get_settings
from obravision.database.models import Base


def run(connection) -> None:
    context.configure(connection=connection, target_metadata=Base.metadata)
    with context.begin_transaction():
        context.run_migrations()


connection = context.config.attributes.get("connection")
if connection is not None:
    run(connection)
else:
    with create_engine(get_settings().database_url).connect() as connection:
        run(connection)
