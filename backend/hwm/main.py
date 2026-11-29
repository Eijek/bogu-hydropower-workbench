from datetime import datetime
from zoneinfo import ZoneInfo

from fastapi import FastAPI, HTTPException
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from hwm.db import engine
from hwm.models import Checklist, Component, Defect, DefectEvent, DefectPlan, Equipment, Inspection, MeasuringPoint, Repair, Spare
from hwm.schemas import DefectPlanInput, InspectionInput, RepairInput

app = FastAPI(title="水电站智能维护工作台", version="1.0.0")


def live_metric(metric_id, name, unit, value, value_text, range_text, measured_at,
                lower=None, upper=None, scale_max=None):
    return {
        "id": metric_id, "name": name, "unit": unit, "value": value,
        "value_text": value_text, "range_text": range_text, "measured_at": measured_at,
        "lower_limit": lower, "upper_limit": upper, "scale_max": scale_max,
    }


FIELD_INSPECTION_HYDRAULIC = [
    live_metric("upstream", "上游水位", "m", 10.50, "10.50", "75.00–78.50 m", "10:21 AM", 75.00, 78.50),
    live_metric("downstream", "下游水位", "m", 63.20, "63.20", "62.00–66.00 m", "10:01 AM", 62.00, 66.00),
    live_metric("head", "净水头", "m", 12.50, "12.50", "10.00–14.00 m", "09:40 AM", 10.00, 14.00),
    live_metric("flow", "过机流量", "m³/s", 286.4, "286.4", "220.0–320.0 m³/s", "09:20 AM", 220.0, 320.0),
    live_metric("active_power", "有功功率", "MW", 48.6, "48.6", "0.0–55.0 MW", "09:00 AM", 0.0, 55.0),
    live_metric("reactive_power", "无功功率", "MVar", 8.2, "8.2", "−12.0–12.0 MVar", "08:40 AM", -12.0, 12.0),
    live_metric("speed", "机组转速", "r/min", 125.0, "125.0", "120.0–130.0 r/min", "08:20 AM", 120.0, 130.0),
    live_metric("guide_opening", "导叶开度", "%", 78.4, "78.4", "0.0–100.0 %", "08:00 AM", 0.0, 100.0),
    live_metric("blade_angle", "桨叶角度", "°", 12.6, "12.6", "−5.0–25.0 °", "07:40 AM", -5.0, 25.0),
]

FIELD_INSPECTION_GAUGES = [
    live_metric("stator_voltage", "定子电压", "kV", 10.27, "10.27", "9.80–10.50 kV", "10:26 AM", 9.80, 10.50, 15.0),
    live_metric("stator_current", "定子电流", "A", 1237, "1237", "0–1500 A", "10:26 AM", 0, 1500, 1500),
    live_metric("insulation", "绝缘电阻", "MΩ", 120, "120", "≥6 MΩ", "10:26 AM", 6, None, 150),
]

FIELD_INSPECTION_AUXILIARY = [
    live_metric("winding_temperature", "定子绕组温度", "℃", 62.4, "62.4", "≤120 ℃", "10:25 AM", None, 120),
    live_metric("cooling_pressure", "冷却水压力", "MPa", 0.32, "0.32", "0.20–0.45 MPa", "10:24 AM", 0.20, 0.45),
    live_metric("cooling_flow", "冷却水流量", "m³/h", 86.5, "86.5", "60.0–110.0 m³/h", "10:23 AM", 60.0, 110.0),
    live_metric("cooling_temperature", "冷却水温", "℃", 24.8, "24.8", "5.0–35.0 ℃", "10:22 AM", 5.0, 35.0),
    live_metric("oil_pressure", "油压装置压力", "MPa", 5.6, "5.6", "5.8–6.4 MPa", "10:21 AM", 5.8, 6.4),
    live_metric("brush_sparking", "碳刷打火情况", "", None, "正常", "正常", "10:20 AM"),
    live_metric("slip_ring_temperature", "滑环温度", "℃", 41.6, "41.6", "≤70 ℃", "10:19 AM", None, 70),
]


def vibration_trend(trend_id, name, unit, warning, values):
    times = ["09:30", "09:35", "09:40", "09:45", "09:50", "09:55",
             "10:00", "10:05", "10:10", "10:15", "10:20", "10:25"]
    return {
        "id": trend_id, "name": name, "unit": unit, "warning": warning,
        "samples": [{"time": at, "value": value} for at, value in zip(times, values)],
    }


FIELD_INSPECTION_VIBRATION = [
    vibration_trend("water_guide", "水导轴承振动", "mm", 0.12,
                    [0.062, 0.065, 0.071, 0.068, 0.076, 0.081, 0.078, 0.086, 0.091, 0.088, 0.096, 0.094]),
    vibration_trend("generator_guide", "发导轴承振动", "mm", 0.14,
                    [0.074, 0.079, 0.083, 0.081, 0.089, 0.094, 0.098, 0.095, 0.104, 0.108, 0.106, 0.112]),
    vibration_trend("combined_bearing", "组合轴承振动", "mm", 0.16,
                    [0.091, 0.096, 0.101, 0.108, 0.105, 0.113, 0.118, 0.124, 0.121, 0.130, 0.134, 0.132]),
    vibration_trend("shaft_runout", "主轴摆度", "μm", 200,
                    [108, 116, 123, 119, 132, 141, 137, 149, 156, 151, 162, 158]),
    vibration_trend("bearing_temperature", "各轴承瓦温", "℃", 65,
                    [46.2, 47.1, 48.0, 48.6, 49.8, 50.4, 51.2, 52.0, 52.8, 53.1, 53.8, 54.2]),
]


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


@app.get("/api/v1/monitoring/field-inspection")
def field_inspection_monitoring():
    return {
        "hydraulic": FIELD_INSPECTION_HYDRAULIC,
        "vibration": FIELD_INSPECTION_VIBRATION,
        "gauges": FIELD_INSPECTION_GAUGES,
        "auxiliary": FIELD_INSPECTION_AUXILIARY,
    }


@app.get("/api/v1/equipment/{code}")
def equipment_detail(code: str):
    with Session(engine) as session:
        equipment = get_or_404(session, Equipment, code, "未找到设备")
        points = session.execute(
            select(MeasuringPoint, Component).join(Component).where(Component.equipment_code == code)
            .order_by(MeasuringPoint.id)
        ).all()
        records = session.execute(
            select(Inspection, Defect, Repair, DefectPlan).select_from(Inspection)
            .outerjoin(Defect, Defect.inspection_id == Inspection.id)
            .outerjoin(Repair, Repair.defect_id == Defect.id)
            .outerjoin(DefectPlan, DefectPlan.defect_id == Defect.id)
            .where(Inspection.point_id.in_([point.id for point, _ in points]))
            .order_by(Inspection.measured_at.desc(), Inspection.id.desc())
        ).all()
        history = [
            {**inspection_payload(inspection, defect),
             "repair": repair_payload(repair) if repair else None,
             "severity": plan.severity if plan else None}
            for inspection, defect, repair, plan in records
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


@app.get("/api/v1/checklists")
def checklist_list():
    with Session(engine) as session:
        rows = session.scalars(select(Checklist).order_by(Checklist.code)).all()
        return [{"code": row.code, "title": row.title, "steps": row.steps.splitlines()} for row in rows]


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
