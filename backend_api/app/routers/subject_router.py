from datetime import date, timedelta
from typing import List
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session, selectinload
from ..database import get_db
from ..models import Subject, SubjectSchedule, User
from ..schemas import SubjectCreate, SubjectOut, SubjectUpdate, TimetableEventOut
from ..auth import get_current_user

router = APIRouter()


def _serialize_subject(subject: Subject) -> SubjectOut:
    data = SubjectOut.model_validate(subject)
    data.schedules.sort(key=lambda s: (s.day_of_week, s.start_time))
    return data


def _clean_optional_text(value: str | None) -> str | None:
    if value is None:
        return None
    cleaned = value.strip()
    return cleaned if cleaned else None


@router.get("/", response_model=List[SubjectOut])
def get_subjects(
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    subjects = (
        db.query(Subject)
        .options(selectinload(Subject.schedules))
        .filter(Subject.user_id == current_user.id)
        .order_by(Subject.id.asc())
        .all()
    )
    return [_serialize_subject(s) for s in subjects]


@router.get("/timetable", response_model=List[TimetableEventOut])
def get_timetable(
    start_date: date,
    end_date: date,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    if end_date < start_date:
        raise HTTPException(
            status_code=400,
            detail="Ngày kết thúc phải lớn hơn hoặc bằng ngày bắt đầu.",
        )
    if (end_date - start_date).days > 62:
        raise HTTPException(
            status_code=400,
            detail="Khoảng ngày tra cứu tối đa là 62 ngày.",
        )

    subjects = (
        db.query(Subject)
        .options(selectinload(Subject.schedules))
        .filter(Subject.user_id == current_user.id)
        .all()
    )

    events: List[TimetableEventOut] = []
    current_day = start_date
    while current_day <= end_date:
        iso_day = current_day.isoweekday()  # 1: Thứ 2 ... 7: Chủ nhật
        for subj in subjects:
            if subj.start_date and current_day < subj.start_date:
                continue
            if subj.end_date and current_day > subj.end_date:
                continue
            for sch in subj.schedules:
                if sch.day_of_week == iso_day:
                    events.append(
                        TimetableEventOut(
                            date=current_day,
                            day_of_week=iso_day,
                            subject_id=subj.id,
                            subject_code=subj.subject_code,
                            subject_name=subj.subject_name,
                            start_time=sch.start_time,
                            end_time=sch.end_time,
                            room=sch.room,
                        )
                    )
        current_day += timedelta(days=1)

    events.sort(key=lambda e: (e.date, e.start_time, e.subject_name.lower()))
    return events


@router.post("/", response_model=SubjectOut)
def create_subject(
    payload: SubjectCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    subject_name = payload.subject_name.strip()
    if not subject_name:
        raise HTTPException(status_code=400, detail="Tên môn học không được để trống")

    subject = Subject(
        user_id=current_user.id,
        subject_code=_clean_optional_text(payload.subject_code),
        subject_name=subject_name,
        start_date=payload.start_date,
        end_date=payload.end_date,
    )
    for sch in payload.schedules:
        subject.schedules.append(
            SubjectSchedule(
                day_of_week=sch.day_of_week,
                start_time=sch.start_time,
                end_time=sch.end_time,
                room=_clean_optional_text(sch.room),
            )
        )

    db.add(subject)
    db.commit()
    db.refresh(subject)
    return _serialize_subject(subject)


@router.put("/{subject_id}", response_model=SubjectOut)
def update_subject(
    subject_id: int,
    payload: SubjectUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    subject = (
        db.query(Subject)
        .options(selectinload(Subject.schedules))
        .filter(
            Subject.id == subject_id,
            Subject.user_id == current_user.id,
        )
        .first()
    )
    if not subject:
        raise HTTPException(status_code=404, detail="Không tìm thấy môn học")

    update_data = payload.model_dump(exclude_unset=True)

    if "subject_name" in update_data:
        name = (update_data["subject_name"] or "").strip()
        if not name:
            raise HTTPException(status_code=400, detail="Tên môn học không được để trống")
        subject.subject_name = name

    if "subject_code" in update_data:
        subject.subject_code = _clean_optional_text(update_data["subject_code"])

    if "start_date" in update_data:
        subject.start_date = update_data["start_date"]

    if "end_date" in update_data:
        subject.end_date = update_data["end_date"]

    if subject.start_date and subject.end_date and subject.end_date < subject.start_date:
        raise HTTPException(
            status_code=400,
            detail="Ngày kết thúc phải lớn hơn hoặc bằng ngày bắt đầu",
        )

    if payload.schedules is not None:
        subject.schedules.clear()
        db.flush()
        for sch in payload.schedules:
            subject.schedules.append(
                SubjectSchedule(
                    day_of_week=sch.day_of_week,
                    start_time=sch.start_time,
                    end_time=sch.end_time,
                    room=_clean_optional_text(sch.room),
                )
            )

    db.commit()
    db.refresh(subject)
    return _serialize_subject(subject)


@router.delete("/{subject_id}")
def delete_subject(
    subject_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    subject = (
        db.query(Subject)
        .filter(
            Subject.id == subject_id,
            Subject.user_id == current_user.id,
        )
        .first()
    )
    if not subject:
        raise HTTPException(status_code=404, detail="Không tìm thấy môn học")
    db.delete(subject)
    db.commit()
    return {"message": "Đã xóa môn học"}