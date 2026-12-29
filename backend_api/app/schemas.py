from pydantic import BaseModel, EmailStr, Field
from typing import Optional
from datetime import datetime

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

# --- SUBJECT ---
class SubjectCreate(BaseModel):
    subject_code: Optional[str] = None
    subject_name: str

class SubjectOut(SubjectCreate):
    id: int
    user_id: int
    class Config:
        from_attributes = True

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