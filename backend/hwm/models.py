from datetime import datetime

from sqlalchemy import Boolean, DateTime, Float, ForeignKey, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from hwm.db import Base


class Equipment(Base):
    __tablename__ = "equipment"

    code: Mapped[str] = mapped_column(String(32), primary_key=True)
    name: Mapped[str] = mapped_column(String(120))


class Component(Base):
    __tablename__ = "component"

    id: Mapped[int] = mapped_column(primary_key=True)
    equipment_code: Mapped[str] = mapped_column(ForeignKey("equipment.code"), index=True)
    name: Mapped[str] = mapped_column(String(120))
    demo_wear_mm: Mapped[float | None] = mapped_column(Float)


class MeasuringPoint(Base):
    __tablename__ = "measuring_point"

    id: Mapped[int] = mapped_column(primary_key=True)
    component_id: Mapped[int] = mapped_column(ForeignKey("component.id"), index=True)
    name: Mapped[str] = mapped_column(String(120))
    unit: Mapped[str] = mapped_column(String(24))


class Inspection(Base):
    __tablename__ = "inspection"

    id: Mapped[int] = mapped_column(primary_key=True)
    point_id: Mapped[int] = mapped_column(ForeignKey("measuring_point.id"), index=True)
    request_key: Mapped[str] = mapped_column(String(64), unique=True)
    measured_at: Mapped[datetime] = mapped_column(DateTime)
    value: Mapped[float] = mapped_column(Float)
    abnormal: Mapped[bool] = mapped_column(Boolean)
    description: Mapped[str] = mapped_column(Text)
    photo: Mapped[str | None] = mapped_column(Text)


class Defect(Base):
    __tablename__ = "defect"

    id: Mapped[int] = mapped_column(primary_key=True)
    inspection_id: Mapped[int] = mapped_column(ForeignKey("inspection.id"), unique=True)
    status: Mapped[str] = mapped_column(String(24), default="pending")


class DefectPlan(Base):
    __tablename__ = "defect_plan"

    defect_id: Mapped[int] = mapped_column(ForeignKey("defect.id"), primary_key=True)
    severity: Mapped[str | None] = mapped_column(String(16))
    priority: Mapped[str | None] = mapped_column(String(2))
    planned_start: Mapped[datetime | None] = mapped_column(DateTime)
    planned_end: Mapped[datetime | None] = mapped_column(DateTime)
    shutdown: Mapped[bool] = mapped_column(Boolean)
    shutdown_scope: Mapped[str] = mapped_column(Text)
    shutdown_start: Mapped[datetime | None] = mapped_column(DateTime)
    shutdown_end: Mapped[datetime | None] = mapped_column(DateTime)


class Spare(Base):
    __tablename__ = "spare"

    code: Mapped[str] = mapped_column(String(32), primary_key=True)
    name: Mapped[str] = mapped_column(String(120))
    specification: Mapped[str] = mapped_column(String(120))
    stock: Mapped[int] = mapped_column(Integer)
    lead_days: Mapped[int] = mapped_column(Integer)


class Checklist(Base):
    __tablename__ = "checklist"

    code: Mapped[str] = mapped_column(String(32), primary_key=True)
    title: Mapped[str] = mapped_column(String(120))
    steps: Mapped[str] = mapped_column(Text)


class Repair(Base):
    __tablename__ = "repair"

    defect_id: Mapped[int] = mapped_column(ForeignKey("defect.id"), primary_key=True)
    result: Mapped[str] = mapped_column(Text)
    retest_at: Mapped[datetime | None] = mapped_column(DateTime)
    retest_value: Mapped[float | None] = mapped_column(Float)
    conclusion: Mapped[str] = mapped_column(Text)
    spare_code: Mapped[str | None] = mapped_column(ForeignKey("spare.code"))
    quantity: Mapped[int | None] = mapped_column(Integer)
    shutdown: Mapped[bool] = mapped_column(Boolean)
    shutdown_scope: Mapped[str] = mapped_column(Text)
    shutdown_start: Mapped[datetime | None] = mapped_column(DateTime)
    shutdown_end: Mapped[datetime | None] = mapped_column(DateTime)
    archive_note: Mapped[str] = mapped_column(Text, server_default="")
    archived_at: Mapped[datetime | None] = mapped_column(DateTime)


class DefectEvent(Base):
    __tablename__ = "defect_event"

    id: Mapped[int] = mapped_column(primary_key=True)
    defect_id: Mapped[int] = mapped_column(ForeignKey("defect.id"), index=True)
    at: Mapped[datetime] = mapped_column(DateTime)
    action: Mapped[str] = mapped_column(String(32))
