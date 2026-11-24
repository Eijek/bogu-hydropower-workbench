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


def test_independent_defect_plan_and_archive(demo):
    client, _ = demo
    submission = client.post("/api/v1/inspections", json=inspection()).json()
    path = f"/api/v1/defects/{submission['defect_id']}"
    assert client.put(path + "/plan", json={"planned_start": "2026-11-24T13:30"}).status_code == 422
    planned = {
        "severity": "minor", "priority": "P2",
        "planned_start": "2026-11-24T13:30", "planned_end": "2026-11-24T14:15",
        "shutdown": True,
    }
    assert client.put(path + "/plan", json=planned).status_code == 200
    detail = client.get(path).json()
    assert detail["repair"] is None and detail["plan"]["priority"] == "P2"
    assert client.put(path + "/repair", json={
        "result": "更换密封件", "retest_at": "2026-11-24T14:30",
        "retest_value": 1.3, "conclusion": "同一测点复查完成",
        "spare_code": "DEMO-SEAL-01", "quantity": 1, "archive_note": "演示工单",
    }).status_code == 200
    assert client.post(path + "/archive").status_code == 422
    planned.update(shutdown_scope="演示机组", shutdown_start="2026-11-24T13:30", shutdown_end="2026-11-24T14:15")
    assert client.put(path + "/plan", json=planned).status_code == 200
    assert client.put(path + "/plan", json=planned).status_code == 200
    assert client.post(path + "/archive").status_code == 200
    assert client.put(path + "/plan", json=planned).status_code == 409
    detail = client.get(path).json()
    assert detail["plan"]["shutdown_scope"] == "演示机组"
    assert detail["repair"]["archive_note"] == "演示工单"
    assert sum(event["action"] == "plan_saved" for event in detail["events"]) == 2
    assert client.get("/api/v1/equipment/HWM-01").json()["points"][0]["demo_wear_mm"] == 0.6


def test_upgrade_preserves_legacy_repair(tmp_path):
    import sqlite3

    backend = Path(__file__).resolve().parents[1]
    path = tmp_path / "legacy.db"
    env = {**os.environ, "HWM_DB": str(path)}
    subprocess.run([sys.executable, "-m", "alembic", "upgrade", "0002_maintenance"], cwd=backend, env=env, check=True)
    with sqlite3.connect(path) as db:
        db.executescript("""
            INSERT INTO equipment (code,name) VALUES ('HWM-01','演示机组');
            INSERT INTO component (id,equipment_code,name) VALUES (1,'HWM-01','主轴密封');
            INSERT INTO measuring_point (id,component_id,name,unit) VALUES (1,1,'密封漏水量','L/min');
            INSERT INTO inspection (id,point_id,request_key,measured_at,value,abnormal,description)
            VALUES (1,1,'legacy-inspection-001','2026-11-24 11:00',3.4,1,'渗漏');
            INSERT INTO defect (id,inspection_id,status) VALUES (1,1,'archived');
            INSERT INTO repair (defect_id,result,retest_at,retest_value,conclusion,shutdown,shutdown_scope,shutdown_start,shutdown_end,archived_at)
            VALUES (1,'换件','2026-11-24 14:30',1.3,'已复查',1,'机组','2026-11-24 13:30','2026-11-24 14:15','2026-11-24 15:00');
        """)
    subprocess.run([sys.executable, "-m", "alembic", "upgrade", "head"], cwd=backend, env=env, check=True)
    subprocess.run([sys.executable, "-m", "hwm.seed", "--history-only"], cwd=backend, env=env, check=True)
    with sqlite3.connect(path) as db:
        assert db.execute("SELECT result,retest_value,shutdown_scope,archive_note FROM repair WHERE defect_id=1").fetchone() == (
            "换件", 1.3, "机组", "",
        )
        assert db.execute("SELECT demo_wear_mm FROM component WHERE id=1").fetchone() == (0.6,)
