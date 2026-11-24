from datetime import datetime
from zoneinfo import ZoneInfo

from fastapi import FastAPI, HTTPException
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from hwm.db import engine
from hwm.models import Checklist, Component, Defect, DefectEvent, DefectPlan, Equipment, Inspection, MeasuringPoint, Repair, Spare
from hwm.schemas import DefectPlanInput, InspectionInput, RepairInput

app = FastAPI(title="水电站智能维护工作台", version="0.1.0")


def now() -> datetime:
    return datetime.now(ZoneInfo("Asia/Shanghai")).replace(tzinfo=None, microsecond=0)


def get_or_404(session, model, key, message):
    item = session.get(model, key)
    if item is None:
        raise HTTPException(404, message)
    return item


def inspection_payload(inspection, defect):
    return {
        "id": inspection.id,
        "point_id": inspection.point_id,
        "measured_at": inspection.measured_at,
        "value": inspection.value,
        "abnormal": inspection.abnormal,
        "description": inspection.description,
        "defect_id": defect.id if defect else None,
        "status": defect.status if defect else None,
    }


def spare_payload(spare):
    return {key: getattr(spare, key) for key in ("code", "name", "specification", "stock", "lead_days")}


def repair_payload(repair):
    fields = RepairInput.model_fields.keys()
    return {**{key: getattr(repair, key) for key in fields}, "archived_at": repair.archived_at}


@app.get("/api/v1/equipment/{code}")
def equipment_detail(code: str):
    with Session(engine) as session:
        equipment = get_or_404(session, Equipment, code, "未找到设备")
        points = session.execute(
            select(MeasuringPoint, Component).join(Component).where(Component.equipment_code == code)
            .order_by(MeasuringPoint.id)
        ).all()
        records = session.execute(
            select(Inspection, Defect, Repair).select_from(Inspection)
            .outerjoin(Defect, Defect.inspection_id == Inspection.id)
            .outerjoin(Repair, Repair.defect_id == Defect.id)
            .where(Inspection.point_id.in_([point.id for point, _ in points]))
            .order_by(Inspection.measured_at.desc(), Inspection.id.desc())
        ).all()
        history = [
            {**inspection_payload(inspection, defect), "repair": repair_payload(repair) if repair else None}
            for inspection, defect, repair in records
        ]
        return {
            "code": equipment.code,
            "name": equipment.name,
            "points": [
                {
                    "id": point.id, "name": point.name, "unit": point.unit,
                    "component": component.name, "component_id": component.id,
                    "demo_wear_mm": component.demo_wear_mm,
                }
                for point, component in points
            ],
            "history": history,
        }


@app.post("/api/v1/inspections")
def submit_inspection(payload: InspectionInput):
    with Session(engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))
        existing = session.scalar(select(Inspection).where(Inspection.request_key == payload.request_key))
        if existing:
            if any(getattr(existing, key) != value for key, value in payload.model_dump().items()):
                raise HTTPException(409, "此提交编号已关联另一条巡检")
            defect = session.scalar(select(Defect).where(Defect.inspection_id == existing.id))
            return inspection_payload(existing, defect)
        get_or_404(session, MeasuringPoint, payload.point_id, "未找到测点")
        inspection = Inspection(**payload.model_dump())
        session.add(inspection)
        session.flush()
        defect = None
        if inspection.abnormal:
            defect = Defect(inspection_id=inspection.id, status="pending")
            session.add(defect)
            session.flush()
            session.add(DefectEvent(defect_id=defect.id, at=inspection.measured_at, action="reported"))
        result = inspection_payload(inspection, defect)
        session.commit()
        return result


@app.get("/api/v1/defects/{defect_id}")
def defect_detail(defect_id: int):
    with Session(engine) as session:
        defect = get_or_404(session, Defect, defect_id, "未找到缺陷")
        inspection = session.get(Inspection, defect.inspection_id)
        point = session.get(MeasuringPoint, inspection.point_id)
        component = session.get(Component, point.component_id)
        repair = session.get(Repair, defect_id)
        plan = session.get(DefectPlan, defect_id)
        events = session.scalars(select(DefectEvent).where(DefectEvent.defect_id == defect.id).order_by(DefectEvent.id))
        checklist = session.get(Checklist, "DEMO-SOP-01")
        return {
            "id": defect.id,
            "status": defect.status,
            "equipment_code": component.equipment_code,
            "component": component.name,
            "point": point.name,
            "unit": point.unit,
            "inspection": {**inspection_payload(inspection, defect), "photo": inspection.photo},
            "repair": repair_payload(repair) if repair else None,
            "plan": {key: getattr(plan, key) for key in DefectPlanInput.model_fields} if plan else None,
            "events": [{"at": event.at, "action": event.action} for event in events],
            "spares": [spare_payload(spare) for spare in session.scalars(select(Spare).order_by(Spare.code))],
            "checklist": {"code": checklist.code, "title": checklist.title, "steps": checklist.steps.splitlines()}
            if checklist else None,
        }


@app.put("/api/v1/defects/{defect_id}/plan")
def save_defect_plan(defect_id: int, payload: DefectPlanInput):
    with Session(engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))
        defect = get_or_404(session, Defect, defect_id, "未找到缺陷")
        if defect.status == "archived":
            raise HTTPException(409, "该记录已归档")
        plan = session.get(DefectPlan, defect_id)
        values = payload.model_dump()
        if plan is None:
            session.add(DefectPlan(defect_id=defect_id, **values))
        elif all(getattr(plan, key) == value for key, value in values.items()):
            return values
        else:
            for key, value in values.items():
                setattr(plan, key, value)
        session.add(DefectEvent(defect_id=defect_id, action="plan_saved", at=now()))
        session.commit()
        return values


@app.put("/api/v1/defects/{defect_id}/repair")
def save_repair(defect_id: int, payload: RepairInput):
    with Session(engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))
        defect = get_or_404(session, Defect, defect_id, "未找到缺陷")
        if defect.status == "archived":
            raise HTTPException(409, "该记录已归档")
        inspection = session.get(Inspection, defect.inspection_id)
        if payload.retest_at and payload.retest_at < inspection.measured_at:
            raise HTTPException(422, "复测时间不能早于巡检")
        if payload.spare_code:
            get_or_404(session, Spare, payload.spare_code, "未找到备件")
        repair = session.get(Repair, defect_id)
        values = payload.model_dump()
        if repair is not None:
            # Older forms edited shutdown in the repair. Preserve it when a new
            # client performs a partial update without the legacy fields.
            if "shutdown" not in payload.model_fields_set:
                for key in ("shutdown", "shutdown_scope", "shutdown_start", "shutdown_end"):
                    values[key] = getattr(repair, key)
            if "archive_note" not in payload.model_fields_set:
                values["archive_note"] = repair.archive_note
        if repair is not None and all(getattr(repair, key) == value for key, value in values.items()):
            return {"id": defect.id, "status": defect.status}
        if repair is None:
            session.add(Repair(defect_id=defect_id, **values))
        else:
            for key, value in values.items():
                setattr(repair, key, value)
        defect.status = "in_progress"
        session.add(DefectEvent(defect_id=defect_id, action="repair_saved", at=now()))
        session.commit()
        return {"id": defect_id, "status": "in_progress"}


@app.post("/api/v1/defects/{defect_id}/archive")
def archive_defect(defect_id: int):
    with Session(engine) as session:
        session.execute(text("BEGIN IMMEDIATE"))
        defect = get_or_404(session, Defect, defect_id, "未找到缺陷")
        if defect.status == "archived":
            return {"id": defect_id, "status": "archived"}
        repair = session.get(Repair, defect_id)
        if not repair or not repair.result or repair.retest_value is None or not repair.retest_at or not repair.conclusion:
            raise HTTPException(422, "归档前须填写处理结果、复测时间、复测值及结论")
        plan = session.get(DefectPlan, defect_id) or repair
        if plan.shutdown and not all((plan.shutdown_scope, plan.shutdown_start, plan.shutdown_end)):
            raise HTTPException(422, "计划停机须填写范围、开始及结束时间")
        repair.archived_at = now()
        defect.status = "archived"
        session.add(DefectEvent(defect_id=defect_id, action="archived", at=repair.archived_at))
        session.commit()
        return {"id": defect_id, "status": "archived"}
