"""Start the bundled API on a private loopback port for the macOS application."""

import argparse
import os
from pathlib import Path
import socket
import sqlite3
import threading
import time


def import_snapshot(source: Path, destination: Path):
    if destination.exists():
        return
    temporary = destination.with_suffix(".importing")
    try:
        with sqlite3.connect(source.resolve().as_uri() + "?mode=ro", uri=True) as original:
            if not original.execute("SELECT version_num FROM alembic_version").fetchone():
                raise ValueError("无法识别旧版数据库")
            with sqlite3.connect(temporary) as copy:
                original.backup(copy)
        temporary.replace(destination)
    finally:
        temporary.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--database", type=Path, required=True)
    parser.add_argument("--ready-file", type=Path, required=True)
    parser.add_argument("--import-db", type=Path)
    parser.add_argument("--history-only", action="store_true")
    args = parser.parse_args()
    args.database.parent.mkdir(parents=True, exist_ok=True)
    if args.import_db:
        import_snapshot(args.import_db, args.database)

    os.environ["HWM_DB"] = str(args.database)
    from alembic import command
    from alembic.config import Config
    import uvicorn
    from hwm.main import app
    from hwm.seed import main as seed
    root = Path(__file__).resolve().parent
    command.upgrade(Config(str(root / "alembic.ini")), "head")
    seed(args.history_only)

    parent = os.getppid()

    def watch_parent():
        while os.getppid() == parent:
            time.sleep(1)
        os._exit(0)

    threading.Thread(target=watch_parent, daemon=True).start()
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
        pending = args.ready_file.with_suffix(".tmp")
        pending.write_text(str(port), encoding="ascii")
        pending.replace(args.ready_file)
        uvicorn.Server(uvicorn.Config(app, host="127.0.0.1", port=port, log_level="warning")).run(sockets=[listener])


if __name__ == "__main__":
    main()
