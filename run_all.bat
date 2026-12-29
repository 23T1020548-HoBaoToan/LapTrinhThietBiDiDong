@echo off
chcp 65001 >nul
start "FastAPI Backend" /D "%~dp0backend_api" cmd /k "venv\Scripts\python.exe -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000"
timeout /t 2 /nobreak >nul
start "Flutter Web" /D "%~dp0frontend_flutter" cmd /k "flutter run -d chrome --web-port 5000"   