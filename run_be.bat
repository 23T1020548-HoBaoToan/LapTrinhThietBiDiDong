@echo off
chcp 65001 >nul
title FastAPI Backend - Task Study Manager
cd /d "%~dp0backend_api"
venv\Scripts\python.exe -m uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
pause