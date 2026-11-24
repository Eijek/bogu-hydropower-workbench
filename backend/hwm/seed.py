import argparse
from datetime import datetime

from sqlalchemy import select
from sqlalchemy.orm import Session

from hwm.db import engine
from hwm.models import Checklist, Component, Defect, DefectEvent, Equipment, Inspection, MeasuringPoint, Spare


def main(history_only: bool = False):
    with Session(engine) as session:
        if session.get(Equipment, "HWM-01") is None:
            session.add(Equipment(code="HWM-01", name="演示机组"))
            session.flush()
        component = session.get(Component, 1)
        if component is None:
            session.add(Component(id=1, equipment_code="HWM-01", name="主轴密封", demo_wear_mm=0.6))
            session.flush()
        elif component.equipment_code == "HWM-01" and component.demo_wear_mm is None:
            component.demo_wear_mm = 0.6
        if session.get(MeasuringPoint, 1) is None:
            session.add(MeasuringPoint(id=1, component_id=1, name="密封漏水量", unit="L/min"))
        if session.get(Spare, "DEMO-SEAL-01") is None:
            session.add(Spare(code="DEMO-SEAL-01", name="样例密封件", specification="主轴密封演示件", stock=8, lead_days=5))
        if session.get(Checklist, "DEMO-SOP-01") is None:
            session.add(Checklist(code="DEMO-SOP-01", title="主轴密封巡检记录清单", steps="核对机组和测点\n确认测量时间、数值及单位\n补充异常现象及记录来源\n填写同一测点的复测结果"))
        session.flush()
        rows = [(9, 1.2), (10, 1.5)] if history_only else [(9, 1.2), (10, 1.5), (11, 3.4)]
        for hour, value in rows:
            key = f"hwm-01-demo-{hour:02d}-00"
            if session.scalar(select(Inspection).where(Inspection.request_key == key)):
                continue
            at = datetime(2026, 11, 24, hour)
            abnormal = hour == 11
            row = Inspection(
                point_id=1, request_key=key, measured_at=at, value=value, abnormal=abnormal,
                description="主轴密封处可见轻微渗漏" if abnormal else "定时巡检",
            )
            session.add(row)
            session.flush()
            if abnormal:
                defect = Defect(inspection_id=row.id, status="pending")
                session.add(defect)
                session.flush()
                session.add(DefectEvent(defect_id=defect.id, at=at, action="reported"))
        session.commit()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="初始化 HWM 模拟数据")
    parser.add_argument("--history-only", action="store_true", help="仅初始化正常巡检历史")
    main(parser.parse_args().history_only)
