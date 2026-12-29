import secrets
from datetime import datetime, timedelta, timezone
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import func
from sqlalchemy.orm import Session
from ..database import get_db
from ..models import User, PasswordResetCode
from ..schemas import (
    UserRegister,
    UserLogin,
    Token,
    UserOut,
    UserUpdate,
    ChangePassword,
    ForgotPasswordRequest,
    ResetPasswordRequest,
)
from ..auth import (
    hash_password,
    verify_password,
    create_access_token,
    get_current_user,
)
from ..email_utils import send_reset_otp_email

router = APIRouter()

OTP_EXPIRE_MINUTES = 10
OTP_MAX_ATTEMPTS = 5


def _utcnow_naive() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


@router.post("/register", response_model=UserOut, status_code=status.HTTP_201_CREATED)
def register(payload: UserRegister, db: Session = Depends(get_db)):
    existing = db.query(User).filter(User.email == payload.email).first()
    if existing:
        raise HTTPException(status_code=400, detail="Email này đã được đăng ký")

    new_user = User(
        full_name=payload.full_name,
        email=payload.email,
        password_hash=hash_password(payload.password),
    )
    db.add(new_user)
    db.commit()
    db.refresh(new_user)
    return new_user


@router.post("/login", response_model=Token)
def login(payload: UserLogin, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.email == payload.email).first()
    if not user or not verify_password(payload.password, user.password_hash):
        raise HTTPException(status_code=401, detail="Sai email hoặc mật khẩu")

    token = create_access_token({"sub": str(user.id)})
    return {"access_token": token, "token_type": "bearer", "user": user}


@router.get("/me", response_model=UserOut)
def get_me(current_user: User = Depends(get_current_user)):
    return current_user


@router.put("/me", response_model=UserOut)
def update_me(
    payload: UserUpdate,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    cleaned_name = payload.full_name.strip()
    if not cleaned_name:
        raise HTTPException(status_code=400, detail="Họ và tên không được để trống")

    current_user.full_name = cleaned_name
    db.commit()
    db.refresh(current_user)
    return current_user


@router.put("/change-password")
def change_password(
    payload: ChangePassword,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    # Trả 400 (không phải 401) để app không nhầm là hết hạn token đăng nhập
    if not verify_password(payload.current_password, current_user.password_hash):
        raise HTTPException(
            status_code=400,
            detail="Mật khẩu hiện tại không chính xác",
        )

    if payload.new_password == payload.current_password:
        raise HTTPException(
            status_code=400,
            detail="Mật khẩu mới phải khác mật khẩu hiện tại",
        )

    if len(payload.new_password.encode("utf-8")) > 72:
        raise HTTPException(
            status_code=400,
            detail="Mật khẩu mới vượt quá giới hạn 72 byte",
        )

    current_user.password_hash = hash_password(payload.new_password)
    db.commit()
    return {"message": "Đã đổi mật khẩu thành công"}


@router.post("/forgot-password")
def forgot_password(payload: ForgotPasswordRequest, db: Session = Depends(get_db)):
    generic_message = (
        "Nếu email tồn tại trong hệ thống, mã xác thực 6 chữ số đã được gửi "
        f"(hiệu lực {OTP_EXPIRE_MINUTES} phút)."
    )
    normalized_email = str(payload.email).strip().lower()
    user = db.query(User).filter(func.lower(User.email) == normalized_email).first()

    # Trả thông báo chung để tránh lộ danh sách email đã đăng ký
    if not user:
        print(f"[FORGOT PASSWORD] Không tìm thấy tài khoản với email: {normalized_email}")
        return {"message": generic_message}

    # Vô hiệu hóa các mã OTP cũ chưa dùng của tài khoản này
    db.query(PasswordResetCode).filter(
        PasswordResetCode.user_id == user.id,
        PasswordResetCode.is_used.is_(False),
    ).update({"is_used": True})

    otp_code = f"{secrets.randbelow(1_000_000):06d}"
    now = _utcnow_naive()
    reset_record = PasswordResetCode(
        user_id=user.id,
        code_hash=hash_password(otp_code),
        expires_at=now + timedelta(minutes=OTP_EXPIRE_MINUTES),
        attempts=0,
        is_used=False,
        created_at=now,
    )
    db.add(reset_record)
    db.commit()

    send_reset_otp_email(user.email, otp_code, user.full_name)
    return {"message": generic_message}


@router.post("/reset-password")
def reset_password(payload: ResetPasswordRequest, db: Session = Depends(get_db)):
    if len(payload.new_password.encode("utf-8")) > 72:
        raise HTTPException(
            status_code=400,
            detail="Mật khẩu mới vượt quá giới hạn 72 byte",
        )

    normalized_email = str(payload.email).strip().lower()
    user = db.query(User).filter(func.lower(User.email) == normalized_email).first()
    if not user:
        raise HTTPException(
            status_code=400,
            detail="Mã xác thực không hợp lệ hoặc đã hết hạn",
        )

    record = (
        db.query(PasswordResetCode)
        .filter(
            PasswordResetCode.user_id == user.id,
            PasswordResetCode.is_used.is_(False),
        )
        .order_by(PasswordResetCode.id.desc())
        .first()
    )
    if not record:
        raise HTTPException(
            status_code=400,
            detail="Không tìm thấy mã xác thực còn hiệu lực. Vui lòng gửi lại mã mới.",
        )

    now = _utcnow_naive()
    if now > record.expires_at:
        record.is_used = True
        db.commit()
        raise HTTPException(
            status_code=400,
            detail="Mã xác thực đã hết hạn. Vui lòng gửi lại mã mới.",
        )

    if record.attempts >= OTP_MAX_ATTEMPTS:
        record.is_used = True
        db.commit()
        raise HTTPException(
            status_code=400,
            detail="Bạn đã nhập sai mã quá số lần cho phép. Vui lòng gửi lại mã mới.",
        )

    if not verify_password(payload.otp_code, record.code_hash):
        record.attempts += 1
        remaining = max(0, OTP_MAX_ATTEMPTS - record.attempts)
        if remaining == 0:
            record.is_used = True
            db.commit()
            raise HTTPException(
                status_code=400,
                detail="Bạn đã nhập sai mã quá 5 lần. Vui lòng gửi lại mã mới.",
            )
        db.commit()
        raise HTTPException(
            status_code=400,
            detail=f"Mã xác thực không chính xác (còn {remaining} lần thử).",
        )

    if verify_password(payload.new_password, user.password_hash):
        raise HTTPException(
            status_code=400,
            detail="Mật khẩu mới phải khác mật khẩu hiện tại",
        )

    user.password_hash = hash_password(payload.new_password)
    record.is_used = True
    db.commit()
    return {
        "message": "Đặt lại mật khẩu thành công. Bạn có thể đăng nhập bằng mật khẩu mới."
    }