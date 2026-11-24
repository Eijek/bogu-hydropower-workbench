import base64
import binascii
import re
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, Field, NaiveDatetime, StringConstraints, field_validator, model_validator

Text = Annotated[str, StringConstraints(strip_whitespace=True, max_length=2000)]
Measurement = Annotated[float, Field(ge=0, allow_inf_nan=False)]


class InspectionInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    request_key: Annotated[str, StringConstraints(min_length=16, max_length=64, pattern=r"^[a-zA-Z0-9-]+$")]
    point_id: Annotated[int, Field(gt=0)]
    measured_at: NaiveDatetime
    value: Measurement
    abnormal: bool
    description: Text = ""
    photo: str | None = Field(default=None, max_length=2_800_000)

    @field_validator("photo")
    @classmethod
    def validate_photo(cls, value: str | None) -> str | None:
        if value is None:
            return None
        match = re.fullmatch(r"data:image/(png|jpeg|webp);base64,([A-Za-z0-9+/=]+)", value)
        if match is None:
            raise ValueError("请使用 PNG、JPEG 或 WebP 图片")
        try:
            data = base64.b64decode(match[2], validate=True)
        except binascii.Error as error:
            raise ValueError("图片编码无效") from error
        valid = {
            "png": data.startswith(b"\x89PNG\r\n\x1a\n"),
            "jpeg": data.startswith(b"\xff\xd8\xff"),
            "webp": data.startswith(b"RIFF") and data[8:12] == b"WEBP",
        }
        if not valid[match[1]] or len(data) > 2 * 1024 * 1024:
            raise ValueError("图片内容无效或超过 2 MiB")
        return value

    @model_validator(mode="after")
    def validate_description(self):
        if self.abnormal and not self.description:
            raise ValueError("异常巡检须填写现象描述")
        return self


class ShutdownInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    shutdown: bool = False
    shutdown_scope: Text = ""
    shutdown_start: NaiveDatetime | None = None
    shutdown_end: NaiveDatetime | None = None

    @model_validator(mode="after")
    def validate_shutdown(self):
        if not self.shutdown:
            self.shutdown_scope = ""
            self.shutdown_start = None
            self.shutdown_end = None
        elif self.shutdown_start and self.shutdown_end and self.shutdown_start >= self.shutdown_end:
            raise ValueError("停机结束时间须晚于开始时间")
        return self


class DefectPlanInput(ShutdownInput):
    severity: Literal["minor", "moderate", "major"] | None = None
    priority: Literal["P1", "P2", "P3"] | None = None
    planned_start: NaiveDatetime | None = None
    planned_end: NaiveDatetime | None = None

    @model_validator(mode="after")
    def validate_planned_window(self):
        if (self.planned_start is None) != (self.planned_end is None):
            raise ValueError("请同时填写计划检修的开始和结束时间")
        if self.planned_start is not None and self.planned_end is not None and self.planned_start >= self.planned_end:
            raise ValueError("计划检修结束时间须晚于开始时间")
        return self


class RepairInput(ShutdownInput):
    result: Text = ""
    retest_at: NaiveDatetime | None = None
    retest_value: Measurement | None = None
    conclusion: Text = ""
    spare_code: Annotated[str, StringConstraints(max_length=32)] | None = None
    quantity: Annotated[int, Field(gt=0, le=10000)] | None = None
    archive_note: Text = ""

    @model_validator(mode="after")
    def validate_parts(self):
        if (self.spare_code is None) != (self.quantity is None):
            raise ValueError("备件和用量须一起填写")
        return self
