import os
from pathlib import Path

from sqlalchemy import URL, create_engine, event
from sqlalchemy.orm import DeclarativeBase

database_path = Path(os.environ.get("HWM_DB", str(Path(__file__).resolve().parents[1] / "hwm.db")))
engine = create_engine(URL.create("sqlite", database=str(database_path)))


@event.listens_for(engine, "connect")
def enable_foreign_keys(connection, _):
    connection.execute("PRAGMA foreign_keys=ON")


class Base(DeclarativeBase):
    pass
