from pydantic import BaseModel, EmailStr, Field, model_validator
from typing import List, Optional
from datetime import date, datetime, time


# --- AUTH ---
class UserRegister(BaseModel):
    full_name: str
    email: EmailStr
    password: str


class UserLogin(BaseModel):
    email: EmailStr
    password: str


class UserOut(BaseModel):
    id: int
    full_name: str
    email: EmailStr

    class Config:
        from_attributes = True


class Token(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut


# --- SUBJECT & SCHEDULE ---
class SubjectScheduleBase(BaseModel):
    day_of_week: int = Field(..., ge=1, le=7)  # 1: Thứ 2 ... 7: Chủ nhật
    start_time: time
    end_time: time
    room: Optional[str] = Field(None, max_length=50)

    @model_validator(mode="after")
    def validate_time_range(self):
        if self.end_time <= self.start_time:
            raise ValueError("Giờ kết thúc phải lớn hơn giờ bắt đầu")
        return self


class SubjectScheduleCreate(SubjectScheduleBase):
    pass


class SubjectScheduleOut(SubjectScheduleBase):
    id: int

    class Config:
        from_attributes = True


class SubjectCreate(BaseModel):
    subject_code: Optional[str] = Field(None, max_length=20)
    subject_name: str = Field(..., min_length=1, max_length=100)
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    schedules: List[SubjectScheduleCreate] = Field(default_factory=list)

    @model_validator(mode="after")
    def validate_date_range(self):
        if self.start_date and self.end_date and self.end_date < self.start_date:
            raise ValueError("Ngày kết thúc phải lớn hơn hoặc bằng ngày bắt đầu")
        return self


class SubjectUpdate(BaseModel):
    subject_code: Optional[str] = Field(None, max_length=20)
    subject_name: Optional[str] = Field(None, min_length=1, max_length=100)
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    schedules: Optional[List[SubjectScheduleCreate]] = None


class SubjectOut(BaseModel):
    id: int
    user_id: int
    subject_code: Optional[str] = None
    subject_name: str
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    schedules: List[SubjectScheduleOut] = Field(default_factory=list)

    class Config:
        from_attributes = True


class TimetableEventOut(BaseModel):
    date: date
    day_of_week: int
    subject_id: int
    subject_code: Optional[str] = None
    subject_name: str
    start_time: time
    end_time: time
    room: Optional[str] = None


# --- TASK (TO-DO) ---
class TaskCreate(BaseModel):
    title: str
    description: Optional[str] = None
    subject_id: Optional[int] = None
    priority: str = "medium"   # low | medium | high
    status: str = "todo"       # todo | doing | done
    is_pinned: bool = False
    due_date: Optional[datetime] = None


class TaskUpdate(BaseModel):
    title: Optional[str] = None
    description: Optional[str] = None
    subject_id: Optional[int] = None
    priority: Optional[str] = None
    status: Optional[str] = None
    is_pinned: Optional[bool] = None
    due_date: Optional[datetime] = None


class TaskOut(TaskCreate):
    id: int
    user_id: int
    created_at: datetime

    class Config:
        from_attributes = True


class UserUpdate(BaseModel):
    full_name: str = Field(..., min_length=1, max_length=100)


class ChangePassword(BaseModel):
    current_password: str = Field(..., min_length=1)
    new_password: str = Field(..., min_length=6, max_length=72)


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    email: EmailStr
    otp_code: str = Field(..., min_length=6, max_length=6, pattern=r"^\d{6}$")
    new_password: str = Field(..., min_length=6, max_length=72)