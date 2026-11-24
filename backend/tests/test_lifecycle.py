import os
import subprocess
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import URL, create_engine

from hwm import main


@pytest.fixture
def demo(tmp_path, monkeypatch):
    database = tmp_path / "acceptance.db"
    backend = Path(__file__).resolve().parents[1]
    env = {**os.environ, "HWM_DB": str(database)}
    subprocess.run([sys.executable, "-m", "alembic", "upgrade", "head"], cwd=backend, env=env, check=True)
    subprocess.run([sys.executable, "-m", "hwm.seed", "--history-only"], cwd=backend, env=env, check=True)
    engine = create_engine(URL.create("sqlite", database=str(database)))
    monkeypatch.setattr(main, "engine", engine)
    try:
        with TestClient(main.app) as client:
            yield client, env
    finally:
        engine.dispose()


def inspection(**changes):
    return {
        "request_key": "hwm-acceptance-001",
        "point_id": 1,
        "measured_at": "2026-11-24T11:00",
        "value": 3.4,
        "abnormal": True,
        "description": "主轴密封处可见轻微渗漏",
        **changes,
    }


def test_abnormal_record_through_archival(demo):
    client, env = demo
    assert client.post("/api/v1/inspections", json=inspection(description="")).status_code == 422
    submitted = client.post("/api/v1/inspections", json=inspection())
    assert submitted.status_code == 200, submitted.text
    created = submitted.json()
    path = f"/api/v1/defects/{created['defect_id']}"
    assert created["status"] == "pending"
    assert client.post("/api/v1/inspections", json=inspection()).json() == created
    assert client.post("/api/v1/inspections", json=inspection(value=9)).status_code == 409
    assert client.post(path + "/archive").status_code == 422

    record = {
        "result": "更换样例密封件",
        "retest_at": "2026-11-24T14:30",
        "retest_value": 1.3,
        "conclusion": "同一测点复查完成",
        "spare_code": "DEMO-SEAL-01",
        "quantity": 1,
        "shutdown": True,
    }
    assert client.put(path + "/repair", json=record).json()["status"] == "in_progress"
    assert client.post(path + "/archive").status_code == 422
    record.update(shutdown_scope="HWM-01 演示停机", shutdown_start="2026-11-24T12:00", shutdown_end="2026-11-24T14:15")
    assert client.put(path + "/repair", json=record).status_code == 200
    assert client.post(path + "/archive").json()["status"] == "archived"
    assert client.post(path + "/archive").json()["status"] == "archived"
    assert client.put(path + "/repair", json=record).status_code == 409

    history = client.get("/api/v1/equipment/HWM-01").json()["history"]
    assert len(history) == 3
    assert history[0]["repair"]["retest_value"] == 1.3
    assert history[0]["repair"]["quantity"] == 1
    assert [event["action"] for event in client.get(path).json()["events"]] == [
        "reported", "repair_saved", "repair_saved", "archived",
    ]
    subprocess.run(
        [sys.executable, "-c",
         "from hwm.db import engine; from hwm.models import Defect; from sqlalchemy.orm import Session; "
         f"session = Session(engine); assert session.get(Defect, {created['defect_id']}).status == 'archived'"],
        cwd=Path(__file__).resolve().parents[1], env=env, check=True,
    )


def test_normal_inspection_has_no_defect(demo):
    client, _ = demo
    response = client.post("/api/v1/inspections", json=inspection(abnormal=False, description="", value=0))
    assert response.status_code == 200, response.text
    row = response.json()
    assert row["defect_id"] is None
    assert client.get("/api/v1/equipment/HWM-01").json()["history"][0]["value"] == 0
