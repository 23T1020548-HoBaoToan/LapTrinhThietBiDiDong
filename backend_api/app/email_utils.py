import html
import os
import smtplib
import ssl
from email.message import EmailMessage
from email.utils import formataddr
from pathlib import Path
from dotenv import load_dotenv

ENV_PATH = Path(__file__).resolve().parent.parent / ".env"
load_dotenv(dotenv_path=ENV_PATH)


def send_reset_otp_email(to_email: str, otp_code: str, full_name: str) -> bool:
    """Gửi mã OTP 6 chữ số qua SMTP (hỗ trợ Gmail App Password).
    Trả về True nếu gửi email thành công, False nếu fallback in ra Terminal.
    """
    smtp_host = os.getenv("SMTP_HOST", "").strip()
    raw_port = os.getenv("SMTP_PORT", "").strip() or "587"
    try:
        smtp_port = int(raw_port)
    except ValueError:
        smtp_port = 587

    smtp_user = os.getenv("SMTP_USER", "").strip()
    # Tự xóa khoảng trắng nếu dán App Password dạng "abcd efgh ijkl mnop"
    smtp_password = os.getenv("SMTP_PASSWORD", "").replace(" ", "").strip()
    smtp_from_addr = os.getenv("SMTP_FROM", "").strip() or smtp_user

    if not (smtp_host and smtp_user and smtp_password):
        print("\n" + "=" * 56)
        print("[DEV OTP - CHƯA CẤU HÌNH SMTP TRONG .env]")
        print(f"Email nhận : {to_email}")
        print(f"Mã OTP     : {otp_code}")
        print("Hiệu lực   : 10 phút")
        print("=" * 56 + "\n")
        return False

    display_name = full_name.strip() or "bạn"
    msg = EmailMessage()
    msg["Subject"] = "Mã xác thực đặt lại mật khẩu - Task & Study Manager"
    msg["From"] = formataddr(("Task & Study Manager", smtp_from_addr))
    msg["To"] = to_email

    msg.set_content(
        f"Xin chào {display_name},\n\n"
        f"Mã xác thực (OTP) để đặt lại mật khẩu của bạn là: {otp_code}\n"
        "Mã có hiệu lực trong vòng 10 phút và chỉ sử dụng được một lần.\n\n"
        "Nếu bạn không yêu cầu đặt lại mật khẩu, vui lòng bỏ qua email này."
    )

    msg.add_alternative(
        f"""\
<!DOCTYPE html>
<html lang="vi">
  <body style="font-family: Arial, sans-serif; color: #222; line-height: 1.6;">
    <div style="max-width: 480px; margin: 0 auto; padding: 20px; border: 1px solid #e0e0e0; border-radius: 12px;">
      <h2 style="margin-top: 0; color: #1976D2;">Task &amp; Study Manager</h2>
      <p>Xin chào <strong>{html.escape(display_name)}</strong>,</p>
      <p>Bạn vừa yêu cầu đặt lại mật khẩu. Mã xác thực (OTP) của bạn là:</p>
      <div style="margin: 20px 0; padding: 14px; text-align: center; background: #F0F6FF; border-radius: 8px; font-size: 28px; font-weight: bold; letter-spacing: 6px; color: #0D47A1;">
        {html.escape(otp_code)}
      </div>
      <p>Mã có hiệu lực trong <strong>10 phút</strong> và chỉ sử dụng được một lần.</p>
      <p style="font-size: 13px; color: #666;">Nếu bạn không thực hiện yêu cầu này, hãy bỏ qua email này.</p>
    </div>
  </body>
</html>
""",
        subtype="html",
    )

    tls_context = ssl.create_default_context()
    try:
        if smtp_port == 465:
            with smtplib.SMTP_SSL(
                smtp_host, smtp_port, timeout=15, context=tls_context
            ) as server:
                server.login(smtp_user, smtp_password)
                server.send_message(msg)
        else:
            with smtplib.SMTP(smtp_host, smtp_port, timeout=15) as server:
                server.ehlo()
                server.starttls(context=tls_context)
                server.ehlo()
                server.login(smtp_user, smtp_password)
                server.send_message(msg)
        print(f"[SMTP OK] Đã gửi email OTP đến {to_email}")
        return True
    except Exception as exc:
        print(f"[SMTP ERROR] Không gửi được email OTP đến {to_email}: {exc}")
        print(f"[FALLBACK DEV OTP] {to_email} -> {otp_code}")
        return False