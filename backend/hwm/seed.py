import argparse
from datetime import datetime, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session

from hwm.db import engine
from hwm.models import (
    Checklist, Component, Defect, DefectEvent, DefectPlan, Equipment, Inspection, MeasuringPoint, Repair, Spare,
)

# 巡检与检修项目，取自检修规程 6.1，整理见交接资料/规程提取/05-巡检与检修项目.csv（共 56 项）。
CHECKLISTS = [
    ("HWM-CHK-ROUND", "巡回检查清单", [
        "检查水导轴承润滑水水压，测量主轴摆度，并记录",
        "检查主轴密封盘根漏水情况",
        "检查导水机构套筒漏水情况，双联臂销、剪断销是否上窜，锁帽是否松动，顶盖排水是否畅通，并记录",
        "检查真空破坏阀是否漏水、漏气",
        "检查机组技术供水系统总水压是否正常，并记录；各管路接头及阀门是否漏水",
        "21DDF、22DDF、23DDF电磁阀、水导减压阀各部接头及阀杆部分是否渗水",
        "检查钢管水压，顶盖上腔真空度，并记录",
        "检查导叶开度，机组出力，并记录",
        "检查蜗壳、尾水管进人孔联接螺栓是否松动及漏水，尾水管是否有异声",
        "检查伸缩节螺栓是否有松动及漏水",
        "检查蜗壳排水阀、尾水管排水阀止水封是否漏水，是否在关闭位置",
    ]),
    ("HWM-CHK-D", "D级检修清单", [
        "水导润滑水系统缺陷处理，水导滤过器清扫",
        "机组技术供水减压阀滤过器清扫",
        "21DDF、22DDF、23DDF、25DDF电磁阀、滤过器清扫",
        "真空破坏阀漏水、漏气处理",
        "坝前引水阀门检查、处理",
        "凡在有条件许可下的缺陷处理",
    ]),
    ("HWM-CHK-C", "C级检修清单", [
        "机组技术供水系统、水导润滑水系统及各阀门管路清扫、检查、处理",
        "转轮叶片裂纹、汽蚀检查，尾水管排水拦污栅检查",
        "泄水锥挡水板检查处理",
        "尾水管汽蚀检查及处理",
        "导水叶端面、立面止水密封检查处理",
        "真空破坏阀清扫、检查、处理",
        "主轴密封盘根检查、处理",
        "水车室内清扫",
        "如更换端面、立面止水密封超过 8 根，检修后做导叶漏水量测试",
        "21DDF、22DDF、23DDF、25DDF、减压阀控制系统分解检修、滤过器清扫",
        "钢管排水阀及长柄阀检查及处理",
        "蜗壳进人孔、尾水管进人孔检查及处理",
        "顶盖清扫",
    ]),
    ("HWM-CHK-B", "B级检修清单", [
        "水导轴承间隙调整检修",
        "主轴密封装置检修",
        "导水叶立面、端面密封，压板密封橡皮条检查或处理",
        "导水叶立面、端面间隙，止推块间隙调整",
        "导水叶套筒抽查（接力器下部四只必须检修），按抽查情况检修套筒、检查测量轴套密封圈并更换",
        "水车室内清扫、刷漆",
        "调速环端面、立面抗磨板检查及处理、更换",
        "双连臂轴套检查、更换",
        "转轮叶片汽蚀和裂纹检查及处理",
        "真空破坏阀解体、清扫、调试",
        "泄水锥挡水板检查处理",
        "技术供水系统、水导润滑水系统阀门管路清扫检查、刷漆",
        "钢管排水阀、尾水管排水阀解体检查、清扫、刷漆",
        "尾水管及锥管段检查，尾水管、蜗壳进人孔，排水拦污栅检查处理",
        "调相浮筒管路阀门检查、处理",
        "伸缩节螺栓检查",
        "金属监督项目",
    ]),
    ("HWM-CHK-A", "A级检修清单", [
        "水导轴承间隙调整检修",
        "主轴密封装置检修",
        "导水叶立面、端面密封，压板密封橡皮条检查或处理",
        "导水叶立面、端面间隙，止推块间隙调整",
        "导水叶套筒抽查（接力器下部四只必须检修）",
        "水车室内清扫、刷漆",
        "调速环端面、立面抗磨板检查及处理、更换",
        "双连臂轴套检查、更换",
        "转轮叶片汽蚀和裂纹检查及处理",
    ]),
]


def main(history_only: bool = False):
    with Session(engine) as session:
        if session.get(Equipment, "HWM-01") is None:
            session.add(Equipment(code="HWM-01", name="1号水轮发电机组"))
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
            session.add(Spare(code="DEMO-SEAL-01", name="样例密封件", specification="主轴密封件", stock=8, lead_days=5))
        if session.get(Checklist, "DEMO-SOP-01") is None:
            session.add(Checklist(code="DEMO-SOP-01", title="主轴密封巡检记录清单", steps="核对机组和测点\n确认测量时间、数值及单位\n补充异常现象及记录来源\n填写同一测点的复测结果"))
        for code, title, steps in CHECKLISTS:
            if session.get(Checklist, code) is None:
                session.add(Checklist(code=code, title=title, steps="\n".join(steps)))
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
        # 缺陷队列样本：让研判页有足够多的在办/归档记录，覆盖各等级与状态。
        extras = [
            {
                "key": "hwm-01-demo-02", "at": datetime(2026, 11, 23, 15, 20), "value": 2.6,
                "description": "导叶套筒渗水，密封压板松动", "status": "pending",
                "plan": {"severity": "major", "priority": "P1", "shutdown": False, "shutdown_scope": ""},
            },
            {
                "key": "hwm-01-demo-03", "at": datetime(2026, 11, 22, 9, 40), "value": 2.1,
                "description": "顶盖排水泵频繁启动，排水能力下降", "status": "in_progress",
                "plan": {"severity": "moderate", "priority": "P2", "shutdown": True,
                         "shutdown_scope": "顶盖排水系统",
                         "shutdown_start": datetime(2026, 11, 22, 13, 0),
                         "shutdown_end": datetime(2026, 11, 22, 17, 0)},
                "repair": {"result": "更换顶盖排水泵密封并清理滤网",
                           "retest_at": datetime(2026, 11, 22, 16, 30), "retest_value": 0.9,
                           "conclusion": "排水能力恢复正常",
                           "shutdown": True, "shutdown_scope": "顶盖排水系统",
                           "shutdown_start": datetime(2026, 11, 22, 13, 0),
                           "shutdown_end": datetime(2026, 11, 22, 17, 0)},
            },
            {
                "key": "hwm-01-demo-04", "at": datetime(2026, 11, 20, 14, 10), "value": 1.8,
                "description": "真空破坏阀动作迟滞，关闭时间偏长", "status": "archived",
                "plan": {"severity": "moderate", "priority": "P2", "shutdown": False, "shutdown_scope": ""},
                "repair": {"result": "解体清扫真空破坏阀并更换密封圈",
                           "retest_at": datetime(2026, 11, 21, 9, 30), "retest_value": 1.1,
                           "conclusion": "关闭时间合格，验收通过",
                           "shutdown": False, "shutdown_scope": "",
                           "archived_at": datetime(2026, 11, 21, 10, 0)},
            },
            {
                "key": "hwm-01-demo-05", "at": datetime(2026, 11, 18, 10, 30), "value": 1.4,
                "description": "转轮叶片轻微气蚀，表面粗糙度上升", "status": "archived",
                "plan": {"severity": "minor", "priority": "P3", "shutdown": False, "shutdown_scope": ""},
                "repair": {"result": "叶片气蚀区域打磨并补焊",
                           "retest_at": datetime(2026, 11, 19, 15, 0), "retest_value": 1.0,
                           "conclusion": "复测合格，已归档",
                           "shutdown": False, "shutdown_scope": "",
                           "archived_at": datetime(2026, 11, 19, 16, 0)},
            },
        ]
        for spec in extras:
            if session.scalar(select(Inspection).where(Inspection.request_key == spec["key"])):
                continue
            row = Inspection(point_id=1, request_key=spec["key"], measured_at=spec["at"],
                             value=spec["value"], abnormal=True, description=spec["description"])
            session.add(row)
            session.flush()
            defect = Defect(inspection_id=row.id, status=spec["status"])
            session.add(defect)
            session.flush()
            session.add(DefectEvent(defect_id=defect.id, at=spec["at"], action="reported"))
            plan = spec.get("plan")
            if plan:
                session.add(DefectPlan(defect_id=defect.id, **plan))
                session.add(DefectEvent(defect_id=defect.id, at=spec["at"] + timedelta(minutes=30),
                                        action="plan_saved"))
            repair = spec.get("repair")
            if repair:
                session.add(Repair(defect_id=defect.id, **repair))
                session.add(DefectEvent(defect_id=defect.id, at=repair["retest_at"], action="repair_saved"))
                if spec["status"] == "archived":
                    session.add(DefectEvent(defect_id=defect.id, at=repair["archived_at"], action="archived"))

        # 兼容旧库：清掉历史遗留的“演示”字样，避免界面继续露出
        legacy_eq = session.get(Equipment, "HWM-01")
        if legacy_eq is not None and "演示" in legacy_eq.name:
            legacy_eq.name = "1号水轮发电机组"
        legacy_spare = session.get(Spare, "DEMO-SEAL-01")
        if legacy_spare is not None and legacy_spare.specification and "演示" in legacy_spare.specification:
            legacy_spare.specification = "主轴密封件"
        session.commit()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="初始化 HWM 模拟数据")
    parser.add_argument("--history-only", action="store_true", help="仅初始化正常巡检历史")
    main(parser.parse_args().history_only)
